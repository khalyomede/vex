# 0087: What a client accepts

- **Version**: 0.4
- **Status**: accepted
- **Needs**: [0085](0085-mime-type.md), [0086](0086-headers.md)
- **Related**: [0083](0083-functions-on-any-type.md), which lets a program write such a function

## Why

A server that answers a 404 in JSON to a program, and in HTML to a browser, has to know what the client wants. Nothing reads it today.

```typescript
function (router: HttpRouter) nothing_at(request: HttpRequest): HttpResponse {
  return match request.accepts(mime = Mime.TextHtml) {
    Boolean.True -> HttpResponse.html(status = HttpStatus.NotFound, content = "<h1>Nothing here.</h1>")
    Boolean.False -> HttpResponse.json(status = HttpStatus.NotFound, content = NotFound(message = "Nothing here."))
  }
}
```

## API

<!-- skip -->
```typescript
function (request: HttpRequest) accepts(mime: Mime): Boolean
```

## Rules

- **It reads the header `accept`**, as its name says. `content-type` says what the body of this request is, and a `GET` has none.
- **`*/*` and `application/*` match too**: `Mime.ApplicationJson` is accepted by `application/json`, by `application/*` and by `*/*`.
- **The most precise one decides**, as [the standard](https://www.rfc-editor.org/rfc/rfc9110#section-12.5.1) says: with `text/*, text/plain;q=0`, `text/html` is accepted, and `text/plain` is not. A `q` is a weight from 0 to 1, and 0 is a refusal.
- **No `accept` at all means that everything is accepted**, as the standard says too.
- **A header that cannot be read is as if it were not there**, like `accept: ;;;`, so everything is accepted. The documentation says so.
- **The other weights are not looked at.** The answer is whether the client accepts it, not whether it prefers it.

## Ask for the HTML first

Browsers send something like `text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8`. This `*/*` accepts JSON, so a server that asks for `Mime.ApplicationJson` first answers JSON to browsers. The documentation has to say it, with the sample above:

| Client | `accept` | `Mime.TextHtml` | `Mime.ApplicationJson` |
|---|---|---|---|
| A browser | `text/html,...,*/*;q=0.8` | yes | yes |
| A program that wants JSON | `application/json` | no | yes |
| `curl` | `*/*` | yes | yes |

## Tests

What browsers and `curl` send, no header, an empty one, `q=0`, `text/*`, `*/*` with a precise refusal, a header sent twice, a header that cannot be read, and the case of the names.

## Refused

- **`request.preferred(among = [Mime.TextHtml, Mime.ApplicationJson])`** (2027-01-02), which reads the weights and chooses. `accepts` is closer to the name of the header.
