# 0018: `https://` and `wss://` in the clients

- **Version**: 0.4
- **Status**: done
- **Needs**: [0003](0003-tls.md)

## Why

`HttpRequest` and `WebSocketRequest` only spoke in plain text, so most public APIs were out of reach.

## What it looks like

Nothing new to learn: a URL starting with `https://` or `wss://` works.

```typescript
variable books: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "https://example.com/books", body = Bytes(value = []))

// For a server of your own: tls comes from Tls.trusting.
variable ours: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "https://localhost:8443/books", body = Bytes(value = []), tls = tls)

// Follows up to 5 redirects.
variable moved: HttpRequest = books.with_redirects(maximum = 5)
```

## API

<!-- skip -->
```typescript
HttpRequest(method: HttpMethod, url: String, body: Bytes, tls: Tls = Tls.system())
WebSocketRequest(url: String, max_message_size: FileSize, ping_every: Duration, tls: Tls = Tls.system())

function (request: HttpRequest) with_redirects(maximum: Integer): HttpRequest
```

## Rules

- **The certificate is always checked**, by the rules of [0003](0003-tls.md). `tls` says which ones are trusted, and may be left out.
- **`within` covers TLS too**, with the message of the request.
- **A connection that is cut is an error**, also for a body that lasts until the end of the connection.
- **Redirects are not followed**, unless the request says how many. The [standard library](../STANDARD_LIBRARY.md#with_redirects-httprequest) says what is sent next, and what is a `RedirectError`.
- **`HttpServer` still leaves HTTPS to a proxy in front.**

## Errors

- `HttpError` gets `CertificateError`, `TlsProtocolError`, `ConnectionLostError` and `RedirectError`.
- `WebSocketConnectError` gets the first three.

## How it is built

- **One place reads and writes**, with TLS or without: `vex_Wire` in `src/runtime/http.c`, and the argument `link` in `vexc --run`.
- **A server does not hold OpenSSL**: what `vex_Wire` does with TLS is in `vex_tls_hooks`, which only a client sets.
- **After a wait, TLS wants the same bytes again.** So a ping of a WebSocket goes after those that TLS was given, and not only after the frame being written.

## Tests

- `tests/tls/https.vex` asks a server that speaks TLS in front of its own plain one: large bodies, a server slow to read, wrong certificates, connections that are cut, requests that are given up, and redirects. Compiled and with `--run`, it says the same.
- `tests/programs/http_redirects_ok.vex` has every rule of redirects, without TLS.

## Not in this version

- HTTP/2.
- A connection kept for the next request.
- While a large body is sent with `https://`, an early answer is not read: a server that refuses it and hangs up gives a `ConnectionLostError`.
