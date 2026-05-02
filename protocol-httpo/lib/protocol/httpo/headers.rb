# frozen_string_literal: true

module Protocol
	module HTTPO
		# HTTP method used for HTTPO sessions.
		RUN = "RUN"
		
		# Media type for the bidirectional session stream that carries
		# line-delimited JSON envelopes interleaved with size-delimited blob bytes.
		SESSION_MEDIA_TYPE = "application/vnd.httpo.session+json-stream"
	end
end
