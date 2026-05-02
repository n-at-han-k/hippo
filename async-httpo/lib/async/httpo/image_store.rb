# frozen_string_literal: true

require "digest"
require "fileutils"

module Async
	module HTTPO
		# Filesystem-backed cache keyed by digest. Replace with anything that
		# implements cached?(digest), store(digest) { |writer| ... }, path_for(digest).
		class ImageStore
			def initialize(root)
				@root = root
				FileUtils.mkdir_p(@root)
			end
			
			def cached?(digest)
				File.exist?(path_for(digest))
			end
			
			def path_for(digest)
				algo, hash = digest.split(":", 2)
				File.join(@root, algo, hash)
			end
			
			# Stream bytes into a new blob, hashing as they arrive. Yields a
			# writer responding to `write(chunk)`. Returns the computed digest.
			# The blob is only renamed into place if the computed digest matches.
			def store(digest)
				target = path_for(digest)
				FileUtils.mkdir_p(File.dirname(target))
				
				temp = "#{target}.#{Process.pid}.#{Object.new.object_id}.tmp"
				sha = ::Digest::SHA256.new
				
				begin
					File.open(temp, "wb") do |file|
						yield Writer.new(file, sha)
					end
					
					computed = "sha256:#{sha.hexdigest}"
					
					if computed == digest
						File.rename(temp, target)
					else
						File.unlink(temp)
					end
					
					computed
				rescue
					File.unlink(temp) if File.exist?(temp)
					raise
				end
			end
			
			class Writer
				def initialize(file, sha)
					@file = file
					@sha = sha
				end
				
				def write(chunk)
					@sha.update(chunk)
					@file.write(chunk)
				end
			end
		end
	end
end
