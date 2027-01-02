# 0083: Your own functions on any type

- **Version**: 0.4
- **Status**: accepted
- **Needs**: nothing
- **Related**: [0087](0087-accepts.md), which a program could then write itself, and [0024](0024-generic-constraints.md), what a `T` allows

## Why

A program can add functions to some built-in types only. This does not compile:

```typescript
function (request: HttpRequest) accepts(mime: Mime): Boolean {
  // ...
}
```

```text
error: type_not_allowed
message: Functions can only be added to declared types, enumerables, Integer, Float, Decimal, Symbol, String and Boolean, and HttpRequest is not one of them.
```

So the function goes on a type made only to hold it, like `type Requests { request: HttpRequest }`, or on a type that has nothing to do with it.

## Today

Each type was tried on 2027-01-02.

| | Types |
|---|---|
| Accepted | `Integer`, `Float`, `Decimal`, `Symbol`, `String`, `Boolean`, every built-in enumerable, `FormFile`, `Tcp`, `WebSocketText`, `WebSocketBytes`, `WebSocketClose`, `WebSocketRequest` |
| Refused | `HttpRequest`, `HttpResponse`, `HttpServer`, `Url`, `UrlPath`, `Port`, `Bytes`, `Path`, `File`, `Directory`, `Duration`, `FileSize`, `Date`, `Time`, `DateTime`, `Instant`, `Period`, `Tls`, `Stop`, `TcpConnection`, `WebSocket`, `Sqlite`, `SqliteConnection`, `PostgreSqlConnection` and others |
| Refused, and generic | `List`, `Map`, `Set`, `Maybe`, `Result`, `Secret`, `Sender` |

Nobody can guess this list: `Tcp` is accepted, and `Url` is not.

## In two steps

Each one is a change of its own, with its tests and its documentation:

1. **The types with no type parameter**, which is what `HttpRequest` needs.
2. **`List`, `Map`, `Set` and `Secret`**.

## Rules

- **Every built-in type that has values accepts functions, but those below**, with the rules that `String` has today: only new names, in a file named after the type, like `web/HttpRequest.vex`, seen only through an import.
- **Static functions too**, like `function Url.home(): Url`, since `String` accepts them today.
- **Names that are no type stay refused**: `Output`, `Input`, `Random`, `Clock` and `Assert`.
- **`Maybe` and `Result` stay refused** (2027-01-02). A function added to them could bring back `value_or`, [removed on purpose](../DECISIONS.md#results-maybes-and-match), and `ignore`, refused the same day.
- **`Task`, `Channel` and `Sender` stay refused** for now, since they follow rules of their own.
- **`Secret` accepts them too.** A function there can call `reveal()` and hide that it does, but any other function can already do this.
- **Unions and contracts stay refused**, as [decided](../DECISIONS.md#enumerables-unions-contracts-and-generics), the built-in ones too.
- **A function added to a generic type works for every `T`**, like on a type of the program: `function (list: List<T>) second<T>(): Maybe<T>`.
- **The rules on unread values do not change**: a function on a `List<T>` that only counts it cannot be called on a list of `Result`s.

## The cost

A function that a later version of Vex adds can have the name of yours, and your program then stops compiling. It is already so for `String`, and the message says it.

## Tests

One function on each type of the table, compiled and with `--run`, in one file and in a module. On `Maybe` and `Result`, it must not compile, and the message says to use `match`. The same name as a built-in function, which must not compile. Autocomplete, hover and going to a declaration on a function added to `HttpRequest`.
