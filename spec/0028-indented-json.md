# 0028: Indented JSON

- **Version**: later
- **Status**: outline
- **Needs**: [0013](0013-default-values.md)

## Why

`to_json()` writes everything on one line: good for a network, hard to read in a file or a log.

## The idea

`book.to_json(compact = Boolean.False, indent_size = 2)`. With default values, `to_json()` stays compact.

## Questions

1. **Two arguments that depend on each other**: what does `compact = Boolean.True, indent_size = 2` mean? Suggestion: only `indent_size`, where 0 is one line.
2. **`HttpResponse.json`** too? Suggestion: no, it speaks to programs.
