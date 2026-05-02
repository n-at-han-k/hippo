# frozen_string_literal: true

module Protocol
	module HTTPO
		# Writes HTTPO's framing to any sink responding to `write(chunk)` - that
		# is, the Protocol::HTTP::Body::Writable contract.
		#
		# The format is intentionally trivial: lines are written followed by a
		# single "\n", and bytes are written verbatim. The reader knows whether
		# the next message is a line or `n` bytes from the protocol state, not
		# from anything in the framing itself.
		class FramedWriter
			def initialize(body)
				@body = body
			end
			
			# Write a single message as a line. The argument should already be a
			# serialized String (e.g. JSON.dump output); this method does not
			# encode for you.
			def write_line(line)
				@body.write(line + "\n")
			end
			
			# Write `chunk` as raw bytes.
			def write_bytes(chunk)
				@body.write(chunk)
			end
		end
	end
end
