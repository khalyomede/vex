# 0017: `Command`, for command line tools

- **Version**: later
- **Status**: outline
- **Needs**: [0013](0013-default-values.md)

## Why

Vex runs in a console, but a program cannot read its own arguments today. A tool with commands and options is then impossible to write.

## The idea

A type that describes a command, and does the rest:

- arguments, options with a value, like `--output report.txt`, and flags, like `--force`;
- commands inside commands, to any depth, like `vex self check`;
- values checked and turned into your types, with a clear message when they are wrong;
- `--help` made from the descriptions, with the list of the commands inside, and a manual page.

The [`vex`](0041-vex-commands.md) command itself has this shape: it is a good first user, at least on paper, since the compiler is written in OCaml.

## Questions

1. **How do the values reach the program?** Suggestion: a type of yours whose fields are the options, filled like `parse_json` does, so a misspelled option does not compile.
2. **Is there a simple way first**, like `Arguments.all(): List<String>`? Suggestion: yes. It is small, and useful on its own.
3. **Environment variables** are read nowhere today either. Same item, or another?
