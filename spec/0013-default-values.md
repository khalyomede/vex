# 0013: Default values

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing

## Why

Every argument is always written, even when it is nearly always the same. It also blocked other items: a new argument on a built-in function breaks every program that calls it. [0014](0014-limit-on-console-input.md), [0015](0015-limit-on-awaiting-tasks.md), [0028](0028-indented-json.md) and [0073](0073-url-from-its-parts.md) waited for this one.

## What it looks like

<!-- skip -->
```typescript
type Page {
  number: Integer
  size: Integer = 20
}

function (library: Library) find(text: String, only_available: Boolean = Boolean.False): List<Book> {
  // ...
}

// size is 20
variable first: Page = Page(number = 1)

// only_available is Boolean.False
variable found: List<Book> = library.find(text = "Dune")
```

## Rules

- **A default is written in the code**, like `20` or `Duration(value = 5, unit = DurationUnit.Seconds)`, and checked while compiling. It cannot call `Clock.now()`, nor use another parameter. Five functions always give the same value, so they can be one: `Duration.forever()`, `Tls.system()`, `String.line_break()`, `String.tab()` and `String.carriage_return()`.
- **It is part of the signature**, so the place that declares it is the only one that knows it.
- **Any argument can have one**, first or last: arguments are named, so their place does not matter.
- **An argument written with the default value stays.** `vexc --format` never removes it, since it can be there to be seen.
- **Leaving it out and writing it are the same**, also for the type that the call gives.
- **It comes just after the type**, before the other names of a field: `first_name: String = "Ada" json "firstName"`.
- **A generic type can have some**, like `items: List<T> = List<T>()`.
- **Reading data does not take it.** A field missing in JSON, in a form or in a row stays an error: the default is for who writes the code, not for who sends the data.
- **A `new` can have some too**, and they are the ones of the type then.
- **A contract cannot give one.** The type behind it could have another, and the call would not say which.
- **A function with no name cannot have some**: who calls it only sees its type.

## No hidden rules

A default is a value that the call does not show. Three things keep it visible:

- the editor shows it in gray in the call, while `Ctrl+Option` or `Ctrl+Alt` is held: `library.find(text = "Dune", only_available = Boolean.False)`;
- when an argument with no default is missing, the message lists those that have one, with their values;
- a built-in only gets a default when it is what people expect without looking.

## No limit

`within` is a `Duration`, so no limit is one too:

<!-- skip -->
```typescript
function Duration.forever(): Duration
```

It is the longest one there is, about 292,000 years, with nothing special to learn. No built-in takes it by default: a program that waits forever says so.

## The built-ins

| Built-in | Argument | Default |
|---|---|---|
| `HttpServer` | `max_connections` | 1000 |
| `HttpServer` | `max_body_size` | 1 MB |
| `HttpServer` | `header_timeout`, `stop_timeout` | 30 seconds |
| `channel.receive`, `sender.send` | `within` | 30 seconds |
| `socket.receive`, on a `WebSocket` | `within` | 1 hour |
| `HttpRequest`, `WebSocketRequest` | `tls` | `Tls.system()`, as before |
| `Time` | `microsecond` | 0, as [0001](0001-dates-and-times.md) said |

The `port` of an `HttpServer` stays required. No program changes: these arguments were required, and can still be written.

The other items add their own: [0014](0014-limit-on-console-input.md) for the console, [0015](0015-limit-on-awaiting-tasks.md) for `tasks.all`, and [0028](0028-indented-json.md) for `to_json`. More built-ins can get some later, when we meet them.

## Compiled, `--run` and the playground

The checker adds the missing arguments to each call, so nothing changes after it. A default is checked once, where it is declared (`default_value` in `src/vexc.ml`). Those of the built-ins are in `built_in_defaults`.

## Tests

- Defaults in a type, a `new`, a function, a static function and a generic type.
- What must not compile: a default of the wrong type, one that fails its `new`, one that uses a parameter, one in a contract.
