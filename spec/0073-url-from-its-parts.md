# 0073: `Url` from its parts, and written texts read while compiling

- **Version**: 0.4, after [0077](0077-url-path.md)
- **Status**: done, on 2026-12-31
- **Needs**: [0077](0077-url-path.md), [0070](0070-url.md), [0069](0069-port.md), [0013](0013-default-values.md)

## Why

All of this was tried on 2026-12-29.

**Making a `Url` from its parts is heavy.** `Url.from_parts` takes five arguments, also when two are enough. It gives a `Result` even when every part is written in the code, so there is an error to handle that cannot happen. And nothing sees a misspelled domain, like `example.con`:

```typescript
// Does not compile: this is a Result<Url, InvalidUrlError>.
variable library: Url = Url.from_parts(
  scheme = UrlScheme.Https,
  host = "example.com",
  port = Maybe.Some(value = Port(value = 8080)),
  path = List<String>(),
  query = Map<String, String>()
)
```

**A wrong host is found late.** Both compile, and only fail once they connect:

```typescript
variable redis: Tcp = Tcp(host = "exa mple.com/evil", port = Port(value = 6379))

// Which port is it?
variable other: Tcp = Tcp(host = "https://redis.example.com:6379/books", port = Port(value = 6380))
```

**A date written as a text is not checked while compiling.** `Date(year = 2026, month = Month.February, day = 30)` does not compile, but `"2026-02-30".to_date()` does, and gives a `Result`. Today, only a constructor gives the plain value when all its arguments are written in the code.

## What it looks like

A `Url` is made from its parts. What it does not need is left out:

```typescript
// https://example.com
variable site: Url = Url(scheme = UrlScheme.Https, base = "example", domain = Maybe.Some(value = Domain.Com))

// https://api.example.com:8080/books?page=2
variable books: Url = Url(
  scheme = UrlScheme.Https,
  base = "api.example",
  domain = Maybe.Some(value = Domain.Com),
  port = Maybe.Some(value = Port(value = 8080)),
  path = UrlPath(segments = ["books"]),
  query = ["page": "2"]
)

// http://localhost
variable local: Url = Url(scheme = UrlScheme.Http, base = "localhost")
```

A whole URL is a text that is read. Written in the code, it is checked by the compiler and gives the `Url`. Otherwise, it gives a `Result`:

```typescript
variable library: Url = "https://example.com:8080/books".to_url()

function (text: String) read_url(): Result<Url, InvalidUrlError> {
  return text.to_url()
}
```

Dates follow the same rule:

```typescript
variable birthday: Date = "1990-02-28".to_date()

// Does not compile: February 1990 has 28 days.
variable wrong: Date = "1990-02-30".to_date()
```

A `Tcp` and a `PostgreSqlConnection` take a `Url` too:

```typescript
variable redis: Tcp = Tcp(url = "tcp://redis.example.com:6379".to_url())

variable library: PostgreSqlConnection = PostgreSqlConnection(
  url = "postgresql://localhost:5432".to_url(),
  database = "library",
  user = "librarian",
  password = Maybe.None,
  tls = Maybe.None,
  max_connections = 10
)
```

A host known only while running goes in `base`, and gives a `Result`:

```typescript
// For "db.example.com": https://db.example.com/status
function (host: String) status_page(): Result<Url, InvalidUrlError> {
  return Url(scheme = UrlScheme.Https, base = host, path = UrlPath(segments = ["status"]))
}
```

## API

<!-- skip -->
```typescript
// Com, Org, Fr, Uk... one variant for each domain of IANA.
enumerable Domain {
  // ...
}

type Url {
  scheme: UrlScheme
  base: String
  domain: Maybe<Domain> = Maybe.None
  port: Maybe<Port> = Maybe.None
  path: UrlPath = UrlPath.root()
  query: Map<String, String> = Map<String, String>()
}

function (text: String) to_url(): Result<Url, InvalidUrlError>

enumerable UrlScheme {
  Http
  Https
  Ws
  Wss
  Tcp
  PostgreSql
}

type Tcp {
  url: Url
}

type PostgreSqlConnection {
  url: Url
  database: String
  user: String
  password: Maybe<Secret<String>>
  tls: Maybe<Tls>
  max_connections: Integer
}
```

