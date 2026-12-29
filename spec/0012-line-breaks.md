# 0012: `String.line_break()`, `String.tab()` and `String.carriage_return()`

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing

## Why

A backslash is a plain character in Vex: `"C:\notes"` is a path, with no surprise. So `"\n"` is a backslash and an `n`, and a line break can only be written with a multi-line text. It is heavy for a single one. The `\r\n` of many protocols needs a trick with `Bytes`, and nobody can see a tab typed between quotes.

## What it looks like

```typescript
variable line_break: String = String.line_break()

// Two lines
variable address: String = "10 Downing Street${line_break}London"

// A line break at the end
variable line: String = "${address}${line_break}"

// A tab between two texts
variable row: String = ["Dune", "412"].join(separator = String.tab())
```

## API

<!-- skip -->
```typescript
function String.line_break(): String
function String.carriage_return(): String
function String.tab(): String
```

## Rules

- **`line_break` is `\n`**, on every system, like the line breaks of multi-line texts.
- **`carriage_return` is `\r`, and `tab` is `\t`**. The end of a line of HTTP is a carriage return, then a line break: `"${carriage_return}${line_break}"`.
- **The backslash does not change**: it still has no special meaning.
- **They work anywhere a text does**, like `lines.join(separator = String.line_break())`.
- **They are function calls**, like the others. A constructor that can fail gives a `Result` when it is given one, and they cannot be the key of a map written with `[ ]`.
- **At the start or the end of a text**, `${...}` is enough: there is no `text.with_line_break()`, which would be a second way to write one thing.
- **A project cannot declare a function with one of these names** on `String`.

## Compiled, `--run` and the playground

The same everywhere.
