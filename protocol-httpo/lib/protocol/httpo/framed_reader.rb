# frozen_string_literal: true

require_relative "error"

module Protocol
	module HTTPO
		# Reads HTTPO's framing - line-delimited JSON envelopes interleaved with
		# size-delimited blob bytes - from any object responding to `read` that
		# returns String chunks or nil at end-of-stream (i.e. the
		# Protocol::HTTP::Body::Readable contract).
		#
		# The reader holds a leftover buffer between calls so callers can switch
		# freely between line-mode and size-mode without losing bytes at message
		# boundaries.
		class FramedReader
			def initialize(body)
				@body = body
				@buffer = String.new(encoding: Encoding::BINARY)
			end
			
			# Read up to and including the next "\n" and return the line without
			# the terminator.
			#
			# @raises [ProtocolError] if the stream ends before a newline is seen.
			def read_line
				loop do
					if newline_index = @buffer.index("\n")
						line = @buffer.byteslice(0, newline_index)
						@buffer = @buffer.byteslice(newline_index + 1, @buffer.bytesize - newline_index - 1)
						return line
					end
					
					chunk = @body.read or raise ProtocolError, "Unexpected end of stream while reading line"
					@buffer << chunk
				end
			end
			
			# Read exactly `n` bytes and return them as a single String.
			#
			# @raises [ProtocolError] if the stream ends before `n` bytes arrive.
			def read_bytes(n)
				while @buffer.bytesize < n
					chunk = @body.read or raise ProtocolError, "Unexpected end of stream while reading #{n} bytes"
					@buffer << chunk
				end
				
				bytes = @buffer.byteslice(0, n)
				@buffer = @buffer.byteslice(n, @buffer.bytesize - n)
				bytes
			end
			
			# Stream exactly `n` bytes from the body to `sink` (anything responding
			# to `write(chunk)`) without buffering them all in memory.
			#
			# @raises [ProtocolError] if the stream ends before `n` bytes arrive.
			def stream_bytes(n, sink)
				remaining = n
				
				if @buffer.bytesize > 0
					take = [@buffer.bytesize, remaining].min
					sink.write(@buffer.byteslice(0, take))
					@buffer = @buffer.byteslice(take, @buffer.bytesize - take)
					remaining -= take
				end
				
				while remaining > 0
					chunk = @body.read or raise ProtocolError, "Unexpected end of stream while streaming #{n} bytes"
					
					if chunk.bytesize <= remaining
						sink.write(chunk)
						remaining -= chunk.bytesize
					else
						sink.write(chunk.byteslice(0, remaining))
						@buffer << chunk.byteslice(remaining, chunk.bytesize - remaining)
						remaining = 0
					end
				end
			end
		end
	end
end
