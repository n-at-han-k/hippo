# frozen_string_literal: true

require "json"
require "set"
require "async"
require "protocol/http/middleware"
require "protocol/http/response"
require "protocol/http/body/writable"
require "protocol/httpo"

module Async
	module HTTPO
		# Protocol::HTTP::Middleware that handles HTTPO RUN sessions and delegates
		# anything else to the underlying app.
		class Server < ::Protocol::HTTP::Middleware
			def initialize(delegate, store:, runner:)
				super(delegate)
				@store = store
				@runner = runner
			end
			
			def call(request)
				return super unless request.method == ::Protocol::HTTPO::RUN
				
				response_body = ::Protocol::HTTP::Body::Writable.new
				
				Async do
					handle_session(request.body, response_body)
				ensure
					response_body.close_write
				end
				
				::Protocol::HTTP::Response[
					200,
					{"content-type" => ::Protocol::HTTPO::SESSION_MEDIA_TYPE},
					response_body
				]
			end
			
			private
			
			def handle_session(input, output)
				reader = ::Protocol::HTTPO::FramedReader.new(input)
				writer = ::Protocol::HTTPO::FramedWriter.new(output)
				
				# Stage 2: read manifest envelope.
				envelope = JSON.parse(reader.read_line)
				image = envelope.fetch("image")
				descriptors = envelope.fetch("descriptors")
				
				# Stage 3: reply with missing list.
				missing = descriptors.reject { |d| @store.cached?(d.fetch("digest")) }
				writer.write_line(JSON.dump({"missing" => missing}))
				
				# Stages 4 + 5: read markers + bytes, verify strictly, ack each.
				negotiate_uploads(reader, writer, missing) or return
				
				# Stage 6: read the run instruction.
				instruction = JSON.parse(reader.read_line)
				
				unless instruction["type"] == "run"
					raise ::Protocol::HTTPO::ProtocolError, "Expected run instruction, got #{instruction.inspect}"
				end
				
				# Stage 7: invoke the runner. The runner writes raw bytes
				# directly to `output`, bypassing any framing.
				@runner.call(
					image: image,
					command: instruction.fetch("command"),
					output: output
				)
			end
			
			def negotiate_uploads(reader, writer, missing)
				expected = missing.each_with_object({}) do |d, h|
					h[d.fetch("digest")] = d.fetch("size")
				end
				
				until expected.empty?
					begin
						marker = JSON.parse(reader.read_line)
					rescue ::Protocol::HTTPO::ProtocolError
						# Client closed before all blobs were sent.
						writer.write_line(JSON.dump({
							"accepted" => false,
							"reason" => "client closed during negotiation"
						}))
						return false
					end
					
					digest = marker.fetch("sending")
					size = marker.fetch("size")
					
					unless expected.key?(digest)
						drain = NullSink.new
						reader.stream_bytes(size, drain)
						writer.write_line(JSON.dump({
							"rejected" => digest,
							"reason" => "unexpected digest"
						}))
						next
					end
					
					unless size == expected[digest]
						drain = NullSink.new
						reader.stream_bytes(size, drain)
						writer.write_line(JSON.dump({
							"rejected" => digest,
							"reason" => "size mismatch (expected #{expected[digest]}, got #{size})"
						}))
						next
					end
					
					computed = @store.store(digest) do |store_writer|
						reader.stream_bytes(size, store_writer)
					end
					
					if computed == digest
						expected.delete(digest)
						writer.write_line(JSON.dump({"verified" => digest}))
					else
						writer.write_line(JSON.dump({
							"rejected" => digest,
							"reason" => "computed #{computed}"
						}))
					end
				end
				
				writer.write_line(JSON.dump({"accepted" => true}))
				true
			end
			
			class NullSink
				def write(_chunk); end
			end
		end
	end
end