`Url(value = ...)` and `Url.from_parts(...)` are removed. The other functions of `Url` do not change: `scheme()`, `host()`, `port()`, `path()`, `query()`, `with_port`, `with_path`, `with_query` and `to_string()`.

## Rules

For `Url`:

- **It follows the rule of every constructor**: a `Url` when all its arguments are written in the code, and a `Result<Url, InvalidUrlError>` otherwise.
- **These are arguments, not fields.** A `Url` keeps its text, and its functions read it, however it was made. `host()` gives the base and the domain together, as a `String`.
- **What the program wrote is never changed**, as today: `to_string()` gives the text that `to_url()` read.
- **A text with a value inside still does not compile**, in `"https://example.com/${id}".to_url()`. An `id` like `7/delete` would lead to another page. The message says to use `with_path(path = UrlPath(segments = ["books", id]))`, which writes it `7%2Fdelete`.
- **A wrong scheme or a wrong origin written in the code still does not compile**, in an `HttpRequest`, a `WebSocketRequest` and `origins`, for both ways to make a `Url`.

For `base` and `domain`:

- **`domain` is the last part of the host**, and `base` is all that comes before: `api.example.co` and `Domain.Uk` for `api.example.co.uk`.
- **A host with no domain leaves it out**: `localhost`, `db`, `127.0.0.1`, `::1`, or a private name like `db.internal`. An IP address with a domain is an error.
- **`base` follows the rules that a host has today**: letters from a to z, digits, `-`, `.` and `_`, or an IP address. An IPv6 address is written without brackets. A port, a path or a scheme inside is an `InvalidUrlError` that says so.
- **A base written in the code that ends with a domain does not compile when `domain` is left out**, like `base = "example.com"`. There is one way to write it, and the message gives it. A base with no dot is fine, like `app`, which is also a domain. A base known only while running is not looked at, since a whole host often comes from a file.
- **`to_url()` accepts any domain**, as today. So a new one can be used before `vexc` knows it.

For `Domain`:

