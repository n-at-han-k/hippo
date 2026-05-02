# frozen_string_literal: true

require "json"
require "set"

module Protocol
	module HTTPO
		# Reads an OCI image layout directory and enumerates the descriptors it
		# transitively references. Pure file I/O - no network, no async.
		#
		# An OCI image layout is a directory containing:
		#   oci-layout              - version marker
		#   index.json              - entry point referencing image manifests
		#   blobs/<algo>/<digest>   - content-addressable blobs
		class Layout
			def initialize(path)
				@path = path
			end
			
			attr :path
			
			# Parsed contents of index.json.
			def index
				@index ||= JSON.parse(File.read(File.join(@path, "index.json")))
			end
			
			# Flat list of descriptors for every blob the image transitively
			# depends on, including image manifests, configs, and layers.
			def descriptors
				result = []
				seen = Set.new
				
				index["manifests"].each do |descriptor|
					walk(descriptor, result, seen)
				end
				
				result
			end
			
			# Open a blob by digest for reading. Yields the IO; caller does not
			# need to close.
			def open_blob(digest, &block)
				File.open(blob_path(digest), "rb", &block)
			end
			
			# Filesystem path to a blob given its digest.
			def blob_path(digest)
				algo, hash = digest.split(":", 2)
				File.join(@path, "blobs", algo, hash)
			end
			
			private
			
			def walk(descriptor, result, seen)
				return if seen.include?(descriptor["digest"])
				seen << descriptor["digest"]
				result << descriptor
				
				media_type = descriptor["mediaType"]
				
				if media_type&.include?("manifest") || media_type&.include?("index")
					content = JSON.parse(File.read(blob_path(descriptor["digest"])))
					
					walk(content["config"], result, seen) if content["config"]
					content["layers"]&.each { |layer| walk(layer, result, seen) }
					content["manifests"]&.each { |child| walk(child, result, seen) }
				end
			end
		end
	end
end
