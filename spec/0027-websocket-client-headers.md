# 0027: Headers on a WebSocket client

- **Version**: later
- **Status**: outline
- **Needs**: [0086](0086-headers.md)

## Why

Some servers ask for a token, a cookie or an origin before they open a WebSocket.

## The idea

`with_header(name =, value =)` on a `WebSocketRequest`, the same as on an `HttpRequest`, with the same `InvalidHeaderError`. The headers of the handshake itself are refused.

## Questions

None yet. It takes the names of [0086](0086-headers.md), `HttpHeader` and `HttpCustomHeader`.
