# 0026: Unused variables in gray

- **Version**: later
- **Status**: outline
- **Needs**: nothing
- **Related**: [0079](0079-unread-results-in-lists.md), for the errors in a list, and [0080](0080-unread-parameters.md), for those in a parameter

## Why

A variable that nothing reads is often a mistake, or something left behind. Today, nothing says it, except for a `Result` or a `Maybe`.

## The idea

- The editor grays it out, like an unused import.
- `vexc --format` does not remove it.

## Questions

1. **Does it compile?** The old roadmap said no. It is the rule for an unused import, a value that an arm names, and a stored `Result`. Suggestion: it does not compile either, since a warning only seen in one editor is easy to miss. `--run` would let it pass, to try things.
2. **Unused parameters and functions?** Suggestion: gray only. A contract can ask for a parameter that one type does not need.
3. **A parameter that holds a `Result` or a `Maybe`?** Moved to [0080](0080-unread-parameters.md): it must be read, like a variable.
