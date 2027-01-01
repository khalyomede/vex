# 0055: JSON Lines

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

Logs and large exports often have one JSON value on each line.

## What works already

A [LineReader](../STANDARD_LIBRARY.md#linereader) reads a file line by line, in constant memory, and `line.text().parse_json<Book>()` reads each one. This item is only a shorter way.

## The idea

Reading one value for each line, from a `LineReader` or an `InputReader`, with an error that says which line is wrong.

## Questions

1. **Is it worth a function**, since it can be written today? Suggestion: an example in the README first, and wait for people to ask.
