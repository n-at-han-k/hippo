# frozen_string_literal: true

require "json"
require "set"
require "async"
require "async/semaphore"
require "async/queue"
require "async/variable"
require "async/http/client"
require "protocol/http/request"
require "protocol/http/headers"
require "protocol/http/body/writable"
require "protocol/httpo"

module Async
	module HTTPO
		DEFAULT_IN_FLIGHT = 2
		DEFAULT_MAX_BLOB_RETRIES = 3
		
		class Client
			def self.open(endpoint, **options, &block)
				client = self.new(endpoint, **options)
				return client unless block_given?
				
				begin
					yield client
				ensure
					client.close
				end
			end
			
			def initialize(endpoint, in_flight: DEFAULT_IN_FLIGHT, max_blob_retries: DEFAULT_MAX_BLOB_RETRIES, **options)
				@endpoint = endpoint
				@in_flight = in_flight
				@max_blob_retries = max_blob_retries
				@delegate = ::Async::HTTP::Client.new(endpoint, **options)
			end
			
			attr :endpoint
			
			def close
				@delegate.close
			end
			
			# Open a session, negotiate the OCI layout against the server's cache,
			# uploading any missing blobs, then send the run instruction. Returns
			# a Protocol::HTTP::Response whose body streams the runner's raw output.
			def run(image:, layout:, command:)
				layout = ::Protocol::HTTPO::Layout.new(layout) if layout.is_a?(String)
				
				request_body = ::Protocol::HTTP::Body::Writable.new
				request_writer = ::Protocol::HTTPO::FramedWriter.new(request_body)
				
				request = ::Protocol::HTTP::Request[
					::Protocol::HTTPO::RUN, "/",
					headers: ::Protocol::HTTP::Headers["content-type" => ::Protocol::HTTPO::SESSION_MEDIA_TYPE],
					body: request_body,
					scheme: @endpoint.scheme,
					authority: @endpoint.authority
				]
				
				response_task = Async { @delegate.call(request) }
				
				# Stage 2: send manifest envelope.
				envelope = {"image" => image, "descriptors" => layout.descriptors}
				request_writer.write_line(JSON.dump(envelope))
				
				response = response_task.wait
				response_reader = ::Protocol::HTTPO::FramedReader.new(response.body)
				
				# Stage 3: read missing list.
				missing = JSON.parse(response_reader.read_line).fetch("missing")
				
				# Stages 4 + 5: pipelined upload with bounded concurrency,
				# per-blob retries, out-of-order ack handling.
				negotiate_uploads(layout, missing, request_writer, response_reader, request_body)
				
				# Stage 6: send the run instruction and close our half.
				request_writer.write_line(JSON.dump({"type" => "run", "command" => command}))
				request_body.close_write
				
				response
			end
			
			private
			
			def negotiate_uploads(layout, missing, request_writer, response_reader, request_body)
				descriptors = missing.each_with_object({}) { |d, h| h[d.fetch("digest")] = d }
				
				in_flight = ::Async::Semaphore.new(@in_flight)
				
				pending = ::Async::Queue.new
				missing.each { |d| pending.enqueue(d.fetch("digest")) }
				
				attempts = Hash.new(0)
				outstanding = Set.new(descriptors.keys)
				done = ::Async::Variable.new
				
				# Reader fiber: consumes acks, releases semaphore slots,
				# schedules retries, signals completion.
				reader_task = Async do
					while outstanding.any?
						ack = JSON.parse(response_reader.read_line)
						
						if digest = ack["verified"]
							outstanding.delete(digest)
							in_flight.release
						elsif digest = ack["rejected"]
							in_flight.release
							
							if attempts[digest] >= @max_blob_retries
								done.resolve(::Protocol::HTTPO::RetriesExhaustedError.new(digest, attempts[digest]))
								break
							end
							
							pending.enqueue(digest)
						else
							done.resolve(::Protocol::HTTPO::ProtocolError.new("Unexpected ack: #{ack.inspect}"))
							break
						end
					end
					
					# All blobs verified: expect the final accepted line.
					if outstanding.empty?
						final = JSON.parse(response_reader.read_line)
						
						if final["accepted"]
							done.resolve(true)
						else
							done.resolve(::Protocol::HTTPO::ProtocolError.new("Negotiation rejected: #{final["reason"]}"))
						end
					end
				end
				
				# Writer fiber: pulls digests from pending, acquires the semaphore,
				# writes marker + bytes. Stops when the reader signals done.
				writer_task = Async do
					while outstanding.any?
						break if done.resolved?
						
						digest = pending.dequeue
						break if done.resolved?
						
						in_flight.acquire
						break if done.resolved?
						
						attempts[digest] += 1
						upload_blob(layout, descriptors.fetch(digest), request_writer)
					end
				end
				
				result = done.wait
				
				writer_task.stop
				reader_task.wait
				
				if result.is_a?(Exception)
					request_body.close_write
					raise result
				end
			end
			
			def upload_blob(layout, descriptor, request_writer)
				digest = descriptor.fetch("digest")
				size = descriptor.fetch("size")
				
				request_writer.write_line(JSON.dump({"sending" => digest, "size" => size}))
				
				written = 0
				layout.open_blob(digest) do |file|
					while chunk = file.read(64 * 1024)
						request_writer.write_bytes(chunk)
						written += chunk.bytesize
					end
				end
				
				if written != size
					raise ::Protocol::HTTPO::ProtocolError, "Blob #{digest} size mismatch: expected #{size}, sent #{written}"
				end
			end
		end
	end
end
