# frozen_string_literal: true

require_relative "lib/async/httpo/version"

Gem::Specification.new do |spec|
	spec.name = "async-httpo"
	spec.version = Async::HTTPO::VERSION
	spec.summary = "Async HTTPO client and server."
	spec.authors = ["You"]
	spec.license = "MIT"
	
	spec.files = Dir.glob(["lib/**/*.rb", "examples/**/*.rb", "*.md", "*.gemspec"])
	spec.require_paths = ["lib"]
	
	spec.required_ruby_version = ">= 3.1"
	
	spec.add_dependency "async", "~> 2.0"
	spec.add_dependency "async-http", "~> 0.95"
	spec.add_dependency "protocol-httpo", "~> 0.1"
end
