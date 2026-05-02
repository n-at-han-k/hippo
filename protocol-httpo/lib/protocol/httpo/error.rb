# frozen_string_literal: true

require "protocol/http/error"

module Protocol
	module HTTPO
		class Error < ::Protocol::HTTP::Error
		end
		
		class ProtocolError < Error
		end
		
		class DigestMismatchError < Error
			def initialize(digest, reason)
				super("Digest #{digest} rejected: #{reason}")
				@digest = digest
				@reason = reason
			end
			
			attr :digest
			attr :reason
		end
		
		class RetriesExhaustedError < Error
			def initialize(digest, attempts)
				super("Gave up on #{digest} after #{attempts} attempts")
				@digest = digest
				@attempts = attempts
			end
			
			attr :digest
			attr :attempts
		end
	end
end
