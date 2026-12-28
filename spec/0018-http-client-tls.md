# 0018: `https://` and `wss://` in the clients

- **Version**: 0.4
- **Status**: outline
- **Needs**: [0003](0003-tls.md)

## Why

`HttpRequest` and `WebSocketRequest` only speak in plain text, so most public APIs are out of reach.

## The idea

Nothing new to learn: a URL starting with `https://` or `wss://` works. The certificates of the computer are trusted.

- `HttpError` and `WebSocketConnectError` get the errors of TLS.
- The messages that say "https comes later" go away.
- `HttpServer` still leaves HTTPS to a proxy in front.

Once [0003](0003-tls.md) is done, this is a small change: both clients read and write their connection in about six places of the C runtime.

## Questions

1. **How does a request trust other certificates?** With a field `tls`, once [default values](0013-default-values.md) exist: `tls: Tls = Tls.system()`. Suggestion: yes.
2. **Redirections** are not followed today. An API behind HTTPS often has some. Suggestion: leave them to the program, as now.
