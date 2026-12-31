# 0026: Unused variables in gray

- **Version**: later
- **Status**: outline
- **Needs**: nothing
- **Related**: [0079](0079-unread-results-in-lists.md), for the errors in a list

## Why

A variable that nothing reads is often a mistake, or something left behind. Today, nothing says it, except for a `Result` or a `Maybe`.

## The idea

- The editor grays it out, like an unused import.
- `vexc --format` does not remove it.

## Questions

1. **Does it compile?** The old roadmap said no. It is the rule for an unused import, a value that an arm names, and a stored `Result`. Suggestion: it does not compile either, since a warning only seen in one editor is easy to miss. `--run` would let it pass, to try things.
2. **Unused parameters and functions?** Suggestion: gray only. A contract can ask for a parameter that one type does not need.
3. **A parameter that holds a `Result` or a `Maybe`?** Today, a function that never reads it compiles, and the error is lost: `function (shop: Shop) label(order: Result<Integer, ConversionError>): String` can ignore `order`. A stored one, and one that an arm holds, must be read. Suggestion: the same rule for parameters, also in functions without a name.
