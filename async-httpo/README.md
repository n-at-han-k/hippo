# async-httpo

Async client and server for HTTPO, built on `async-http` and `protocol-httpo`.

## Client

```ruby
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
```

The client opens an HTTP/2 session, sends the OCI manifest, uploads any blobs
the server doesn't have (pipelined, with bounded concurrency and per-blob
retry), then sends the run command. The response body is the runner's raw
output.

Constructor options:
- `in_flight:` - max concurrent blob uploads (default 2).
- `max_blob_retries:` - per-blob retry budget (default 3).

## Server

```ruby
require "async/http/server"
require "async/http/endpoint"
require "async/httpo"
require "protocol/http/middleware"

class MyRunner
  def call(image:, command:, output:)
    # Execute the cached image, write bytes to `output`.
  end
end

store = Async::HTTPO::ImageStore.new("/var/cache/httpo")
runner = MyRunner.new

app = Async::HTTPO::Server.new(
  ::Protocol::HTTP::Middleware::NotFound,
  store: store,
  runner: runner
)

endpoint = Async::HTTP::Endpoint.parse("http://0.0.0.0:9292")

Async do
  Async::HTTP::Server.new(app, endpoint).run
end
```

The server is a `Protocol::HTTP::Middleware`. It handles `RUN` requests and
delegates anything else. Verification is strict: blob markers must match the
missing list, and digest mismatches are rejected per-blob (the client may
retry).

## Components

- `Async::HTTPO::Client` - endpoint-scoped client.
- `Async::HTTPO::Server` - middleware.
- `Async::HTTPO::ImageStore` - filesystem-backed CAS for cached blobs.
