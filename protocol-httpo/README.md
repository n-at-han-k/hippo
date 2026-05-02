# protocol-httpo

Wire-protocol pieces for HTTPO: framed reader and writer, OCI image layout
walker, error classes and constants. No async, no I/O policy - pure code that
speaks the HTTPO framing on top of any `Protocol::HTTP::Body::Readable` or
`Protocol::HTTP::Body::Writable`.

Pair with `async-httpo` (or any other transport) for an actual client/server.

## Layout

- `Protocol::HTTPO::FramedReader` - line + size-delimited message parser.
- `Protocol::HTTPO::FramedWriter` - matching writer.
- `Protocol::HTTPO::Layout` - reads OCI image layouts, enumerates descriptors.
- `Protocol::HTTPO::RUN`, `Protocol::HTTPO::SESSION_MEDIA_TYPE` - constants.
- `Protocol::HTTPO::Error` and subclasses.

## Wire format

A session is one HTTP/2 request with method `RUN` and content type
`application/vnd.httpo.session+json-stream`. The request and response bodies
each carry a stream of line-delimited JSON envelopes interleaved with
size-delimited blob bytes. The reader knows which is next from protocol state,
not from the framing itself.

```
client  -> {"image":"oci://...","descriptors":[...]}
server  <- {"missing":[...]}
client  -> {"sending":"sha256:...","size":N}\n<N bytes>
server  <- {"verified":"sha256:..."}    or  {"rejected":"sha256:...","reason":"..."}
...
server  <- {"accepted":true}
client  -> {"type":"run","command":"..."}
client  -> [closes request body]
server  <- [raw runner output until response body closes]
```
