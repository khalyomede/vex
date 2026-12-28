# 0060: The rest of the language server

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

The editor shows errors and formats. It does not answer the question asked most: what is this?

## The idea

- The type and the documentation of a value or a function, on hover.
- Going to where a name is declared.
- Completion.
- How to set it up in Neovim, Zed and Helix.

The documentation of your own code is the comment above it, written with `//` like any other, without its `// @todo` lines. That of a built-in is the one of the README, so it is written once.

## Questions

1. **In which order?** Suggestion: hover, then going to a declaration, then completion, from the easiest to the hardest. Completion has to understand code that is not finished, so it needs [0016](0016-every-syntax-error.md).
