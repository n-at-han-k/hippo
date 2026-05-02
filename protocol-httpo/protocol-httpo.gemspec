# frozen_string_literal: true

require_relative "lib/protocol/httpo/version"

Gem::Specification.new do |spec|
	spec.name = "protocol-httpo"
	spec.version = Protocol::HTTPO::VERSION
	spec.summary = "Wire-protocol implementation of HTTPO."
	spec.authors = ["You"]
	spec.license = "MIT"
	
	spec.files = Dir.glob(["lib/**/*.rb", "*.md", "*.gemspec"])
	spec.require_paths = ["lib"]
	
	spec.required_ruby_version = ">= 3.1"
	
	spec.add_dependency "protocol-http", "~> 0.62"
end
