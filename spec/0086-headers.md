# 0086: A type for the headers

- **Version**: 0.4
- **Status**: accepted
- **Needs**: [0084](0084-header-names.md)
- **Blocks**: [0087](0087-accepts.md)
- **Replaces**: [0025](0025-custom-headers.md), sending a header that `HttpHeader` does not have
- **Related**: [0027](0027-websocket-client-headers.md), the headers of a WebSocket client

## Why

`headers()` gives a `Map<String, String>`, whose names are in lowercase. This compiles, and never finds anything:

```typescript
// Always Maybe.None
request.headers().get(key = "Content-Type")
```

It was tried on 2027-01-02, on a response that has this header. A misspelled name does the same. `with_header` has no such problem, since it takes an `HttpHeader`.

## What it looks like

```typescript
match request.headers().get(name = HttpHeader.ContentType) {
  Maybe.Some(content_type: String) -> content_type
  Maybe.None -> "none"
}
```

```typescript
// A header that HttpHeader does not have
request.headers().get(name = HttpCustomHeader(name = "x-request-id"))
```

## API

<!-- skip -->
```typescript
type HttpCustomHeader {
  name: String
}

union HttpHeaderName {
  HttpHeader
  HttpCustomHeader
}

function (request: HttpRequest) headers(): HttpHeaders
function (response: HttpResponse) headers(): HttpHeaders

function (headers: HttpHeaders) get(name: HttpHeaderName): Maybe<String>
function (headers: HttpHeaders) values(name: HttpHeaderName): List<String>
function (headers: HttpHeaders) has(name: HttpHeaderName): Boolean
function (headers: HttpHeaders) entries(): List<Entry<String, String>>

function (request: HttpRequest) with_header(name: HttpHeaderName, value: String): Result<HttpRequest, InvalidHeaderError>
function (response: HttpResponse) with_header(name: HttpHeaderName, value: String): Result<HttpResponse, InvalidHeaderError>
```

## Rules

- **A header of `HttpHeader` is found by its variant**, so a misspelled name does not compile.
- **The case of a name never matters**, as the standard says, also in an `HttpCustomHeader`.
- **One `get`, which takes a union.** It is not a function with two types of arguments, which was [refused](../DECISIONS.md#types-and-functions): a value that goes into a union is already converted today. A program with its own enumerable in place of `HttpHeader` was tried on 2027-01-02, and works.
- **A name of `HttpHeader` in an `HttpCustomHeader` is refused**, like `"Content-Type"`, so each header is written in one way. Written in the code, it does not compile, and the message gives the variant. Known only while running, making it gives a `Result`, like any type with a [`new`](../README.md#check-at-instantiation-new).
- **An `HttpCustomHeader` reads the headers that the server or the client writes itself**, like `content-length`, and `with_header` refuses them, as it does today.
- **`with_header` takes the same union**, so a program can send `x-request-id`.
- **The parts of `content-type`** are read from its text, with [`to_content_type()`](0085-mime-type.md).
- **A header sent twice**: `get` gives its values joined with `, `, as today, and `values` gives each one apart. It is needed for `set-cookie`, whose values can hold a comma.

## What the compiler needs

**A built-in enumerable cannot join a union today.** `union HeaderName { HttpMethod  Custom }` gives `Unknown type 'HttpMethod'`, even when it is imported, and the message is wrong. The union above needs it to work, at least inside the standard library.

## What programs have to change

`headers()` was in 0.3, so `headers().get(key = "content-type")` becomes `headers().get(name = HttpHeader.ContentType)`. The message of the compiler can give the new line. Here, 9 lines call `headers()`, one of them in `src/library/FormBody.vex`.

## Tests

- The same header found by its variant, and by an `HttpCustomHeader` for one that has no variant, with every case of the letters.
- A header sent twice, and two `set-cookie` with a comma in their values, on a server and on the client.
- A custom header sent by `with_header`, on a request and on a response, and one that the server writes itself, which is refused.
- A name that `HttpHeader` has, and one with a space or a line break, in the code and known only while running.
- The old `headers().get(key = "content-type")`, whose message gives the new line.

## Refused

All of 2027-01-02.

- **A `String` in the union**, for `get(name = "x-request-id")`. It is shorter, but it changes the language for every union, and `get(name = "Content-Type")` would compile next to `get(name = HttpHeader.ContentType)`.
- **Two functions, `get` and `get_custom`**: the union needs only one.
- **The name `Headers`**: every type of HTTP starts with `Http`.
