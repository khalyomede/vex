# 0072: `origins` on an `HttpServer`

- **Version**: 0.4, after [0071](0071-forms-with-files.md)
- **Status**: done
- **Needs**: nothing
- **Changed by**: [0077](0077-url-path.md), where the paths of `open_to_every_site` are of the type `UrlPath`, and [0073](0073-url-from-its-parts.md), where an origin is written `"https://example.com".to_url()`

## Why

A page of any site can make the browser of its visitor send a `POST` to your server, with the cookies of the visitor. Your server cannot tell it from a request of its own pages. This attack is called CSRF.

`request.json<Book>()` is protected by its content type. `body()`, `text()` and [`form<T>()`](0071-forms-with-files.md) are not. Tried on 2026-12-29: a form sent with `Origin: https://evil.example` reaches the handler, and gets its 200.

## What it looks like

One list for the whole server:

<!-- skip -->
```typescript
variable server: HttpServer = HttpServer(
  port = Port(value = 8080),
  origins = [Url(value = "https://example.com"), Url(value = "http://localhost:8080")],
  max_connections = 1000,
  max_body_size = FileSize(value = 1, unit = FileSizeUnit.MegaBytes),
  header_timeout = Duration(value = 10, unit = DurationUnit.Seconds),
  stop_timeout = Duration(value = 5, unit = DurationUnit.Seconds)
)
```

A server that only programs call lets no page in: `origins = List<Url>()`.

Some paths must take a `POST` from any site, like a public API, or the page where a bank sends a customer back. They are written too:

<!-- skip -->
```typescript
variable server: HttpServer = HttpServer(
  port = Port(value = 8080),
  origins = [Url(value = "https://example.com")],
  open_to_every_site = ["/payments/return"],
  // ...
)
```

## API

- `HttpServer` takes two arguments more: `origins: List<Url>`, which is required, and `open_to_every_site: List<String>`, which may be left out, like `tls` on an `HttpRequest`. No path is open then.
- `HttpResponse.websocket` loses its argument `origins`.

<!-- skip -->
```typescript
function HttpResponse.websocket(max_message_size: FileSize, ping_every: Duration, handler: async function (socket: WebSocket): WebSocketClose): HttpResponse
```

## Rules

What is checked:

- **A `POST`, a `PUT`, a `PATCH` or a `DELETE`, and a request that asks for a WebSocket.** When its origin is not in the list, it gets a 403.
- **`GET`, `HEAD` and `OPTIONS` are not checked**, since a link to your site from another one is a `GET`. So a `GET` must change nothing, like deleting a book or logging out. The README says so.
- **A request without an `Origin` is let in.** It comes from a program, like `curl` or a webhook. Browsers always send one with the four methods above, and with a WebSocket, as the [standard](https://fetch.spec.whatwg.org/#append-a-request-origin-header) says.
- **The server answers before the handler, and before it reads the body**, then closes the connection, like for a body over `max_body_size`.

The list:

- **An origin is compared by its scheme, its host and its port**, with the rules that a WebSocket has today. One written in the code with a path, or that starts with `ws://`, does not compile.
- **Your own site is in the list too.** The server cannot know its address: a proxy in front has another one.
- **There is no `"*"`.** `open_to_every_site = ["/"]` opens the whole server, and says it.
- **The origin `null` is refused**, like for a WebSocket: any site can make its page send it. A page with the policy `no-referrer` sends it with its forms, even to its own site. The README and the message of the 403 say to use `same-origin` instead.
- **It can be made while the program starts**, like from a file, since it is an ordinary list. Most programs write both addresses, the one of the site and the one of the computer they are written on.

The open paths:

- **A path covers itself and what is below it**: `/payments/return` covers `/payments/return/42`, and not `/payments/returned`.
- **They are written in the code**, like `max_connections`, so a review sees them. The compiler checks that each one starts with `/`, and has no empty part, no `.`, no `..`, no `?`, no `#`, no `*` and nothing like `%20`.
- **They are compared with `request.path()`**, the text that the handler reads. A request whose path holds a `.` or a `..` as a part is never open, so `/payments/return/../../books` is checked.
- **They are open for WebSockets too.**

What it does not do:

- **It does not let a page of another site read an answer.** The handler still says that, with `HttpHeader.AccessControlAllowOrigin`.
- **It does not say who the visitor is.** A program can write any `Origin`, or none.

## The message

A 403 with a text, since the first one to see it is often the author of the server:

`This server takes nothing from the pages of https://www.example.com: this site is not in its origins.`

For `null`:

`This server takes nothing from a page that does not say its site. A page of its own needs the header "referrer-policy: same-origin", instead of "no-referrer".`

For an `Origin` that is not the one of a site, like a `ws://` or two of them:

`This server takes nothing from this page: its header "origin" is not the start of a site's address, like https://example.com.`

## Compiled, `--run` and the playground

The first two do the same. The playground has no network, so `serve` stops the program there, but the arguments are checked.

## What programs have to change

- **Each `HttpServer` needs `origins`.** The compiler shows each place. In this repository, 42 programs of `tests` and `examples` make one.
- **Each `HttpResponse.websocket` loses `origins`**, which goes to the server. The message says so. In this repository, 31 programs have one. 0.4 already changes this argument, from a `String` to a [`Url`](0070-url.md).

## What changed while building it

- **An open path with a `*`, or with something like `%20`, does not compile.** `/hooks/*` and `/caf%C3%A9` would never match: a path is compared as `request.path()` gives it, where `%C3%A9` is already `é`.
- **A third message**, for an `Origin` that is not the one of a site.
- **An empty `Origin` is like none**, as it was for a WebSocket.
- **A body over `max_body_size` gets its 413**, whatever the origin, and is not read either.
- **An `HttpServer` was five numbers copied everywhere.** With its lists, it is now kept once in memory and counted, like an `HttpRequest`. Nothing changes in a program.

## Tests

- Each method, with an origin of the list, another one, `null`, none, and a text that is no origin.
- An origin with the usual port written or not, with capitals, and one with the right host and another scheme or port.
- An empty list.
- An open path, what is below it, one that only starts the same, one with `..`, and one written with `%2F` or `%2E%2E`.
- A WebSocket from a site of the list, from another one, and on an open path.
- A large body from another site, which must not be read.
- Each mistake that the compiler must see, in both lists.

## Refused

All of 2026-12-29.

- **Comparing `Origin` with the header `Host`**, as Go does since its version 1.25, so that your own site needs no list. nginx changes `Host` unless its settings say otherwise, so the forms of the site itself would fail behind it. A list also shows who is let in.
- **A function that says which requests are open.** It can say anything, and a mistake in it opens the server.
- **No open path for now.** A public API that pages of any site call would no longer be possible in Vex.
- **Keeping `origins` on `HttpResponse.websocket`.** Two lists can differ by mistake.
- **`origins` that may be left out**, as an empty list. Old programs would compile, and their own forms would get a 403 while running.