- **Its variants come from the [list of IANA](https://data.iana.org/TLD/tlds-alpha-by-domain.txt)**, 1,435 on 2026-12-29, and come with `vexc`, like those of `Timezone`.
- **A variant is the name with a capital, and without `-`**: `com` is `Domain.Com`, and `xn--fiqs8s` is `Domain.Xnfiqs8s`. No two names of the list give the same variant.
- **A domain that IANA removes stays**, so a program does not stop compiling.
- **A `match` on it needs an arm for each**, like for `Timezone`.
- **It only sees a misspelled domain**, like `.con`, and not a misspelled name, like `exampel.com`.

For `path` and `query`:

- **`path` is a [`UrlPath`](0077-url-path.md)**, like what `path()` gives, so it cannot be wrong. Left out, it is `UrlPath.root()`, which writes no path: `https://example.com`.
- **A path with a value inside makes the call a `Result`**, as any argument that is not written in the code, though a path never fails. `with_path` on a URL written in the code gives the `Url`.
- **`query` has the name of the function that reads it**, and is encoded like by `with_query`.

For `Tcp` and `PostgreSqlConnection`:

- **They take a whole `Url`**, in an argument `url`, like `HttpRequest` and `WebSocketRequest`. It replaces `host` and `port`: with two ports, one would be dropped.
- **Two schemes are new**: `UrlScheme.Tcp`, for `tcp://`, and `UrlScheme.PostgreSql`, for `postgresql://`. Each type takes its own.
- **A wrong scheme does not compile when the URL is written there.** Otherwise, `connect` and the queries give a `UrlSchemeError`. So `TcpConnectError` and the three unions of errors of PostgreSQL get one arm more.
- **A `tcp://` with no port is an `InvalidUrlError`**: no port is the usual one. `port()` gives 5432 for a `postgresql://` with no port, like 443 for `https://`.
- **A path or a query is refused in the same way as a wrong scheme**, since neither type can use one. The name of the database stays in `database`, and the message says so.
- **`tcp://` and `postgresql://` do not say whether TLS is used.** `secure` and `tls` still do.
- **A user name or a password in the URL is still refused.** So the usual `postgresql://user:password@host/library` of many hosting services is an `InvalidUrlError`, and has to be given in parts.

For texts written in the code:

- **A built-in function that reads a text runs while compiling when the text is written in the code**, with no `${...}`. A wrong text does not compile, and a right one gives the value directly.
- **These functions are** `to_url`, `to_date`, `to_time`, `to_date_time`, `to_instant`, `to_timezone`, `to_path`, `to_integer`, `to_float`, `to_decimal`, `parse_hex` and `parse_base64`.
- **`parse_json` stays a `Result`.** What it reads is data from elsewhere, and a value known in advance is written `Book(title = "Dune")`.
- **A text in a variable gives a `Result`**, as for a constructor.
- **A function of the program does not change**, also when it reads a text. Only its `new` runs while compiling.

## What programs have to change

- **`Url`, `Tcp`, `PostgreSqlConnection` and dates are new in 0.4**, so changing them now breaks no released program. After 0.4, it will.
- **In this repository**, about 300 lines in 86 files have `Url(value = ...)`. The message of the compiler gives the new text, and a script can change them. The samples of [0072](0072-http-server-origins.md) change too.
- **Each `Tcp` and each `PostgreSqlConnection` changes too**: about 30 lines in 15 files here.
- **`to_path`, `to_integer`, `to_float` and `to_decimal` were in 0.3.** A program that matches on `"12".to_integer()` no longer compiles, and has to write `12`. In this repository, about 50 written texts are read by one of the twelve functions, mostly in tests and samples that show an error. Those need a variable.

## Compiled, `--run` and the playground

The compiler already runs constructors with the interpreter of `--run`. It will run these functions the same way, so the three do the same.

## How it is built

`Domain` is made like `Timezone`: a file `src/domains.txt`, which a script of `tools` writes from the list of IANA.

## Tests

- Each of the twelve functions, with a right text, a wrong one, one with `${...}`, and one in a variable.
- A `base` with a port, a path, a scheme, a space, brackets, a letter with an accent, an IPv4 and an IPv6 address, and an empty one. Each written in the code and known only while running.
- A `base` that ends with a domain, with `domain` left out, given, and known only while running.
- A `path` left out, `UrlPath.root()`, one written in the code, and one with a value inside.
- A `Url` with each argument left out, sent to an `HttpServer` that gives back what it got.
- A wrong scheme and a wrong origin, with both ways to make a `Url`.
- `Tcp` and `PostgreSqlConnection` with each scheme, no port, a path and a query, written in the code and known only while running.

## Settled while building

- **What comes after the host and the port of a `Tcp` or a `PostgreSqlConnection` is refused, also a `/` alone**, like in `origins`.
- **A base written in the code is checked also when another part is only known while running.** So is a missing port after `tcp://`.
- **A number read from a written text counts as written in the code**: `Port(value = "8080".to_integer())` is a `Port`.
- **`url.value` is gone**, like the text of a `UrlPath`. A failed `Assert.equal` shows a `Url` as `"https://example.com".to_url()`.
- **The message of an `InvalidUrlError` says what a base can hold.** It is the same for every wrong URL. The compiler says what is wrong in one that is written in the code.
- **A program holds the text of the domains it names**, and all of them only when it reads a `Domain` from JSON or from a form.

## Refused

All of 2026-12-29, but the first one.

- **`path` as a text**, `Maybe.Some(value = "/books")` (2026-12-31). This spec had it until [`UrlPath`](0077-url-path.md), which cannot miss its first `/`. It is no `Maybe`, since a URL with no path leads to `/`.
- **`Url.parse(value = text)`.** Reading a text starts from the text, like `to_date()`, `to_path()` and `parse_hex()`. `Bytes.from_hex(text = ...)` was replaced for this reason.
- **The host of a `Url` as one text**, like `Host(value = "example.com")`. Nothing would see a misspelled domain.
- **A type `Host` for `Tcp` and `PostgreSqlConnection`**, made of a `base` and a `domain`. They take a whole `Url`.
- **Keeping their argument `port` next to the `Url`.** The two could differ.
- **Only the scheme and the host in `Url(...)`**, with the rest given by `with_port`, `with_path` and `with_query`. These functions stay, to change a `Url` that exists.
- **`domain = Domain.Com` and `port = Port(value = 8080)` without `Maybe.Some`.** Both can be left out, so they are a `Maybe`, and Vex never converts a value by itself.
- **`HttpScheme`** instead of `UrlScheme`. A `Url` is also the one of a WebSocket, with `ws://` and `wss://`, and two types of URLs were refused in [0070](0070-url.md).
