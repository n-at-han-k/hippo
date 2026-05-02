# httpo

Two gems implementing HTTPO, a stateful protocol over HTTP/2 for negotiating
and running OCI image-based workloads.

- `protocol-httpo/` - wire-protocol code: framing, OCI layout walker, errors,
  constants. Depends only on `protocol-http`.
- `async-httpo/` - client and server built on `async-http`. Depends on
  `protocol-httpo` and `async-http`.

The split mirrors `protocol-http1` / `async-http` and `protocol-websocket` /
`async-websocket` in the wider Async ecosystem.

See each gem's README for usage.
