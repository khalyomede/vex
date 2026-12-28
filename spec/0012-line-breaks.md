# 0012: `String.line_break()`

- **Version**: 0.4
- **Status**: to review
- **Needs**: nothing

## Why

A backslash is a plain character in Vex: `"C:\notes"` is a path, with no surprise. So `"\n"` is a backslash and an `n`, and a line break can only be written with a multi-line text. It is heavy for a single one.

## What it looks like

```typescript
variable line_break: String = String.line_break()

// Two lines
variable address: String = "10 Downing Street${line_break}London"

// A line break at the end
variable line: String = "${address}${line_break}"
```

## API

<!-- skip -->
```typescript
function String.line_break(): String
```

## Rules

- **It is `\n`**, on every system, like the line breaks of multi-line texts.
- **The backslash does not change**: it still has no special meaning.
- **It works anywhere a text does**, like `lines.join(separator = String.line_break())`.

## Compiled, `--run` and the playground

The same everywhere.

## Questions

1. **At the start or the end of a text**, `${...}` is enough, once the line break is in a variable. Is a shorter way needed, like `text.with_line_break()`? Suggestion: no, there would be two ways to write one thing.
2. **Tabs, and the `\r\n` of many protocols**: `String.tab()` and `String.carriage_return()`? Suggestion: both, in the same change, since they cannot be written today without a trick.
