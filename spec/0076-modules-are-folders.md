# 0076: Modules are folders

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing
- **Blocks**: [0051](0051-packages.md), which imports packages the same way
- **Replaces**: [0050](0050-one-level-modules.md)
- **Related**: [0042](0042-breaking-changes.md), [0060](0060-language-server.md)

## Why

- **`app` says nothing.** The program and every module name it, and it is the same word in each project.
- **A name can only be declared once in a project.** With the [packages](0051-packages.md) of other people, two of them will declare a `Server` sooner or later, and nobody can rename the code of someone else.

## What it looks like

```text
my-app
├── main.vex
├── book
│   ├── Book.vex
│   └── Book_test.vex
└── geography
    └── Longitude.vex
```

```typescript
// main.vex
platform console

from book import Book
from geography import Longitude
```

```typescript
// book/Book.vex
module book

type Book {
  title: String
}
```

When two folders declare the same name, an import gives it another one:

```typescript
from web import Server
from mcp import Server as McpServer

variable web: Server = Server(name = "web")
variable tools: McpServer = McpServer(name = "tools")
```

## Rules

Folders:

- **`from book import Book` is the file `book/Book.vex`**, from the folder of the project.
- **There is one level of folders.** The name of a module never has a dot, and `geography/units` cannot be one. A dot is for the code of other people: `from claude.mcp import Server` is a [package](0051-packages.md). So a line always tells whose code it is.
- **A file in a folder starts with `module`** and the name of this folder: `module geography`. When they differ, it does not compile, as today.
- **A program at the root has no `module` line.** `platform console` already says that it is a program.
- **A program in a folder has both lines**, like a test. `module book` in `book/Book_test.vex` tells where the root is: one folder above.
- **A module is always in a folder**, even in a program of two files. The root only holds programs.
- **`app` means nothing special any more.** A folder can have this name.
- **A folder at the root cannot be named `vex`**, which is where the built-ins come from.

Names:

- **A name is declared once in a folder**, and no longer once in a project.
- **Nothing you declare can have the name of a built-in**, like `Url`, even in a project that never imports this built-in, and in a package too. `Url` is then the same thing in every program.
- **This now includes `Output`, `Input`, `Random` and `Clock`.** Today, they are the only four that a type can be named like.
- **So a new built-in can stop a program or a package from compiling**, until its own type has another name. The changelog lists the new names under "Changed", as it does today. `as` does not help here: it renames an import, not what a package declares.

Renaming:

- **`as` gives another name to what is imported**, in this file only. It is the only name it has there: `Server` is unknown, unless another import gives it.
- **It works wherever the name is written**: `McpServer(...)`, `McpServer.start()`, `List<McpServer>`, and the arms of a `match`.
- **Two imports with the same name do not compile** in one file, and the message proposes `as`.
- **The new name follows the same rules as a type**: capitalized words with no `_`, which is not the name of a built-in, and which nothing else has in this file.
- **An import can be renamed when nothing has the same name.** The line says it, so nothing is hidden. Otherwise, removing one import could stop another one from compiling.
- **A built-in can be renamed too**: `from vex import Random as VexRandom`.
- **The functions added to a built-in cannot be renamed.** `from text import String` gives the built-in `String`, with the functions of `text/String.vex`.
- **`as` stays free as a name**, like `doc` and `json`: a field can be written `as: String`.
- **`vexc --format` sorts a renamed import by its first name.**

Messages:

- **They say a type as the file calls it**, so the code of a message can be copied. A type that the file does not import, and whose name two folders have, is said with its folder:

```text
main.vex:15:24
Expected Server, but this is McpServer.

main.vex:18:31
Expected McpServer, but this is web.Server.
```

## Refused

- **`module app` everywhere**, whatever the folder: it was [0050](0050-one-level-modules.md). Only folders can tell two `Server` apart.
- **Looking next to the file that imports**, so that `from units import Degree` works inside `geography`. The same line would mean two things in two files.
- **Folders in folders**, like `from geography.units import Degree`. It was the first version, built on 2026-12-31, and never released. With one level, the modules of a project are a list that can be read at once, and nobody has to choose where a folder goes. The cost: a large project has many folders at its root.
- **A module at the root**, next to `main.vex`. `from book import Book` would be `Book.vex` or `book/Book.vex`: two places for one line.
- **A type with the name of a built-in, in the files that do not import this built-in.** `Url` would be two things in one project, and a reader would have to look at the imports to know which one. When Vex adds a type like `Longitude`, the one of Vex is the one to use.

## What must change in a program

- `module app.geography` becomes `module geography`, and `from app.geography import` becomes `from geography import`. `vexc --format` can do it.
- A module at the root moves into a folder. `vexc --format` does not move files, so the message says what to do: `Place.vex is at the root of the project, which only holds programs. Move it to the folder app.`.
- A type named `Output`, `Input`, `Random` or `Clock` needs another name.
- In this repository, 254 files of `tests` and `examples` have a `module` line.

## How hard it is

Tried on 2026-12-31, on a copy of the compiler that was then thrown away:

- **Renaming takes about 80 lines.** Most of them are one pass, run by `load` once it has read the files of a project: two types with the same name get two names inside the compiler, before their code is checked. So the checker, the interpreter of `--run` and what writes the C did not change, and a program is not slower.
- **Folders at the root, and `vex_packages`, take about 10 more**, in `load` too.
- **What was run**: a program with two packages that both declare a `Server` and a `State`, compiled and with `--run`. It printed the same.
- **What it changes for the others**: with renaming alone, 55 of the 56 projects of `tests` and `examples` gave the same C and the same messages. The last one, `folders_duplicate`, checks that two folders cannot have the same name, which this spec allows.

## What changed while building it

- **The messages use the names of the file.** The first idea was to always say `mcp.Server` when two folders have a `Server`. It is longer, and nobody can write it in the code.
- **Autocomplete suggests a type once for each folder that has it**, with the folder next to it. Choosing one adds its import. When its name is already taken in the file, it is not suggested: only the author can choose the other name.
- **Hover says nothing of a name that two folders have**, until the file imports one of them.
- **A program at the root is checked again when any file of its project changes**, since no `module` line says any more which programs use it.

## Tests

- A program at the root, modules that import each other, and a test in a folder.
- Two folders with the same name for a type, an enumerable, a union, a contract, an error and a generic type, imported together with `as`, compiled and with `--run`.
- What must not compile: a module in the folder of another one, a `module` line that is not the folder, a module at the root, two imports with the same name, a new name that is already taken or is the one of a built-in, a type named `Random`, a renamed import never used, `as` on the functions of a built-in, a folder named `vex`.
- `vexc --format` on renamed imports, and on projects written with `app`: one it can change, and those where a folder or a module must move first.
- A built-in that is renamed, and an import renamed when nothing has the same name.
- Hover and autocomplete on a renamed import.
