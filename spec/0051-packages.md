# 0051: Packages

- **Version**: later
- **Status**: to review
- **Needs**: [0076](0076-modules-are-folders.md) to import them, [0041](0041-vex-commands.md) for the commands, and perhaps [0023](0023-capabilities.md)
- **Blocks**: nothing
- **Related**: [0042](0042-breaking-changes.md), [0060](0060-language-server.md)

## Why

Using the code of someone else means copying it into your own, and changing its imports.

## What it looks like

A package is a folder in `vex_packages`. It does not matter how it came there: `vex package install`, `git clone`, or a zip opened by hand.

```text
my-app
├── main.vex
├── vex.json
├── book
│   └── Book.vex
└── vex_packages
    └── claude
        └── mcp
            ├── vex.json
            ├── Server.vex
            └── transport
                └── Stdio.vex
```

```typescript
// main.vex
platform console

from book import Book
from claude.mcp import Server
from claude.mcp.transport import Stdio
```

## Rules

Where they are:

- **Every package is in `vex_packages`**, at the root of the project. Your own folders stay at the root.
- **The name of a package has two parts**, like `claude.mcp`, and it is in the folder `vex_packages/claude/mcp`.
- **The compiler only reads folders.** It never downloads anything, and needs no list of what is installed. This is why a package put there by hand works the same.
- **A dot always means a package.** Your own modules have [one level](0076-modules-are-folders.md), so `from book import Book` is yours, and `from claude.mcp import Server` is a package. There is no order to know, and a folder of yours can be named `claude`.
- **There is one version of each package**, since there is one folder for each name.
- **Only the `vex_packages` of the project is read**, never one inside a package. What a package needs is next to it.

Inside a package:

- **It uses its full name, even for its own files**: `module claude.mcp.transport`, and `from claude.mcp import Server`. The same line then means the same thing in the package, in the project and in another package, and nothing changes when it is installed.
- **Its `vex.json` says its name.** In its own repository, there is no `vex_packages/claude/mcp`: the name tells that `claude.mcp` is the folder of this `vex.json`.
- **Its root can hold modules**, unlike the one of a project, since they have a name to start with: `module claude.mcp`.
- **Its own folders have one level too**, like those of a project: `claude.mcp.transport`, and nothing deeper.

```json
{
  "name": "claude.mcp",
  "version": "1.2.0"
}
```

What the compiler says:

- **A folder that is not the name in `vex.json`.** A zip from GitHub opens as `mcp-main`, so this one will be frequent:

```text
vex_packages/claude/mcp-main holds the package claude.mcp. Rename this folder: mcp
```

- **A package that another one needs, and is not there:**

```text
vex_packages/claude/mcp/Server.vex:5:6
There is no package acme.http, which claude.mcp needs. Install it: vex package install acme/http
Or put it in vex_packages/acme/http.
```

What is not done on packages:

- **`vexc --format`, `--todos` and the tests of a project leave them out**: it is the code of someone else.
- **A package that is not formatted still compiles.** Today, `vexc` refuses to compile a program when one of its modules is not formatted. A package written with another version of Vex, which formats differently, would stop a project that can do nothing about it.

## Commands

With no central registry to host: a package comes from GitHub.

| Command | What it does |
|---|---|
| `vex package install <name1> <name2>` | Adds packages. |
| `vex package install` | Brings back every package that the project uses, in the exact same versions. |
| `vex package remove <name1> <name2>` | Removes them. |
| `vex package tree` | Shows them all, with those they use. |
| `vex package why <name>` | Says which package needs this one. |
| `vex package outdated` | Lists the newer versions available. |

- Versions follow [semantic versioning](https://semver.org), always.
- An app freezes the exact version of everything it uses. A package can accept a range of versions.

## Refused

- **Packages at the root, next to your own folders.** Nothing would tell your code from the code of others: what to format, what to test, what to delete.
- **`modules` and `packages` as the name of the folder.** The README already calls your own files modules, and a project can have its own folder named `packages`. `vex_packages` says whose it is.
- **Imports inside a package that start from the package**, like `from transport import Stdio`. The same line would mean one folder in a package, and another one in the project.

## How hard it is

Finding a package in `vex_packages` was tried with [0076](0076-modules-are-folders.md#how-hard-it-is): it is a few lines. `vex.json` and the commands were not tried. They are most of the work, and only the commands need the network.

In an editor, hover and [going to a declaration](0060-language-server.md) were tried on 2026-12-31 with packages read this way. From the files of a project, every name went to its line in `vex_packages`. Two functions of `src/vexc.ml` need to know packages:

- `project_files`, which lists the modules of a project, has to list those of `vex_packages` too. This was enough for the files of the project.
- `project_folder`, which finds the project of a file, has to go up from `vex_packages/claude/mcp/transport` to the project, or to the folder of `vex.json` in the package's own repository. Without it, a file of a package does not find the other files of this package.

It can be built in two steps: `vex_packages` and `vex.json` first, with packages put there by hand, then the commands.

## Tests

- A project with two packages, one that needs the other, and one with folders inside, compiled and with `--run`.
- The tests of a package, run in its own repository, then in `vex_packages`.
- What must not compile: a folder in the folder of a package's module, a folder that is not the name in `vex.json`, a package with no `vex.json`, one that is missing.
- A package that is not formatted, which must compile.
- Going to a declaration, from the project to a package, and between two files of a package.

## Questions

1. **From any address** that gives a folder, or only GitHub? Suggestion: only GitHub at first, since the others can be put there by hand.
2. **Who can use the name `claude`?** With no registry, nothing stops two people from choosing it. Suggestion: the first part is the owner on GitHub, and `vex package install` refuses a package where it is not.
3. **Names of GitHub that Vex cannot write**, like `acme-corp/vex-mcp`. Suggestion: a `-` of the owner becomes a `_`, and the second part is free. The repository `acme-corp/vex-mcp` can then hold the package `acme_corp.mcp`.
4. **Two packages need two versions** of a third one. Suggestion: refuse it, with a message that says who asks for what.
5. **A version whose code changed** after it was published must be seen. Suggestion: the frozen file keeps a hash of each package.
6. **How are the packages a project uses written**, in `vex.json` and in the frozen file? And how is a range of versions written?
7. **Is `vex_packages` committed?** Suggestion: each project chooses. Ignored by git, `vex package install` brings it back. A package put there by hand has to be committed.
8. **What may a package do?** Suggestion: [0023](0023-capabilities.md) comes first, since it makes the code of someone else safe to use.
9. **What can be imported from a package?** Everything, today, so each file is a promise to those who use it. Suggestion: decide it with [0042](0042-breaking-changes.md), which has the same question.
