# 0077: `UrlPath`

- **Version**: 0.4, before [0073](0073-url-from-its-parts.md)
- **Status**: done
- **Needs**: [0070](0070-url.md), [0072](0072-http-server-origins.md), [0013](0013-default-values.md), all done
- **Blocks**: [0073](0073-url-from-its-parts.md), whose `Url` takes one for its `path`

It was built in two parts:

1. **The type**, with its functions and the check of what is written in the code. Done on 2026-12-31. It only adds to the language, and is all that [0073](0073-url-from-its-parts.md) needs.
2. **What uses it**: `request.path()`, `with_path`, `Url.path()` and `open_to_every_site`. Done on 2026-12-31 too. It changes programs, so it is a change of its own.

## Why

The path of a URL was a `String`, or a list of texts. All of this was tried on 2026-12-31.

**A path that never matches compiles.** Both are always false, and nothing says so:

```typescript
request.path().equals(value = "hello")
request.path().equals(value = "/hello?name=ada")
```

**A mistake in a list compiles too.** This gives `/books%2Fnew/caf%25C3%25A9`, a page that does not exist:

```typescript
library.with_path(segments = ["books/new", "caf%C3%A9"])
```

**The `/` of a value looks like any other.** `request.path()` gives `/books/AC/DC` for `/books/AC%2FDC`. A handler that cuts this text at each `/` finds the book `AC`.

**A client writes what it wants in your logs.** `"nothing at ${path}"` holds a line break when the client sent `%0A`, so it can add a line that looks like one of yours.

**Nothing writes the path of a link.** `"/books/${id}"`, in a page or in the header `location`, leads to another page when `id` is `42/delete`. A `Url` has functions for this, but it needs a host.

