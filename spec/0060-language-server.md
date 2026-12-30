# 0060: The rest of the language server

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

The editor shows errors and formats. It does not answer the question asked most: what is this?

## The idea

- The type and the documentation of a value or a function, on hover.
- Going to where a name is declared.
- How to set it up in Neovim, Zed and Helix.

The documentation of your own code is the comment above it, written with `//` like any other, without its `// @todo` lines. That of a built-in is the one of the README, so it is written once.

[Autocomplete](0074-autocomplete.md) came first, on 2026-12-30: it finds the type of any value, which hover needs too. Hover is next, then going to a declaration.
