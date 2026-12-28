# 0051: Packages

- **Version**: later
- **Status**: outline
- **Needs**: [0041](0041-vex-commands.md), [0050](0050-one-level-modules.md)

## Why

Using the code of someone else means copying it.

## The idea

With no central registry to host: a package comes from GitHub.

| Command | What it does |
|---|---|
| `vex package install <name1> <name2>` | Adds packages. |
| `vex package remove <name1> <name2>` | Removes them. |
| `vex package tree` | Shows them all, with those they use. |
| `vex package why <name>` | Says which package needs this one. |

- Versions follow [semantic versioning](https://semver.org), always.
- An app freezes the exact version of everything it uses. A package can accept a range of versions.
- Something lists the newer versions available, like `vex package outdated`.

## Questions

1. **From any address** that gives a folder, or only GitHub?
2. **Two packages need two versions** of a third one. Suggestion: refuse it, with a message that says who asks for what.
3. **A version whose code changed** after it was published must be seen. Suggestion: the frozen file keeps a hash of each package.
4. **What may a package do?** See [0023](0023-capabilities.md).
