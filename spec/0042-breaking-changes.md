# 0042: `vex check breaking`

- **Version**: later
- **Status**: outline
- **Needs**: [0041](0041-vex-commands.md)

## Why

Semantic versions are a promise that people make by hand, and often break.

## The idea

A command that compares the public types and functions between two commits, and says whether the new version breaks the code that uses it, and where.

## Questions

1. **What is public?** Everything in a module is, today.
2. **A change of behavior with the same signature** cannot be seen. The command should say what it does not check.
3. **Adding a type to a union** breaks each `match` on it. Suggestion: it counts as a break.