[`Path`](../STANDARD_LIBRARY.md#path) does not help. It is for files: it accepts `payments/return`, `../../books`, `/payments?id=42#top` and `C:\payments`, and never writes a `%`.

## What it looks like

A path is made from its segments, what is between two `/`:

```typescript
// /books/new
variable form: UrlPath = UrlPath(segments = ["books", "new"])

// /books/AC%2FDC, when the title is "AC/DC"
variable book: UrlPath = UrlPath(segments = ["books", title])

// /
variable home: UrlPath = UrlPath.root()
```

The paths that every site can use:

```typescript
// Before
open_to_every_site = ["/payments/return", "/ping"]

// After
open_to_every_site = [
  UrlPath(segments = ["payments", "return"]),
  UrlPath(segments = ["ping"])
]
```

The path of a URL:

```typescript
// Before
variable page: Url = library.with_path(segments = ["books", id])

// After
variable page: Url = library.with_path(path = UrlPath(segments = ["books", id]))
```

A handler with several routes, and one with an id. Before:

```typescript
function (library: Library) answer(request: HttpRequest): HttpResponse {
  variable path: String = request.path()

  return match path.equals(value = "/books") {
    Boolean.True -> library.every_book()
    Boolean.False -> match path.starts_with(value = "/books/") {
      Boolean.True -> match path.split(separator = "/").get(index = 2) {
        Maybe.Some(id: String) -> library.book(id = id)
        Maybe.None -> library.nothing_at(path = path)
      }
      Boolean.False -> library.nothing_at(path = path)
    }
  }
}
```

After:

```typescript
function (library: Library) answer(request: HttpRequest): HttpResponse {
  variable path: UrlPath = request.path()

  return match path.equals(value = UrlPath(segments = ["books"])) {
    Boolean.True -> library.every_book()
    Boolean.False -> match path.starts_with(value = UrlPath(segments = ["books"])) {
      Boolean.True -> match path.segments().get(index = 1) {
        Maybe.Some(id: String) -> library.book(id = id)
        Maybe.None -> library.nothing_at(path = path)
      }
      Boolean.False -> library.nothing_at(path = path)
    }
  }
}
```

What each one answers, tried with a type written in Vex that stands for `UrlPath`:

| Request | Before | After |
|---|---|---|
| `/books` | every book | every book |
| `/books/42` | book `42` | book `42` |
| `/books/AC%2FDC` | book `AC` | book `AC/DC` |
| `/bookshop` | nothing | nothing |
| `/books/42/reviews` | book `42` | book `42` |

The last one is wrong in both. To take only `/books/42`, the handler reads the id, then compares the whole path: `path.equals(value = UrlPath(segments = ["books", id]))`.

## API

<!-- skip -->
```typescript
type UrlPath {
  segments: List<String>
}

function UrlPath.root(): UrlPath

function (path: UrlPath) segments(): List<String>
function (path: UrlPath) starts_with(value: UrlPath): Boolean
function (path: UrlPath) equals(value: UrlPath): Boolean
function (path: UrlPath) to_string(): String
```

What changes elsewhere:

<!-- skip -->
```typescript
function (request: HttpRequest) path(): UrlPath
function (url: Url) path(): UrlPath
function (url: Url) with_path(path: UrlPath): Url

type HttpServer {
  // ...
  open_to_every_site: List<UrlPath> = List<UrlPath>()
}
```

`Url.from_parts` kept its list until [0073](0073-url-from-its-parts.md) removed it.

## Rules

Making one:

- **It cannot fail**, so `UrlPath(...)` always gives a `UrlPath`, and never a `Result`. What comes from a value is written like `with_path` writes it today: a space is `%20`, a `/` is `%2F`, and a `.` or a `..` alone is `%2E` or `%2E%2E`.
- **A mistake written in the code does not compile.** The compiler looks at each text of the list, also around a `${...}`:

  | Written | Why |
  |---|---|
  | `["books/new"]`, `["/books"]`, `["books/${id}"]` | A segment has no `/`. The message gives the right list: `["books", "new"]`. It gives none when it is not sure, as with a `%2F`. |
  | `["books", "", "new"]` | Nothing is between two `/`. |
  | `["books", ".."]`, `["."]` | It would not lead to the folder above. |
  | `["caf%C3%A9"]` | A segment is the plain text: `café`. It would be written twice. |

- **This is a check of the code, not of the value.** The same text in a variable compiles, and is written with `%`. So moving a text to a variable never changes the type of the call. It is also how to write a `/` that belongs to a name, like `AC/DC`, and the message says so.
- **An empty text at the end of the list gives a path that ends with `/`**, like today: `["books", ""]` is `/books/`. It is another path than `/books`.
- **`/` alone is `UrlPath.root()`.** An empty list written in the code does not compile, and neither do `[""]` and `["/"]`: the message gives `UrlPath.root()`. When the list is only known while running, both give `/`.
- **`UrlPath.root()` counts as written in the code**, unlike other functions, since the compiler knows what it gives.

Reading one:

- **`to_string()` and `"${path}"` give the text of a URL**, `/caf%C3%A9`. So it goes in a link, in the header `location` and in a log as it is, with no line break and no quote.
- **`segments()` gives the plain texts**, `["café"]`. The root gives an empty list, and `/books/` gives `["books", ""]`.
- **A path is always written the same way.** `/a:b` and `/a%3Ab` are the same path, and `to_string()` gives `/a%3Ab`. The text of a `Url` still never changes: only its `path()` does this.
- **Two paths are equal when their segments are.** So `/a%2Fb` and `/a/b` are now two paths.
- **`starts_with` compares whole segments**: `/books/42` starts with `/books`, and `/bookshop` does not. Every path starts with `/`.

In a `Url`:

- **The root writes no path**: `https://example.com`, as an empty list does today.

In `open_to_every_site`:

- **A path opens what `starts_with` says**, so the server and the handler use the same rule, on the same value.
- **A path with a `.` or a `..` is never open**, also when its `/` are written `%2F`, like `/payments/return%2F..%2Fbooks`. This does not change.
- **`/payments%2Freturn` is no longer open** when `/payments/return` is. It is one segment, `payments/return`, and the handler now sees it so. It was open since both read `/payments/return`.
- **The whole server is `[UrlPath.root()]`.**
- **They are still written in the code**, with no variable and no `${...}`.
- **A `*`, a `?` and a `#` still do not compile there**, and neither does an empty text at the end. They are fine in other paths, where they are written with a `%`, but this path would look open and never match.
- The other mistakes that it refuses today, like a missing first `/`, cannot be written any more, or are refused in every path.

What it does not do:

- **It is not read from a text**: there is no `"/books".to_url_path()`. A whole URL has [`to_url()`](0073-url-from-its-parts.md).
- **It is not read from JSON, a form or a row.** Write its `to_string()`.
- **An empty id still leads to the list**: `["books", id]` gives `/books/` when `id` is empty, like today. Check an id that comes from a user.

## What programs have to change

All of this but `request.path()` is new in 0.4, so it breaks no released program.

- **`request.path()` was in 0.3.** `path.equals(value = "/hello")` becomes `path.equals(value = UrlPath(segments = ["hello"]))`. It is the most common line of a server, and it gets longer. The message of the compiler gives the new text. For `starts_with(value = "/books/")`, it gives `UrlPath(segments = ["books"])`: with an empty text at the end, it would never be true for `/books/42`. Here, 25 lines in 23 programs call it, and about 15 compare it.
- **`with_path`**: 34 lines in 19 programs.
- **`open_to_every_site`**: 3 programs.
- **The samples of the README**: 5 read a path, 3 call `with_path`, and 1 opens a path.

## Compiled, `--run` and the playground

The three do the same. The playground has no network, but makes and reads paths.

## How it is built

- **It keeps one text**, the one of `to_string()`. So `equals` compares two texts, `starts_with` looks at the start of one, and only `segments()` cuts and decodes.
- **The check of the code** is `check_segments`, in `src/vexc.ml`, used for each `UrlPath` that is written. `check_open_path` adds what only `open_to_every_site` refuses.
- **Its text is no field**: `path.value` does not compile, since the way it is kept can change. `Assert.equal` shows it as it is written in the code, `UrlPath(segments = ["books"])`.
- **A server makes this text for each request.** `HttpServer` was measured before and after, on 2026-12-31: about 3.2 µs of processor for each request, both times. The largest difference is 4%, for a long path that the handler compares with two others, each made for this request.

## Tests

- Segments with a space, `/`, `?`, `#`, `%`, `&`, `+`, `:`, a letter with an accent, a line break, `.`, `..`, `...` and nothing, sent to an `HttpServer` that gives back its `segments()`.
- Each mistake that the compiler must see, alone and around a `${...}`, and the same texts in a variable.
- The root, an empty list and `[""]`, written in the code and known only while running.
- `equals` and `starts_with` with `/books`, `/books/`, `/books/42`, `/bookshop`, `/`, `//` and `/a%2Fb`.
- `open_to_every_site` with every request of [0072](0072-http-server-origins.md), where only `/payments%2Freturn%2F42` changes.
- A `Url` whose path has a `%`, a `//` or a `/` at its end, read and given back by `with_path`.

## Refused

All of 2026-12-31.

- **One text, `UrlPath(value = "/payments/return")`.** It is shorter, but a missing `/`, a `//`, a `?` or a `/` at the end are then mistakes to look for, and a value inside needs another function.
- **The name `parts`**, which came first. A URL has segments, like in `with_path` today. A [`Path`](../STANDARD_LIBRARY.md#path) of files had parts then, and has segments too since [0088](0088-path-from-segments.md).
- **Using `Path`**, which is for files, and accepts what is no path of a URL.
- **A `Result` when a value holds a `/`**, like `Port`. `UrlPath(segments = ["books", id])` would have an error to handle each time, `AC/DC` could not be sent, and `request.path()` could give a path that `UrlPath(...)` refuses. An error for `.` and `..` was [refused for the same reason](../DECISIONS.md#http).
- **Keeping `request.path()` a `String`**, so that handlers stay short and no released program changes. A wrong comparison would still compile, and `open_to_every_site` would not compare what the handler sees.
- **An empty list for `/`**, `UrlPath(segments = List<String>())`, with no new function. Nobody sees there that it opens the whole server.
