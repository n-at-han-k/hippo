# frozen_string_literal: true

require "async"
require "async/http/endpoint"
require "async/httpo"

endpoint = Async::HTTP::Endpoint.parse("https://localhost:9292")

Async do
	Async::HTTPO::Client.open(endpoint) do |client|
		response = client.run(
			image: "oci://registry.example.com/myrepo:latest",
			layout: "./my-oci-layout/",
			command: "bundle exec ruby -e 'puts 1'"
		)
		
		while chunk = response.read
			$stdout.write(chunk)
		end
	end
end
