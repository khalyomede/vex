# 0027: Headers on a WebSocket client

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

Some servers ask for a token, a cookie or an origin before they open a WebSocket.

## The idea

`with_header(name =, value =)` on a `WebSocketRequest`, the same as on an `HttpRequest`, with the same `InvalidHeaderError`. The headers of the handshake itself are refused.

## Questions

None yet. It uses the names of [0025](0025-custom-headers.md) once they exist.
