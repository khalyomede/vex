# 0013: Default values

- **Version**: 0.4
- **Status**: to review
- **Needs**: nothing

## Why

Every argument is always written, even when it is nearly always the same. It also blocks other items: a new argument on a built-in function breaks every program that calls it. [0014](0014-limit-on-console-input.md), [0015](0015-limit-on-awaiting-tasks.md), [0028](0028-indented-json.md) and [0073](0073-url-from-its-parts.md) wait for this one.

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

- **A default is written in the code**, like `20` or `Duration(value = 5, unit = DurationUnit.Seconds)`, and checked while compiling. It cannot call `Clock.now()`, nor use another parameter.
- **It is part of the signature**, so the place that declares it is the only one that knows it.
- **Any argument can have one**, first or last: arguments are named, so their place does not matter.
- **An argument written with the default value stays.** `vexc --format` never removes it, since it can be there to be seen.
- **A `new` can have some too**, and they are the ones of the type then.
- **A contract cannot give one.** The type behind it could have another, and the call would not say which.
- **A function with no name cannot have some**: who calls it only sees its type.

## No hidden rules

A default is a value that the call does not show. Three things keep it visible:

- the editor shows it in gray in the call: `library.find(text = "Dune", only_available = Boolean.False)`;
- when an argument with no default is missing, the message lists those that have one, with their values;
- a built-in only gets a default when it is what people expect without looking.

## The built-ins

| Built-in | Argument | Default |
|---|---|---|
| `Input.line`, `reader.next` | `within` | no limit, as today |
| `tasks.all` | `within` | no limit, as today |
| `to_json` | `compact`, `indent_size` | compact, as today |

`HttpRequest` and `WebSocketRequest` have one already: `tls` is `Tls.system()` when it is left out, since [0018](0018-http-client-tls.md). The checker adds it on its own (`system_tls` in `src/vexc.ml`), until this spec replaces it with an ordinary default.

These three only add an argument, so no program changes. The arguments that are required today, on channels, on `HttpServer` and on the clients, are the second question.

## Compiled, `--run` and the playground

The compiler adds the missing arguments before anything else, so nothing changes after it.

## Tests

- Defaults in a type, a `new`, a function, a static function and a generic type.
- What must not compile: a default of the wrong type, one that fails its `new`, one that uses a parameter, one in a contract.

## Questions

1. **How is "no limit" written?** `within` is a `Duration`, and none means forever. Suggestion: `Duration.forever()`, the longest one there is. The signature then says `within: Duration = Duration.forever()`, with nothing special to learn.
2. **Which required arguments get a default?** On 2026-12-21, the `within` of channels and the settings of `HttpServer` were made required only until defaults exist. Suggestion: change that, and keep them required. A forgotten limit is how a program waits forever or fills its memory, and the call would no longer show it.
3. **Reading JSON**: does a missing field take the default of its type? Suggestion: no, a missing field stays an error. The default is for who writes the code, not for who sends the data.
4. **A generic field**, like `items: List<T> = List<T>()`: allowed? Suggestion: yes.
