# frozen_string_literal: true

require "async"
require "async/http/server"
require "async/http/endpoint"
require "async/httpo"
require "protocol/http/middleware"

# Stub runner. Replace with whatever actually executes the cached image.
# Receives the on-disk paths of cached blobs via `image_store.path_for(digest)`
# (not shown here; the runner needs access to the same ImageStore as the server)
# and writes raw output bytes to `output`.
class MyRunner
	def call(image:, command:, output:)
		output.write("would run #{command.inspect} against #{image}\n")
	end
end

store = Async::HTTPO::ImageStore.new("/var/cache/httpo")
runner = MyRunner.new

# Compose the HTTPO middleware on top of a fallback (here, NotFound).
app = Async::HTTPO::Server.new(
	::Protocol::HTTP::Middleware::NotFound,
	store: store,
	runner: runner
)

endpoint = Async::HTTP::Endpoint.parse("http://0.0.0.0:9292")

Async do
	Async::HTTP::Server.new(app, endpoint).run
end
