# Vex

The programming language for humans who like to sleep at night.

```typescript
platform console

from vex import Output
from vex import Result

return match await Output.log(message = "Hello world") {
  Result.Ok -> 0
  Result.Error -> 1
}
```

## Summary

- [About](#about)
- [Installation](#installation)
- [Documentation](#documentation)
- [Follow us](#follow-us)
- [Roadmap](#roadmap)

## About

Vex is a type-safe programming language. It takes the best ideas from [OOP](https://en.wikipedia.org/wiki/Object-oriented_programming), [PBP](https://en.wikipedia.org/wiki/Prototype-based_programming), and [FP](https://en.wikipedia.org/wiki/Functional_programming).

Types are at the core of Vex. Every function you call belongs to a type. Even built-in ones like `String` or `Boolean` are types.

### How "Hello world" was designed

Every Vex program starts with a `main.vex` file. Here is how printing "Hello world" evolved, one rule at a time.

A first idea is a simple function call.

<!-- skip -->
```typescript
log("Hello world")
```

In Vex, every function belongs to a type. Printing is about the program's output, so `log` belongs to `Output`.

<!-- skip -->
```typescript
Output.log("Hello world")
```

Every type a file uses must be imported, even built-in ones. This way, the top of a file tells you everything it depends on.

<!-- skip -->
```typescript
from vex import Output

Output.log("Hello world")
```

A program runs somewhere: here, in a console. The first line names that platform.

<!-- skip -->
```typescript
platform console

from vex import Output

Output.log("Hello world")
```

A console program ends with an exit code, which tells the system whether it worked: `0` means success.

<!-- skip -->
```typescript
platform console

from vex import Output

Output.log("Hello world")

return 0
```

Writing to the output takes time, so `Output.log` is asynchronous: the program must `await` it.

<!-- skip -->
```typescript
platform console

from vex import Output

await Output.log("Hello world")

return 0
```

Writing can also fail, for example when the disk is full, or when the program reading the output stopped. Vex makes you handle that, here by returning a different exit code.

<!-- skip -->
```typescript
platform console

from vex import Output
from vex import Result

return match await Output.log("Hello world") {
  Result.Ok -> 0
  Result.Error -> 1
}
```

Lastly, every argument is named, so a call reads on its own, without looking up the function.

```typescript
platform console

from vex import Output
from vex import Result

return match await Output.log(message = "Hello world") {
  Result.Ok -> 0
  Result.Error -> 1
}
```

[Back to About](#about)

### What Vex is for

Vex is well suited for programs like:

- Web (APIs, and server-side rendered web apps, ...)
- Command line tools
- Background services (queue workers, scheduled tasks, ...)

[Back to About](#about)

### Key ideas

- **Safety**: No `null`/`nil`, no unexpected thrown exceptions, no `undefined`, no `Any`, no `panic()`, no `mut`
- **Immutability**: a value never changes. To change something, build a new value from the old one.
- **Explicit errors**: a function that can fail returns a `Result`, and the compiler refuses a program that ignores it.
- **Readability**: arguments are always named, and there are no symbols for operations: you write `price.plus(value = tax)`, not `price + tax`.
- **Checked early**: values written in the code are checked while compiling. An impossible value is a compile error, not a crash in production.
- **No memory management**: you never allocate or free memory yourself, and there is no garbage collector. See [Where values live](#where-values-live).
- **Safe parallelism** (planned): since values never change, parallel code will not be able to corrupt shared memory.

Vex favors safety and clarity over raw speed. Programs compile to native code, through C.

[Back to About](#about)

[Back to summary](#summary)

## Installation

- [Playground](#playground)
- [Installation from sources](#installation-from-sources)
- [Installation using Docker Compose](#installation-using-docker-compose)
- [Running the interpreter](#running-the-interpreter)
- [Formatting your program](#formatting-your-program)
- [Compiling your program](#compiling-your-program)
- [Editor support](#editor-support)

### Playground

- [Online playground](#online-playground)
- [Local playground](#local-playground)

#### Online playground

Vex offers an online compiler so you can write Vex code and see the output directly in your browser.

Browse [https://khalyomede.github.io/vex/playground](https://khalyomede.github.io/vex/playground) to start without installing Vex.

#### Local playground

When you clone the repository, the playground is already in [docs/playground/index.html](docs/playground/index.html): open this file in your browser to get started.

After changing the compiler, rebuild the playground with this Docker Compose command:

```bash
docker compose run --rm playground
```

The examples in its menu come from the `.vex` files in the [examples](examples) folder, plus [docs/playground/examples/mistake.vex](docs/playground/examples/mistake.vex). After changing one, rewrite `docs/playground/examples.js`:

```bash
sh docs/playground/examples.sh
```

To serve the playground like GitHub Pages does, run this command:

```bash
docker compose up docs
```

Then browse [http://localhost:8417/playground/](http://localhost:8417/playground/).

[Back to Installation](#installation)

### Installation from sources

Clone the repository, then move into it:

```bash
git clone https://github.com/khalyomede/vex.git
```

```bash
cd vex
```

Building `vexc` needs OCaml 5.5 or newer: `ocamlopt -version` says which one you have. Homebrew has it. Debian 13 (5.3) and Ubuntu 26.04 (5.4) have an older one, so on them use [opam](https://ocaml.org/install), or [Docker Compose](#installation-using-docker-compose).

It also needs OpenSSL 3, for [TLS](#tls), and so does the computer where `vexc` runs.

- [Installation on macOS](#installation-on-macos)
- [Installation on Debian/Ubuntu](#installation-on-debianubuntu)
- [Installation on Windows WSL2](#installation-on-windows-wsl2)

#### Installation on macOS

Run this command to install OCaml and OpenSSL using Homebrew:

```bash
brew install ocaml openssl@3
```

Run this command to install the Xcode Command Line Tools, which bring the C compiler:

```bash
xcode-select --install
```

Then, from this folder:

```bash
ocaml src/build.ml
```

It writes `vexc` in this folder, one executable that needs no other file beside it. Move it to a folder of your `PATH`, like `/usr/local/bin`, to use it from anywhere. After pulling a newer Vex, build it again.

#### Installation on Debian/Ubuntu

The OCaml that Debian 13 and Ubuntu 26.04 install is too old, so it comes from opam, OCaml's package manager. To install neither, use [Docker Compose](#installation-using-docker-compose).

Run this command to install opam, a C compiler, OpenSSL, SQLite, and what opam builds OCaml with:

```bash
sudo apt install opam build-essential bubblewrap unzip libssl-dev libsqlite3-dev
```

Then run these commands to install OCaml 5.5, which takes a few minutes:

```bash
opam init --bare
opam switch create 5.5.2
```

Run this command for this terminal to use it:

```bash
eval $(opam env)
```

Then, from this folder:

```bash
ocaml src/build.ml
```

It writes `vexc` in this folder, one executable that needs no other file beside it. Move it to a folder of your `PATH`, like `/usr/local/bin`, to use it from anywhere. After pulling a newer Vex, build it again.

#### Installation on Windows WSL2

On Windows, Vex runs in WSL2. Install it with Ubuntu, from PowerShell:

```bash
wsl --install
```

Then, in the Ubuntu terminal, follow the [installation on Debian/Ubuntu](#installation-on-debianubuntu).

### Installation using Docker Compose

To run Vex programs without installing OCaml or a C compiler, use Docker Compose, from this folder.

Build the image:

```bash
docker compose build --no-cache ocaml
```

Build it again the same way after pulling a newer Vex: the image holds the compiler as it was when built, and `--no-cache` makes sure it is built from scratch.

Interpret your program, to check it and run it at once, before it is formatted if you like:

```bash
docker compose run --rm ocaml --run examples/main.vex
```

Compile your program:

```bash
docker compose run --rm ocaml examples/main.vex
```

Run your program:

```bash
docker compose run --rm --entrypoint ./examples/main ocaml
```

When the compiler says "This file is not formatted", rewrite the program, and the files it imports, in the one [layout](#formatting), then compile again:

```bash
docker compose run --rm ocaml --format examples/main.vex
```

### Running the interpreter

To try your program at once, interpret it: it is checked like when compiling, then run right away, without a C compiler. Only its [layout](#formatting) is not checked yet, so you can try it before formatting it. The command is the same on macOS, Linux and Windows (in WSL):

```bash
vexc --run main.vex
```

### Formatting your program

A program compiles only once it follows the one [layout](#formatting). When it does not, the compiler says so ("This file is not formatted"): rewrite the program, and the files it imports, in that layout, then compile again:

```bash
vexc --format main.vex
```

### Compiling your program

Compile your program, then run it:

```bash
vexc main.vex
```

```bash
./main
```

While you work on it, `vexc --quick main.vex` [compiles it sooner](#compile-a-program).

> [!WARNING]
> The program runs only on the kind of system it was compiled on: compiled on macOS, it runs on macOS, not on Linux or Windows.

[Back to Installation](#installation)

### Editor support

- [Visual Studio Code](#visual-studio-code)
- [Autocomplete](#autocomplete)
- [Hover](#hover)
- [Going to a declaration](#going-to-a-declaration)
- [Other editors](#other-editors)

#### Visual Studio Code

The extension in [editors/vscode](editors/vscode) brings:

- highlighting;
- every error as you type, underlined in the code and listed in the Problems panel, even before saving;
- [autocomplete](#autocomplete): what can come next, and the import it needs;
- [hover](#hover): what a name is, with its documentation, when the mouse is over it;
- [going to a declaration](#going-to-a-declaration): from a name to the line that declares it;
- the [default values](#default-values) that a call leaves out, in gray at its end, while you hold `Ctrl+Option` on macOS, or `Ctrl+Alt` elsewhere;
- formatting each file when it is saved, once it has no syntax error.

These errors, suggestions, texts, places, values and formatting come from the compiler: [install `vexc`](#installation-from-sources) first, or [build the Docker image](#installation-using-docker-compose).

Then, in VS Code:

1. open the Command Palette (`Cmd+Shift+P` on macOS, `Ctrl+Shift+P` elsewhere);
2. run "Developer: Install Extension from Location...";
3. choose the `editors/vscode` folder of your copy of the repository.

Open a `.vex` file: it is highlighted, and checked as you type.

VS Code runs the extension from that folder, so keep it there. To update it, pull the newer Vex, run "Developer: Install Extension from Location..." again with the same folder, then "Developer: Reload Window". Reloading alone runs the new code, but keeps the old settings of the extension: VS Code has a copy of them. If you had copied the extension into `~/.vscode/extensions` before, these steps replace that copy.

The extension starts the compiler with the command in the `vex.command` setting, followed by `--lsp`. It is `vexc` by default, so it finds `vexc` on your `PATH`. Otherwise, open the settings (`Cmd+,` on macOS, `Ctrl+,` elsewhere), search for "vex command", and set it to:

- where `vexc` is, like `/usr/local/bin/vexc`;
- or, with Docker Compose, this command, with the path of your copy of the repository:

```text
docker compose -f /path/to/vex/docker-compose.yml run --rm -T -v "${workspaceFolder}:${workspaceFolder}" ocaml
```

`${workspaceFolder}` stands for the folder open in VS Code: the `-v` part shares it with the container at the same path, so the compiler finds the files your program imports. With Docker, the first check takes a few seconds, while the container starts. After pulling a newer Vex, build the image again, then run "Vex: Restart Language Server" from the Command Palette.

> [!TIP]
> In `settings.json`, the quotes in this command are written `\"`, since the setting is a JSON text.

For a `.vex` file, the status bar shows whether the compiler runs: "Vex: not running", in red, means that errors are not checked, not that there are none. VS Code also says it once, with the reason. The extension then tries again by itself, after 2 seconds, then less and less often, up to every 30 seconds, so the errors come back without reloading the window, like when Docker starts after VS Code. To try right away, click "Vex: not running", or run "Vex: Restart Language Server" from the Command Palette.

#### Autocomplete

Suggestions come as you type, and after `.`, `(`, `,` and `{`. `Ctrl+Space` asks for them anywhere. The compiler knows the type of each value, so it only suggests what can be written there:

- **After a dot**: the fields and the functions of the value, with their arguments and what they give.
- **Inside a call**: the arguments left. One with a default value is written with it, like `size = 20`, ready to be changed. Leave it out to keep the default.
- **Where a function is wanted**, like the `handler` of a server: the whole function, with its parameters and what it gives. It is also suggested once `function ()` is written, and keeps the parameters you named.
- **In a `match`**: "all arms" writes every arm that is missing. Each arm is also suggested alone.
- **For a type or a value that is not imported**: choosing it adds its import, at its place at the top of the file.

Choosing a function writes its call with the arguments it needs, and the cursor goes to the first one. The Tab key goes to the next.

A file does not have to be finished: a line that stops in the middle, or an error in another function, hides nothing.

#### Hover

With the mouse over a name, the editor shows how it is declared, then what it is for:

- **For your own code**: its [`doc`](#documenting-your-code), then the one of each parameter or field that has one.
- **For a field**: its annotations too, like `json "firstName"`. You see them where it is declared, where it is read, and on the argument that fills it, as in `User(first_name = "Ada")`.
- **For what is built in**: the start of its section in this documentation, and a link to the rest.
- **For a function that is called**: the types of this call. On `numbers.map(...)`, `map` gives a `List<String>` when the function given makes texts.
- **For a function that a [contract](#contracts) asks for**, and that has no `doc`: the one of the contract, which is named.
- **For a variable**: its type. In an arm of a `match`, it is the type of this arm.

Words like `match` and `try`, and type parameters like `T`, show nothing. As for suggestions, a file does not have to be finished.

#### Going to a declaration

`Cmd+click` on a name, or `Ctrl+click` outside of macOS, opens the line that declares it, in any file of the project. So does `F12`, for the name at the cursor. In VS Code, this is called "Go to Definition". It works on types, functions, fields, variants, arguments and variables:

- **For a type that is made**, like `Longitude(degrees = 2.35)`: its `new`, when it has one. Anywhere else, the name of a type goes to the type.
- **For an argument**: the parameter of the function, or the field that it fills.
- **For a function called through a [contract](#contracts)**: the line of the contract, since the type is only known when the program runs.
- **For an import that has another name**, like `Server as McpServer`: the type itself.
- **For what is built in**: nowhere, since it has no file in your project. Its [hover](#hover) has a link to this documentation.

#### Other editors

`vexc --lsp` is a language server: it speaks the Language Server Protocol over its input and output, so any editor that speaks it gets the same errors, autocomplete, hover, declarations, default values and formatting. Setups for Neovim, Zed and Helix are planned.

[Back to Installation](#installation)

[Back to summary](#summary)

## Documentation

- [Hello world](#hello-world)
- [Commands](#commands)
- [Formatting](#formatting)
- [Platforms](#platforms)
- [Comments](#comments)
- [Variables](#variables)
- [Types](#types)
- [Functions](#functions)
- [Conditions](#conditions)
- [Yield and return](#yield-and-return)
- [Repeating](#repeating)
- [Enumerables](#enumerables)
- [Unions](#unions)
- [Contracts](#contracts)
- [Generics](#generics)
- [Error handling](#error-handling)
- [Modules and imports](#modules-and-imports)
  - [Two types with the same name](#two-types-with-the-same-name)
- [Documenting your code](#documenting-your-code)
- [Testing](#testing)
- [Where values live](#where-values-live)
- [Examples](#examples)
- [API](#api)

> [!NOTE]
> A sample without `platform console` is a piece of a program: the last variables it declares show what a call gives, and the code after them would read it. In a whole program, a Result or a Maybe that nothing reads [does not compile](#errors-result).

### Hello world

Here is how to print "Hello world" in the console.

```typescript
// main.vex
platform console

from vex import Output
from vex import Result

return match await Output.log(message = "Hello world") {
  Result.Ok -> 0
  Result.Error -> 1
}
```

[Back to Documentation](#documentation)

### Commands

- [Compile a program](#compile-a-program)
- [Run a program](#run-a-program)
- [Format a program](#format-a-program)
- [List todos](#list-todos)
- [Language server](#language-server)

#### Compile a program

`vexc` turns a `.vex` file into a program you can run:

```bash
vexc main.vex
```

```bash
./main
```

It also leaves the generated C code next to it, in `main.c`.

While you work on a program, `--quick` compiles it sooner:

```bash
vexc --quick main.vex
```

The program does the same, with the same messages, the same memory freed at the same time, and calls that go as deep. The C compiler only spends less time making it fast:

| | `vexc` | `vexc --quick` |
| --- | --- | --- |
| Compiling a small program | 0.07 s | 0.05 s |
| Compiling a chat server | 0.8 s | 0.3 s |
| Running a server | | about as fast |
| Running a program that computes, or makes many texts | | up to 1.7 times slower |

Leave `--quick` out for the program you give to others, or keep running.

> [!NOTE]
> These times were measured with GCC, the C compiler of most Linux systems and of the Docker image. With Clang, the one of macOS, `--quick` saves less: about a fifth of the time.

`vexc` calls the C compiler named `cc`. The variable `CC` names another one, with its options if it needs some, like `CC="ccache gcc"`:

```bash
CC=clang vexc main.vex
```

A program does the same whichever compiles it: every test of Vex passes with GCC and with Clang. Measured on Linux, on an ARM processor, Clang compiles the larger programs in about two thirds of the time GCC takes, and they run a little faster. With `--quick`, GCC is the faster one.

A program needs OpenSSL 3 too when it sends an [HttpRequest](#send-httprequest), opens a [WebSocketRequest](#open-websocketrequest), connects a [Tcp](#connect-tcp), has a [PostgreSqlConnection](#postgresqlconnection) or reads certificates with [Tls.trusting](#trusting-tls). This is also true for `http://` and `ws://`, since a URL is only known when the program runs, and for a `Tcp` that stays in plain text. A program that is only a [server](#http-server) does not need it. `vexc` says so when the C compiler does not find it:

| | To compile | Where it runs |
| --- | --- | --- |
| Debian and Ubuntu | `libssl-dev` | `libssl3t64`, or `libssl3` before Debian 13 and Ubuntu 24.04 |
| Mac, with Homebrew | `openssl@3` | `openssl@3` |

On Linux, `ca-certificates` holds the certificates that `Tls.system()` trusts.

A program that opens a [Sqlite](#sqlite-1) needs SQLite 3.39 or newer, from 2022, in the same way. It does not need OpenSSL:

| | To compile | Where it runs |
| --- | --- | --- |
| Debian and Ubuntu | `libsqlite3-dev` | `libsqlite3-0` |
| Mac | Nothing: it comes with the C compiler. | Nothing: it comes with macOS. |

The SQLite of Ubuntu 22.04 is too old.

> [!NOTE]
> When a program does not compile, `vexc` lists every error it finds, each with its file, line and column, then how many there are. A mistyped name comes with the closest one that exists, like `Output has no function "lgo". Did you mean 'log'?`
>
> When some code cannot be read as Vex, like a call without its `)`, `vexc` lists every syntax error of the program and of the files it imports, 20 for each file at most. Types are checked once there are none left: a function that cannot be read would give wrong errors everywhere it is called.
>
> When an import is missing, `vexc` lists it with the types that exist nowhere, in every file of the program. The other errors about types come once every import is there.

> [!NOTE]
> An `--os` option is planned, to compile a program for a given system, such as `--os linux`.

#### Run a program

`vexc --run main.vex` compiles and run your program at once. This is useful for quick iteration on your program. Every time you edit your program, you need to re-run this command.

> [!NOTE]
> A "watch" mode is planned, `vex watch`, to run your program again each time you edit one of its files. See the [roadmap](#roadmap).

#### Format a program

`vexc --format main.vex` rewrites a program, and the files it imports, in their one [layout](#formatting).

#### List todos

`vexc --todos main.vex` lists the [todos](#todos) left in a program, and `vexc --todos --fail main.vex` fails while any is left.

#### Language server

`vexc --lsp` is the language server that [editors](#editor-support) start: it checks each file as it is typed, saved or not, suggests what can come next, and formats it.

[Back to Documentation](#documentation)

### Formatting

Vex programs won't compile unless they are formatted. Formatting ensures all Vex programs are written in the same fashion to unify the coding style.

You do not need to learn the layout: `vexc --format main.vex` rewrites the program and the files it imports.

While you try a program, the layout can wait: `vexc --run` and the playground's Run button run a program that is not formatted yet. Only compiling requires the layout.

<!-- skip -->
```bash
vexc --format main.vex
```

A file is replaced only once its new text is whole on the disk, so a full disk does not lose it. It keeps its owner and permissions, and through a link, the file it leads to is rewritten. When that cannot be done, like in a folder where you cannot make files, or for a file with several names (hard links), the new text is written over the old one instead.

<!-- skip -->
```
main.vex:4:1
This file is not formatted: vexc --format main.vex rewrites it.
This line would read:
variable count: Integer = 3
```

The layout, in short:

- Encoding: UTF-8 (without a byte order mark)
- Line break: `\n`
- Four spaces per level, never tabs, and at most one blank line in a row. The examples of this documentation use two spaces, to stay compact.
- The imports come right after the `platform` or `module` line and a blank line: those from `vex`, sorted, then those from your project, sorted, each group followed by a blank line.
- Arguments and list items are all on one line, or one per line, when the line breaks right after `(` or `[`. The closing bracket then takes its own line, and the last item has no comma after it.
- The types between `<` and `>` are all on one line, like `Map<String, Integer>`, even when the arguments or items around them are one per line. Only a comment between them puts them one per line.
- A chain of calls can put each `.call(...)` on its own line, one level further. In the arguments of a call, this needs one argument per line.
- Statements of one kind, each on one line, stay together, without blank lines: `variable` lines, `try` lines, or other calls. A blank line separates two kinds, and surrounds a statement written over several lines, like a `match`.
- `return` and `yield` have a blank line before them, unless they are the first line of their block.
- Declarations, like types and functions, are separated by a blank line.
- A comment belongs to the line below it: a blank line goes above the comment, never below, even inside a group.

The [playground](https://khalyomede.github.io/vex/playground/) has a Format button that does the same.

> [!NOTE]
> An [EditorConfig](https://editorconfig.org) file gives your editor the basics of the layout as you type: the indentation, the line breaks and the encoding. `vexc --format` still does the rest.

Save it as `.editorconfig`, at the root of your project:

<!-- skip -->
```ini
root = true

[*.vex]
charset = utf-8
end_of_line = lf
indent_size = 4
indent_style = space
insert_final_newline = true
trim_trailing_whitespace = true
```

[Back to Documentation](#documentation)

### Platforms

Every program starts by saying where it runs, with its platform. The platform decides what the program can use: a console program can print to the output with `Output`, and gives an exit code when it ends.

- `platform console` starts a **program**: a file you compile and run. It ends with `return` and an exit code between `0` and `255`, where `0` means success.
- `module` starts a file that a program imports instead, like `module geography` for a file of the folder `geography`. See [Modules and imports](#modules-and-imports).

The smallest program does nothing, and succeeds.

```typescript
platform console

return 0
```

> [!NOTE]
> Other platforms are planned, like a `javascript` platform to run in browsers. See the [Roadmap](#roadmap).

[Back to Documentation](#documentation)

### Comments

Comments explain your code to other humans. A comment starts with `//` and takes its own line.

```typescript
from vex import String

// The name printed on the invoice.
variable customer: String = "Ada"
```

A comment is a note for whoever changes the code. To say what a type or a function is to whoever uses it, write a [`doc`](#documenting-your-code).

#### Todos

A comment starting with `@todo` notes something left to do. The program still compiles, and `vexc --todos` lists every todo of the program and of the files it imports:

```typescript
from vex import Decimal

// @todo Read the rate from the configuration.
variable rate: Decimal = Decimal(value = 0.20)
```

<!-- skip -->
```
$ vexc --todos main.vex
main.vex:3        Read the rate from the configuration.
src/Order.vex:12  Handle refunds once the payment provider supports them.
2 todos left.
```

With `--fail`, it exits with 1 while any todo is left, to stop a release or a CI pipeline: `vexc --todos --fail main.vex`.

A todo is always written `// @todo` followed by what is left to do. A comment that looks like one, such as `// TODO handle refunds`, `// @todo: handle refunds` or `// FIXME`, does not compile, so that no todo is ever missed.

[Back to Documentation](#documentation)

### Variables

A variable gives a name to a value, so you can reuse it. You write its name, its type and its value.

Names are written in `snake_case`: lowercase words joined by `_`.

```typescript
from vex import String

variable first_name: String = "Ada"
```

A value never changes, and a name cannot be reused. To get a different value, give it a new name.

<!-- error -->
```typescript
// Does not compile: "retries" already exists.
from vex import Integer

variable retries: Integer = 3
variable retries: Integer = 4
```

[Back to Documentation](#documentation)

### Types

Every value has a type, and the compiler checks that each value is used as its type allows.

- [Built-in types](#built-in-types)
  - [Booleans](#booleans)
  - [Integers](#integers)
  - [Floats](#floats)
  - [Decimals](#decimals)
  - [Strings](#strings)
  - [Symbols](#symbols)
  - [Raw bytes](#raw-bytes)
  - [Lists](#lists)
  - [Sets](#sets)
  - [Maps](#maps)
  - [Maybe values](#maybe-values)
  - [Results](#results)
  - [Nothing](#nothing)
  - [Secrets](#secrets)
  - [Random values](#random-values)
  - [Durations](#durations)
  - [Pauses](#pauses)
  - [Dates and times](#dates-and-times)
    - [Days, months and years](#days-months-and-years)
    - [When the clocks change](#when-the-clocks-change)
  - [Paths](#paths)
  - [Files](#files)
  - [Lines of a file](#lines-of-a-file)
  - [Directories](#directories)
  - [Console output](#console-output)
  - [Console input](#console-input)
  - [JSON texts](#json-texts)
  - [SQL queries](#sql-queries)
    - [Conditions of a query](#conditions-of-a-query)
    - [Changing rows](#changing-rows)
    - [Queries written as a text](#queries-written-as-a-text)
  - [PostgreSQL](#postgresql)
  - [SQLite](#sqlite)
    - [Types of the columns](#types-of-the-columns)
    - [Logging in](#logging-in)
    - [Shared connections](#shared-connections)
    - [Transactions](#transactions)
  - [Tasks](#tasks)
  - [Channels](#channels)
    - [Timeouts](#timeouts)
  - [HTTP server](#http-server)
    - [Requests from other sites](#requests-from-other-sites)
  - [URLs](#urls)
  - [HTTP requests and responses](#http-requests-and-responses)
  - [Forms](#forms)
  - [WebSockets](#websockets)
    - [Rooms](#rooms)
  - [TLS](#tls)
  - [Tcp](#tcp)
- [Custom types](#custom-types)
- [Functions in fields](#functions-in-fields)
- [Check at instantiation (new)](#check-at-instantiation-new)
- [Texts read while compiling](#texts-read-while-compiling)
- [Equality](#equality)

#### Built-in types

Vex comes with these types. Like every type, they must be imported before you use them, with `from vex import ...`. The [API](#api) lists all their functions.

##### Booleans

A `Boolean` is either `Boolean.True` or `Boolean.False`. It is what a comparison gives, and what a [condition](#conditions) often reads. See its functions in [Boolean](#boolean).

```typescript
from vex import Boolean

variable conditions_accepted: Boolean = Boolean.True
variable is_refused: Boolean = conditions_accepted.not()
```

[Back to Types](#types)

##### Integers

An `Integer` is a whole number, from -2⁶³ to 2⁶³ - 1 (about 9 billion billion). A calculation whose result does not fit is an error, so arithmetic gives a [Result](#results). See its functions in [Integer](#integer).

```typescript
from vex import Boolean
from vex import Integer
from vex import OverflowError
from vex import Result

variable max_retries: Integer = 5
variable is_high: Boolean = max_retries.is_greater_than(value = 3)

// Result.Ok(value = 6)
variable next: Result<Integer, OverflowError> = max_retries.plus(value = 1)
```

Underscores make a big number easier to read, and change nothing to its value. Each one goes between two digits, in an `Integer`, a `Float` or a `Decimal`.

```typescript
from vex import Integer

variable population: Integer = 1_000_000
```

[Back to Types](#types)

##### Floats

A `Float` is a number with decimals, precise to about 15 digits. It is always written with a dot: `2.0`, not `2`. For money, use a [Decimal](#decimals), which is exact. See its functions in [Float](#float).

```typescript
from vex import Boolean
from vex import Float

variable grade: Float = 17.79
variable is_valid: Boolean = grade.is_between(minimum = 0.0, maximum = 20.0)
```

[Back to Types](#types)

##### Decimals

A `Decimal` is an exact number with decimals, for money: `0.1` plus `0.2` is exactly `0.3`. It keeps its digits as you write them, so `19.90` reads `19.90`. See its functions, and how to round, in [Decimal](#decimal).

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result

variable price: Decimal = Decimal(value = 19.90)
variable shipping: Decimal = Decimal(value = 4.50)

// Result.Ok(value = 24.40)
variable total: Result<Decimal, OverflowError> = price.plus(value = shipping)
```

[Back to Types](#types)

##### Strings

A `String` is a piece of text, between double quotes. See its functions in [String](#string).

Inside a String, `${...}` inserts a variable, or one of its fields.

```typescript
from vex import String

variable first_name: String = "Ada"
variable greeting: String = "Hello ${first_name}"
```

Any value that has a `to_string()` function can go inside `${...}`. Every built-in has one: a Boolean reads `true` or `false`. Your own types, enumerables and contracts choose how they read by declaring theirs:

```typescript
from vex import Integer
from vex import String

type Money {
  cents: Integer
}

function (money: Money) to_string(): String {
  variable cents: Integer = money.cents

  return "${cents} cents"
}

variable price: Money = Money(cents = 250)

// "Price: 250 cents"
variable label: String = "Price: ${price}"
```

A type without `to_string()` cannot go inside `${...}`: the compiler shows the function to write.

A text over several lines starts with `"""` at the end of a line, and ends with `"""` alone on its line. The closing `"""` sets the margin: the formatter puts it one level further than the line that opens the text, and every line starts with it. The margin is not part of the text, but any indentation beyond it is.

```typescript
from vex import String

variable first_name: String = "Ada"

// <p>
//   Hello Ada
// </p>
variable html: String = """
  <p>
    Hello ${first_name}
  </p>
  """
```

The text ends with its last line, without a line break: to end with one, leave a blank line before the closing `"""`. Quotes need nothing special inside, `${...}` works as in any text, and a line ending with spaces does not compile, since nobody would see them.

A backslash is a plain character: `"C:\notes"` is a path, and `"\n"` is a backslash and an `n`. For a single line break, use [String.line_break()](#line_break-string). [String.tab()](#tab-string) and [String.carriage_return()](#carriage_return-string) work the same way:

```typescript
from vex import String

variable line_break: String = String.line_break()

// 10 Downing Street
// London
variable address: String = "10 Downing Street${line_break}London"
```

[Back to Types](#types)

##### Symbols

A `Symbol` is one character as people see it, like `é`, `😇` or `🇫🇷`. The compiler checks that the text written holds exactly one. See its functions in [Symbol](#symbol).

```typescript
from vex import List
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// "h", "é" and "😇"
variable symbols: List<Symbol> = "hé😇".to_symbols()
```

[Back to Types](#types)

##### Raw bytes

`Bytes` hold raw data, like the content of a file or an image: numbers from 0 to 255. See their functions in [Bytes](#bytes).

```typescript
from vex import Bytes
from vex import String

variable greeting: Bytes = Bytes(value = [104, 105])

// "6869"
variable hex: String = greeting.to_hex()
```

[Back to Types](#types)

##### Lists

A `List` holds several values of the same type, in order: `List<String>` holds texts. It never changes: `append` gives a new list. An empty one is written with what it will hold, `List<String>()`. See its functions in [List](#list).

```typescript
from vex import List
from vex import String

variable languages: List<String> = ["rust", "go"]

// "rust", "go" and "javascript"
variable more: List<String> = languages.append(value = "javascript")
```

[Back to Types](#types)

##### Sets

A `Set` holds values without duplicates, like the tags of a product. It never changes: `with` gives a new set, the same when the value is already there. See its functions in [Set](#set).

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// Boolean.True
variable is_new: Boolean = tags.has(value = "new")
```

[Back to Types](#types)

##### Maps

A `Map` gives a value for each key: `Map<String, Decimal>` gives a price for each name. The key may not be there, so `get` gives a [Maybe](#maybe-values). See its functions in [Map](#map).

```typescript
from vex import Decimal
from vex import Map
from vex import Maybe
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// Maybe.Some(value = 1.20)
variable price: Maybe<Decimal> = prices.get(key = "apple")
```

[Back to Types](#types)

##### Maybe values

A `Maybe` is a value that may be missing: `Maybe.Some(value = ...)` or `Maybe.None`. It replaces the `null` of other languages. You read it with [match](#conditions). See [Absent values](#absent-values-maybe).

```typescript
from vex import List
from vex import Maybe
from vex import String

variable names: List<String> = ["Ada", "Grace"]

// Maybe.Some(value = "Ada")
variable first: Maybe<String> = names.first()

variable shown: String = match first {
  Maybe.Some(value: String) -> value
  Maybe.None -> "nobody"
}
```

[Back to Types](#types)

##### Results

A `Result` is the outcome of something that can fail: `Result.Ok(value = ...)`, or `Result.Error(value = ...)` with an error. The compiler refuses a program that ignores one. See [Errors](#errors-result).

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

variable text: String = "12"
variable typed: Result<Integer, ConversionError> = text.to_integer()

variable quantity: Integer = match typed {
  Result.Ok(number: Integer) -> number
  Result.Error -> 1
}
```

[Back to Types](#types)

##### Nothing

`Nothing` is no value. A function that can fail, but has nothing to give back, returns `Result<Nothing, ...>`, and succeeds with a plain `Result.Ok`.

```typescript
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

type Guest {
  name: String
}

async function (guest: Guest) greet(): Result<Nothing, OutputError> {
  try await Output.log(message = "Hello ${guest.name}")

  return Result.Ok
}
```

It is also what an arm with nothing to do gives, in a [match that stands alone](#match-that-stands-alone). As a value, it is written nowhere else.

[Back to Types](#types)

##### Secrets

A `Secret` holds a value that must not leak, like a password or the key of a service: `Secret<String>` holds a text. It cannot end in a log by accident, since it does not go inside `"${...}"` or in JSON. The code asks for the value with `reveal()`, which is easy to find in a review. See its functions in [Secret](#secret).

```typescript
from vex import Secret
from vex import String

type Account {
  name: String
  password: Secret<String>
}

function (account: Account) credentials(): String {
  variable password: String = account.password.reveal()

  return "${account.name}:${password}"
}

variable ada: Account = Account(name = "ada", password = Secret(value = "correct horse"))

// "ada:correct horse"
variable credentials: String = ada.credentials()
```

Without `reveal()`, the program does not compile:

<!-- error -->
```typescript
from vex import Secret
from vex import String

variable password: Secret<String> = Secret(value = "correct horse")
variable line: String = "The password is ${password}"
```

[Back to Types](#types)

##### Random values

`Random` draws values from the system's secure source, the one used for passwords and keys. A range holds both its ends, and one with no value, like from 6 to 1, is an error. See its functions in [Random](#random).

```typescript
from vex import EmptyRangeError
from vex import Integer
from vex import Maybe
from vex import Random
from vex import Result
from vex import String

// 1, 2, 3, 4, 5 or 6
variable dice: Result<Integer, EmptyRangeError> = Random.integer(minimum = 1, maximum = 6)

// One of the three names
variable winner: Maybe<String> = Random.pick(list = ["Ada", "Grace", "Linus"])
```

[Back to Types](#types)

##### Durations

A `Duration` is a length of time: a number, and its unit, microseconds, milliseconds, seconds, minutes or hours. It is never negative: `Duration(value = -5, unit = DurationUnit.Seconds)` does not compile. See its functions in [Duration](#duration).

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit
from vex import OverflowError
from vex import Result
from vex import String

variable pause: Duration = Duration(value = 90, unit = DurationUnit.Seconds)

// Boolean.True
variable is_long: Boolean = pause.is_greater_than(value = Duration(value = 1, unit = DurationUnit.Minutes))

// 120 seconds
variable longer: Result<Duration, OverflowError> = pause.plus(value = Duration(value = 30, unit = DurationUnit.Seconds))

// "Next try in 1 min 30 s"
variable text: String = "Next try in ${pause}"
```

To measure how long something takes, start a [Stopwatch](#stopwatch):

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Stopwatch
from vex import String

variable stopwatch: Stopwatch = Clock.stopwatch()

await Clock.sleep(duration = Duration(value = 20, unit = DurationUnit.Milliseconds))

variable took: Duration = stopwatch.elapsed()

// Like "Done in 20 ms 153 µs"
variable done: String = "Done in ${took}"
```

[Back to Types](#types)

##### Pauses

`Clock.sleep` pauses for a [Duration](#durations), while the other [tasks](#tasks) go on. It cannot fail, so there is no Result to handle. See [Clock](#clock).

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit

await Clock.sleep(duration = Duration(value = 250, unit = DurationUnit.Milliseconds))
```

[Back to Types](#types)

##### Dates and times

An `Instant` is a point in time, the same everywhere. A `Date`, a `Time` and a `DateTime` are what a calendar and a clock show in one place. A `Timezone` goes from one to the other, and it is always written: no function uses the one of the computer without saying so.

```typescript
from vex import Clock
from vex import ConversionError
from vex import Date
from vex import DateTime
from vex import Instant
from vex import Month
from vex import Result
from vex import String
from vex import Timezone
from vex import Weekday

variable now: Instant = Clock.now()

// What a calendar and a clock show in Paris, at this instant
variable in_paris: DateTime = now.to_date_time(timezone = Timezone.EuropeParis)
variable today: Date = in_paris.date

// 2026-12-28 is a Monday
variable release: Date = Date(year = 2026, month = Month.December, day = 28)
variable weekday: Weekday = release.weekday()

// A date typed by someone can be wrong.
variable typed: String = "1990-02-30"
variable birthday: Result<Date, ConversionError> = typed.to_date()
```

Which one to use:

| Type | For | Its text |
|---|---|---|
| [Instant](#instant) | When something happened or will happen: a log, a payment, the end of a session. | `2026-12-28T09:30:00Z` |
| [Date](#date) | A day with no hour: a birthday, the date of an invoice. | `2026-12-28` |
| [Time](#time) | An hour of any day: when a shop opens. | `09:30:00` |
| [DateTime](#datetime) | A date and a time on the clocks of one place: an appointment. | `2026-12-28T09:30:00` |

- **Checked**: a Date, a Time or a [Period](#period) written in the code is checked while compiling, so 30 February does not compile, also in `"2026-02-30".to_date()`. One made from numbers or a text known only while the program runs gives a [Result](#results).
- **Their texts are ISO 8601**, both ways. They go inside `"${...}"`, and they are what [JSON](#json) holds.
- **The smallest step is the microsecond.** Microseconds are in the text only when there are some, always with six digits: `09:30:00.250000`. Reading takes one to six digits. More is an error, since they would be dropped.
- **Years go from 1 to 9999.**

[Back to Types](#types)

###### Days, months and years

A `Period` is a number of days, weeks, months or years, to add to a [Date](#date) or to take away. A month has no fixed length, so a Period is not a [Duration](#durations).

One month after 31 December is 31 January. But one month after 31 January is not a date. Vex does not choose between the end of February and 1 March: the error, a `MissingDayError`, holds both, and the program takes one.

```typescript
from vex import Date
from vex import MissingDayError
from vex import Month
from vex import OverflowError
from vex import Period
from vex import PeriodError
from vex import PeriodUnit
from vex import Result

variable signed: Date = Date(year = 2026, month = Month.January, day = 31)

// 2026-02-28
variable due: Date = match signed.plus(value = Period(value = 1, unit = PeriodUnit.Months)) {
  Result.Ok(date: Date) -> date
  Result.Error(error: PeriodError) -> match error {
    // Or error.first_of_next_month, 2026-03-01
    MissingDayError -> error.last_of_month
    OverflowError -> signed
  }
}
```

It is the same one year after 29 February. Days and weeks always give a date that exists.

> [!TIP]
> For something that comes back every month, count from the first date: 31 January plus 1 month, then 31 January plus 2 months. Counting from the last result loses the 31: one month after 28 February is 28 March.

[Back to Types](#types)

###### When the clocks change

In Paris, on 29 March 2026, the clocks go from 2:00 to 3:00, so 2:30 does not exist that night. On 25 October, they go back, and 2:30 comes twice. Vex says so instead of choosing: [to_instant](#to_instant-datetime) gives a `LocalTimeError`.

```typescript
from vex import Date
from vex import DateTime
from vex import Instant
from vex import LocalTimeError
from vex import Month
from vex import OverflowError
from vex import RepeatedTimeError
from vex import Result
from vex import SkippedTimeError
from vex import String
from vex import Time
from vex import Timezone

variable opening: DateTime = DateTime(
  date = Date(year = 2026, month = Month.October, day = 25),
  time = Time(hour = 2, minute = 30, second = 0)
)

// It is 2026-10-25T00:30:00Z, the first of the two.
variable shown: String = match opening.to_instant(timezone = Timezone.EuropeParis) {
  Result.Ok(instant: Instant) -> "It is ${instant}."
  Result.Error(error: LocalTimeError) -> match error {
    SkippedTimeError -> "It does not exist: the clocks change at ${error.clock_change}."
    RepeatedTimeError -> "It is ${error.first}, the first of the two."
    OverflowError -> "It is too far."
  }
}
```

The rules of each timezone, past and future, come with `vexc`. So a program gives the same answer on every computer, in a container with no timezones, and in the playground. A program only holds those of the timezones it names, 2 KB each at most. One that reads a timezone from a text, with [to_timezone](#to_timezone-string) or from JSON, holds all of them, about 140 KB.

[Back to Types](#types)

##### Paths

A `Path` says where a file or a folder is. One written in the code is checked while compiling; one known only when the program runs gives a [Result](#results). It does not say whether something is there. See its functions in [Path](#path).

```typescript
from vex import InvalidPathError
from vex import Path
from vex import Result

variable folder: Path = Path(value = "invoices")

// Result.Ok(value = Path(value = "invoices/2026.csv"))
variable invoice: Result<Path, InvalidPathError> = folder.join(part = "2026.csv")
```

[Back to Types](#types)

##### Files

A `File` names a file by its [Path](#paths). Making one reads nothing: its functions do, and those reading or changing the disk are called with `await`. `create` makes a new file, `overwrite` replaces the text of one that exists, and `append` adds to its end. Its size is a [FileSize](#filesize). See its functions in [File](#file), and what can fail in [File and folder errors](#file-and-folder-errors).

```typescript
from vex import File
from vex import FileContentError
from vex import Path
from vex import Result
from vex import String

variable notes: File = File(path = Path(value = "notes.txt"))

variable text: String = match await notes.content() {
  Result.Ok(content: String) -> content
  Result.Error(error: FileContentError) -> error.message()
}
```

[Back to Types](#types)

##### Lines of a file

A large file is read a line at a time, without holding it whole in memory. `lines()` gives a `LineReader`, and each `next()` gives a `Line`, or `Maybe.None` at the end. To write line by line, `writer()` gives a [FileWriter](#filewriter). See [LineReader](#linereader) for a loop over every line, and [Line](#line).

```typescript
from vex import File
from vex import Line
from vex import LineReader
from vex import Maybe
from vex import Path
from vex import Result
from vex import String

variable reader: LineReader = File(path = Path(value = "access.log")).lines()

variable first_line: String = match await reader.next() {
  Result.Ok(line: Maybe<Line>) -> match line {
    Maybe.Some(value: Line) -> value.text()
    Maybe.None -> "The file is empty."
  }
  Result.Error -> "The file cannot be read."
}
```

[Back to Types](#types)

##### Directories

A `Directory` names a folder by its [Path](#paths). Like a [File](#files), making one reads nothing, and its functions reading or changing the disk are called with `await`. See its functions in [Directory](#directory).

```typescript
from vex import Boolean
from vex import Directory
from vex import DirectoryReadError
from vex import File
from vex import List
from vex import Path
from vex import Result

variable invoices: Directory = Directory(path = Path(value = "invoices"))

// The files of the folder, without those of the folders inside it
variable files: Result<List<File>, DirectoryReadError> = await invoices.files(recursive = Boolean.False)
```

Links to other folders are not followed: see [files](#files-directory).

[Back to Types](#types)

##### Console output

`Output` prints to the console: `Output.log` writes a text, then a line break. Writing can fail, so it gives a [Result](#results). See its functions in [Output](#output), and what can fail in [OutputError](#outputerror).

```typescript
from vex import Nothing
from vex import Output
from vex import Result

// Goes on, whether the line was written or not.
match await Output.log(message = "Hello world") {
  Result.Ok -> Nothing
  Result.Error -> Nothing
}
```

[Back to Types](#types)

##### Console input

`Input` reads the console a line at a time: what the user types, or what is piped into the program. `Input.line()` gives `Maybe.None` once the input ended. To go through every line, `Input.lines()` gives an [InputReader](#inputreader), whose lines are each an [InputLine](#inputline). See its functions in [Input](#input).

```typescript
from vex import Input
from vex import Maybe
from vex import Result
from vex import String

variable name: String = match await Input.line() {
  Result.Ok(line: Maybe<String>) -> match line {
    Maybe.Some(value: String) -> value
    Maybe.None -> "stranger"
  }
  Result.Error -> "stranger"
}
```

[Back to Types](#types)

##### JSON texts

JSON has no type of its own: a text is read into your own types with `parse_json`, and a value is written with `to_json`. The compiler writes both from the fields of the type. See [JSON](#json) for the form of each type.

```typescript
from vex import Integer
from vex import JsonError
from vex import Result
from vex import String

type Book {
  title: String
  year: Integer
}

variable dune: Book = Book(title = "Dune", year = 1965)

// {"title":"Dune","year":1965}
variable text: String = dune.to_json()

variable read: Result<Book, JsonError> = text.parse_json<Book>()
```

[Back to Types](#types)

##### SQL queries

A query for a database is built with functions, and the compiler checks it: a column that does not exist, or a number compared with a text, does not compile.

A [PostgreSqlConnection](#postgresql) or a [Sqlite](#sqlite) then runs it.

A table is a type, and its fields are the columns. `books.pages` is then the column `pages` of the table:

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlDirection
from vex import SqlQuery
from vex import SqlTable
from vex import String

type Book {
  id: Integer
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

type BookTitle {
  id: Integer
  title: String
}

variable books: SqlTable<Book> = SqlTable(name = "books")

variable largest: SqlQuery<BookTitle> = books
  .where(condition = books.pages.is_greater_than(value = 150))
  .order_by(column = books.pages, direction = SqlDirection.Descending)
  .limit(value = 1)
  .select()

// select "id", "title" from "books" where "pages" > $1 order by "pages" desc limit $2
variable sql: String = largest.sql()
```

- **The fields of the row are the columns read.** `select()` finds them from the type of the variable, here `BookTitle`, so they are not written a second time. `SqlQuery<Book>` reads the whole table.
- **`select()` comes last**, unlike in SQL: the same start can also end as a [change](#changing-rows).
- **The values travel apart from the query**, as `$1` and `$2`. A value can never become a part of the query, whatever it holds: this is what prevents SQL injection.
- **`limit` only comes after `order_by`.** Without an order, nobody knows which rows come first.
- **Every name is written between quotes**, so a table can be named `order`.

When a column has another name than its field, write it after the type of the field, with `sql`:

```typescript
from vex import Integer
from vex import SqlQuery
from vex import SqlTable
from vex import String

type Book {
  title: String
  pages: Integer sql "page_count"
}

variable books: SqlTable<Book> = SqlTable(name = "books")

// select "title", "page_count" from "books"
variable every: SqlQuery<Book> = books.select()
```

A misspelled column does not compile:

<!-- error -->
```typescript
from vex import Integer
from vex import SqlCondition
from vex import SqlTable

type Book {
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")
variable long: SqlCondition<Book> = books.pagess.is_greater_than(value = 150)
```

> [!WARNING]
> The compiler trusts the types you declare: it does not see the real database. When a column is renamed there, the query fails while running.

See its functions in [SqlTable](#sqltable) and [SqlColumn](#sqlcolumn).

[Back to Types](#types)

###### Conditions of a query

A column gives conditions, and `and` and `or` put them together. Each `where` keeps fewer rows than the one before:

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlCondition
from vex import SqlQuery
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

variable short: SqlCondition<Book> = books.pages.is_less_than(value = 200)
variable about_vex: SqlCondition<Book> = books.title.contains(value = "Vex").or(value = books.title.starts_with(value = "How to"))

// ... where "pages" < $1 and ("title" like $2 escape '!' or "title" like $3 escape '!')
variable found: SqlQuery<Book> = books.where(condition = short).where(condition = about_vex).select()

// ... where "subtitle" is null
variable alone: SqlQuery<Book> = books.where(condition = books.subtitle.is(value = Maybe.None)).select()
```

A column that can be missing is a `Maybe`, and a `null` is a `Maybe.None`:

- **`is(value = Maybe.None)` finds the rows where it is missing.** It writes `is null`, since `= null` finds nothing in SQL.
- **`is_not(value = Maybe.Some(value = "Draft"))` also finds the rows where it is missing.** It writes `is distinct from`, since `<> 'Draft'` leaves them out without saying so.
- **In an order, missing values always come last**, whatever the direction. The query says so with `nulls last`, because databases do not agree.

A query is a value, so a filter can be optional:

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlFilter
from vex import SqlQuery
from vex import SqlTable
from vex import String

type Book {
  title: String
  pages: Integer
}

type BookSearch {
  books: SqlTable<Book>
  minimum: Integer
  title: Maybe<String>
}

function (search: BookSearch) to_query(): SqlQuery<Book> {
  variable long_books: SqlFilter<Book> = search.books.where(condition = search.books.pages.is_greater_than(value = search.minimum))

  return match search.title {
    Maybe.Some(title: String) -> long_books.where(condition = search.books.title.is(value = title)).select()
    Maybe.None -> long_books.select()
  }
}
```

[Back to SQL queries](#sql-queries)

###### Changing rows

`insert` takes a row, whose fields are the columns written. A column that is not in the row gets what the database gives it, like an `id`. `returning()` reads the rows changed, as `select()` does:

```typescript
from vex import Integer
from vex import SqlChange
from vex import SqlQuery
from vex import SqlTable
from vex import String

type Book {
  id: Integer
  title: String
  pages: Integer
}

type NewBook {
  title: String
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

// insert into "books" ("title", "pages") values ($1, $2)
variable added: SqlChange<Book> = books.insert(row = NewBook(title = "Dune", pages = 612))

// The same, then: returning "id", "title", "pages"
variable with_id: SqlQuery<Book> = added.returning()

// update "books" set "pages" = $1 where "title" = $2
variable corrected: SqlChange<Book> = books
  .where(condition = books.title.is(value = "Dune"))
  .set(column = books.pages, value = 604)
  .update()

// delete from "books" where "id" = $1
variable removed: SqlChange<Book> = books.where(condition = books.id.is(value = 12)).delete()
```

`delete()` and `update()` only come after a `where`, so a forgotten one never changes a whole table. To delete every row, write it: `books.delete_all()`.

[Back to SQL queries](#sql-queries)

###### Queries written as a text

Joins, groups and functions like `count` have no function yet. A query that needs them is written as a text, and gives the same `SqlQuery`:

```typescript
from vex import Integer
from vex import SqlQuery
from vex import String

type AuthorCount {
  author: String
  books: Integer
}

variable authors: SqlQuery<AuthorCount> = SqlQuery.from_text(
  sql = """
    select author, count(*) as books
    from books
    where pages > $1
    group by author
    """,
  values = [150]
)
```

- **The text is written in the code**, with no `${...}` in it, so a value never becomes a part of the query. The values are written apart, in order.
- **The compiler counts the values**, but it does not read the rest of the SQL: a mistake there fails while running.
- **Values can be of different types**: those that a [column](#sqlcolumn) holds, a `Maybe` of them, and types of yours that implement [SqlValue](#sqlvalue).
- **A text cannot start or end a [transaction](#transactions), nor change a setting**: it would do so for the next query too, since [connections are shared](#shared-connections). So a text that starts with `begin`, `start transaction`, `commit`, `end`, `rollback`, `abort`, `savepoint`, `release`, `prepare transaction`, `set`, `reset` or `discard` does not compile. `set local` does.

[Back to SQL queries](#sql-queries)

##### PostgreSQL

A `PostgreSqlConnection` runs [queries](#sql-queries) on a PostgreSQL database. `query` reads rows into a type of yours, and `execute` makes a change, then gives how many rows changed. See its functions in [PostgreSqlConnection](#postgresqlconnection), and what can fail in [PostgreSQL errors](#postgresql-errors).

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import List
from vex import Maybe
from vex import PostgreSqlConnection
from vex import PostgreSqlExecuteError
from vex import PostgreSqlQueryError
from vex import Result
from vex import Secret
from vex import SqlDirection
from vex import SqlTable
from vex import String

type Book {
  title: String
  pages: Integer
}

type Library {
  connection: PostgreSqlConnection
  books: SqlTable<Book>
}

async function (library: Library) long_books(minimum: Integer): Result<List<Book>, PostgreSqlQueryError> {
  return await library.connection.query(
    query = library.books
      .where(condition = library.books.pages.is_greater_than(value = minimum))
      .order_by(column = library.books.title, direction = SqlDirection.Ascending)
      .select(),
    within = Duration(value = 5, unit = DurationUnit.Seconds)
  )
}

async function (library: Library) add(book: Book): Result<Integer, PostgreSqlExecuteError> {
  return await library.connection.execute(
    change = library.books.insert(row = book),
    within = Duration(value = 5, unit = DurationUnit.Seconds)
  )
}

variable library: Library = Library(
  connection = PostgreSqlConnection(
    url = "postgresql://localhost:5432".to_url(),
    database = "library",
    user = "librarian",
    password = Maybe.Some(value = Secret(value = "secret")),
    tls = Maybe.None,
    max_connections = 10
  ),
  books = SqlTable(name = "books")
)

// Result.Ok(value = 1)
variable added: Result<Integer, PostgreSqlExecuteError> = await library.add(book = Book(title = "Dune", pages = 612))
variable long: Result<List<Book>, PostgreSqlQueryError> = await library.long_books(minimum = 500)
```

- **Making a `PostgreSqlConnection` connects to nothing.** The first query does, so there is no step to connect.
- **Its [URL](#urls) says where the server is, and nothing else**: `postgresql://`, a host, and a port, which is 5432 when it is left out. The name of the database, the user and the password are given apart. So a `postgresql://user:password@host/library`, as many hosting services give it, is refused: give each of its parts.
- **Columns go to the fields of the same name**, or of the name that [sql "..."](#sqltable) gives to the field. A column with no field is ignored. A field with no column is an error, and so are two columns with the same name, as a join can give.
- **A `null` needs a `Maybe`**: for another field, it is an error.
- **The columns are checked before the rows**, so a query that finds nothing still shows a mistake in its type.
- **`query` gives every row at once.** Use [limit](#limit-sqlorder) when there can be many.
- **`within` is for everything**: the wait for a connection, opening it, and the answer. Past it, the server stops the query too.
- **A query is never sent twice.** When the connection is lost, or `within` is over, before the answer to an `execute`, nobody knows whether the change was made. The message says that it may have been.
- **With `returning()`, a row that does not fit its type** is an error, but the change is made. In a [transaction](#transactions), it is undone.
- **Several changes that go together** are a [transaction](#transactions).
- PostgreSQL 15 to 19 are supported.
- The playground has no network: a query stops the program with a message saying so.

[Back to Types](#types)

###### Types of the columns

| Vex | PostgreSQL |
|---|---|
| `String` | `text`, `varchar`, `char`, `name`, `uuid`, `json`, `jsonb`, and its enumerations |
| `Integer` | `smallint`, `integer`, `bigint` |
| `Float` | `real`, `double precision` |
| `Decimal` | `numeric` |
| `Boolean` | `boolean` |
| `Bytes` | `bytea` |
| `Date` | `date` |
| `Time` | `time` |
| `DateTime` | `timestamp` |
| `Instant` | `timestamptz` |

- **Nothing is converted**: a `numeric` read into a `Float` is an error. A `count` is a `bigint`, so it goes into an `Integer`. An `avg`, and a `sum` of `bigint`, are `numeric`, so they go into a `Decimal`.
- **A column of another type is an error**, like an array or an `interval`. In a [text](#queries-written-as-a-text), it can become a text: `tags::text as tags`.
- **A value that Vex does not have is an error too**: the `infinity` of a date, the `NaN` of a number, the time `24:00`, or a `numeric` with too many digits for a `Decimal`.
- **A `char(5)` comes with the spaces that PostgreSQL adds** to fill it.
- **The connection is in UTC**: a `current_date` written in a text is the day in UTC.

[Back to PostgreSQL](#postgresql)

###### Logging in

- **The password is a [Secret](#secrets)**, so it cannot end in a log. `password = Maybe.None` says that there is none.
- **It never goes through the network**: the program and the server prove to each other that they know it, with SCRAM-SHA-256, the default of PostgreSQL since its version 14. The older ways are refused, with a message that says what to change on the server.
- **A server that asks for no password is accepted.** PostgreSQL often works this way for the programs of the same computer.
- **`tls = Maybe.None` is plain text**, and anyone on the way can read the queries and the rows. For a server on another computer, give a [Tls](#tls): `tls = Maybe.Some(value = Tls.system())`. A server that has no TLS is then an error: the program never goes on in plain text.

[Back to PostgreSQL](#postgresql)

###### Shared connections

A `PostgreSqlConnection` keeps up to `max_connections` connections open, and shares them between the tasks. It is always the same one wherever it goes, in a field or in a task.

- **When all are in use, a query waits for its turn**, in the order they asked, inside its `within`.
- **`max_connections` is a number written in the code**, and is at least 1. A PostgreSQL server accepts 100 connections by default, for all its programs together.
- **A connection that the server closed is not used again.** The program looks before each query, without a message to the server, and opens another one. So a server that starts again does not make the next queries fail.
- **What belongs to one connection is not for shared ones**, like a temporary table: the next query may not find it. For the same reason, a function that changes a setting, like `set_config`, must only do it for its own query.
- **A program between yours and the server**, like PgBouncer, was not tried.

[Back to PostgreSQL](#postgresql)

###### Transactions

A transaction is several queries that all happen, or none. The function given to `transaction` runs them, then says how it ends: `SqlCommit` keeps everything, and `SqlRollback` undoes everything. Each holds a value of yours, which `transaction` gives back.

Here, old books move to another table. When both changes do not agree on how many there are, nothing moves:

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit
from vex import Error
from vex import Integer
from vex import PostgreSqlConnection
from vex import PostgreSqlTransaction
from vex import PostgreSqlTransactionError
from vex import Result
from vex import SqlChange
from vex import SqlCommit
from vex import SqlRollback
from vex import SqlTable
from vex import SqlTransactionOutcome
from vex import String

type Book {
  title: String
  year: Integer
}

type IncompleteCopyError implements Error {
  copied: Integer
  deleted: Integer
}

function (error: IncompleteCopyError) message(): String {
  return "${error.copied} books were copied, but ${error.deleted} were deleted."
}

union ArchiveError {
  IncompleteCopyError
  PostgreSqlTransactionError
}

type Library {
  connection: PostgreSqlConnection
  books: SqlTable<Book>
  limit: Duration
}

async function (library: Library) archive(before: Integer): Result<Integer, ArchiveError> {
  variable outcome: SqlTransactionOutcome<Integer, IncompleteCopyError> = try await library.connection.transaction(
    within = Duration(value = 10, unit = DurationUnit.Seconds),
    with = async function (transaction: PostgreSqlTransaction): Result<SqlTransactionOutcome<Integer, IncompleteCopyError>, PostgreSqlTransactionError> {
      variable copied: Integer = try await transaction.execute(
        change = SqlChange.from_text(sql = "insert into archive select * from books where year < $1", values = [before]),
        within = library.limit
      )

      variable deleted: Integer = try await transaction.execute(
        change = library.books.where(condition = library.books.year.is_less_than(value = before)).delete(),
        within = library.limit
      )

      return match copied.equals(value = deleted) {
        Boolean.True -> Result.Ok(value = SqlCommit(value = deleted))
        Boolean.False -> Result.Ok(value = SqlRollback(value = IncompleteCopyError(copied = copied, deleted = deleted)))
      }
    }
  )

  return match outcome {
    SqlCommit -> Result.Ok(value = outcome.value)
    SqlRollback -> Result.Error(value = outcome.value)
  }
}
```

- **An error of the database undoes everything**, also when a `try` leaves early.
- **The first error ends the transaction**, whatever the program does with it: a query that the server refuses, a row that does not fit its type, a limit that is over, or a query whose task is cancelled. What comes after gives a `SqlTransactionEndedError`, and so does a `SqlCommit`.
- **`transaction` only fails with errors of the database.** An error of yours, like `IncompleteCopyError`, goes through it as the value of a `SqlRollback`.
- **Use the transaction inside the function, not the connection.** A query of the connection runs outside of the transaction: it does not see its changes, and stays when they are undone.
- **`within` is for the whole transaction**, with the wait for a connection. A function that still runs by then is stopped where it waits, and everything is undone. Each query has its own limit too.
- **Each query sees what was committed before it started**, the level that PostgreSQL calls `read committed`. So the same query can find other rows the second time, when another program commits in between. To read rows and keep the others from changing them, end the text of the query with `for update`.
- **Tasks can share a transaction.** They take turns, in the order they asked, since it is one connection.
- **When the connection is lost, or `within` is over, during the commit**, nobody knows whether everything was kept. The message says that it may be.
- **Two transactions can each wait for a row that the other one changed.** PostgreSQL then ends one of them, with a `SqlQueryError` whose `code` is `40P01`. Run it again: Vex does not do it by itself, since your function may have done something else, like sending a request.
- **The server undoes a transaction whose program is gone**, at the latest once it was asked nothing for as long as `within`.
- A transaction inside another one, a `savepoint`, is not possible yet.

When only an error of the database should undo everything, [commit_all](#commit_all-postgresqlconnection) is shorter: it commits as soon as the function gives a `Result.Ok`.

[Back to PostgreSQL](#postgresql)

##### SQLite

A `Sqlite` is a database in one file, with no server to run. It suits a tool, a small site, and tests. It runs the same [queries](#sql-queries) as a [PostgreSqlConnection](#postgresql): `query` reads rows into a type of yours, and `execute` makes a change, then gives how many rows changed. See its functions in [Sqlite](#sqlite-1), and what can fail in [SQLite errors](#sqlite-errors).

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import List
from vex import Nothing
from vex import Path
from vex import Result
from vex import SqlChange
from vex import SqlTable
from vex import Sqlite
from vex import SqliteExecuteError
from vex import SqliteOpenError
from vex import SqliteQueryError
from vex import String

type Note {
  text: String
}

type Notebook {
  database: Sqlite
  notes: SqlTable<Note>
  limit: Duration
}

async function (notebook: Notebook) prepare(): Result<Integer, SqliteExecuteError> {
  variable table: SqlChange<Nothing> = SqlChange.from_text(sql = "create table if not exists notes (text text not null)", values = [])

  return await notebook.database.execute(change = table, within = notebook.limit)
}

async function (notebook: Notebook) add(note: Note): Result<Integer, SqliteExecuteError> {
  return await notebook.database.execute(change = notebook.notes.insert(row = note), within = notebook.limit)
}

async function (notebook: Notebook) all(): Result<List<Note>, SqliteQueryError> {
  return await notebook.database.query(query = notebook.notes.select(), within = notebook.limit)
}

variable created: Result<Sqlite, SqliteOpenError> = await Sqlite.create(path = Path(value = "notes.db"))

return match created {
  Result.Ok(database: Sqlite) -> {
    variable notebook: Notebook = Notebook(
      database = database,
      notes = SqlTable(name = "notes"),
      limit = Duration(value = 1, unit = DurationUnit.Seconds)
    )
    variable prepared: Result<Integer, SqliteExecuteError> = await notebook.prepare()
    variable added: Result<Integer, SqliteExecuteError> = await notebook.add(note = Note(text = "Buy bread"))
    variable all: Result<List<Note>, SqliteQueryError> = await notebook.all()

    yield 0
  }
  Result.Error -> 1
}
```

- **`create` makes a new file, and fails when it exists. `open` fails when it does not.** SQLite alone makes an empty database when a name is misspelled. `Sqlite.in_memory()` writes nothing on the disk, and disappears after its last use.
- **The same rules as PostgreSQL for the rows**: columns go to the fields of the same name, a `null` needs a `Maybe`, and `query` gives every row at once.
- **One query at a time.** The queries of a `Sqlite` wait for each other, in the order they were asked. The other tasks of the program go on during a query.
- **`within` is for everything**: the wait for the other queries, the wait for a program that uses the file, and the query itself.
- **A `TimeoutError` means that nothing was changed.** SQLite undoes a change that is stopped. With PostgreSQL, a late change may have been made.
- **Several programs can use the same file.** While one writes, the others wait. Past `within`, this is a `SqliteBusyError`.
- **Foreign keys are checked.** SQLite does not check them unless it is asked to.
- **A name between `"` is always a column.** SQLite would take a misspelled one for a text, and say nothing.
- **The file closes after its last use**, like the one of a [FileWriter](#filewriter).
- The playground has no SQLite: opening a database stops the program with a message saying so.

[Back to Types](#types)

###### What a column holds

SQLite has few types, and any column can hold a value of any of them. So each value is checked when it is read:

| Vex | SQLite |
|---|---|
| `String` | A text. |
| `Integer` | An integer. |
| `Float` | A real, or an integer that a `Float` has exactly. |
| `Decimal` | An integer, or a real with 15 digits at most. |
| `Boolean` | The integer `0` or `1`. |
| `Bytes` | A blob. |
| `Date`, `Time`, `DateTime` | A text, like `2026-12-29T09:30:00`. |
| `Instant` | A text, always with 6 digits after the seconds, like `2026-12-29T09:30:00.000000Z`. |

- **Dates are texts that the functions of SQLite read**, like `date(due, '+1 day')`. Their order is the one of time, so `order_by` and `is_less_than` work.
- **A `Decimal` that is not whole keeps 15 digits.** One with more is an error, and nothing is sent. The digits written are not kept: `2.50` comes back as `2.5`. For amounts of money, an `Integer` of cents is exact.
- **A value is sent with its type.** In `length(title) > $1`, a text would never be a number. A [SqlValue](#sqlvalue) of yours is a text.
- **The values of a query are `$1`, `$2` and the next ones**, as with PostgreSQL. The other forms of SQLite, like `?`, are an error.

[Back to SQLite](#sqlite)

###### Transactions in SQLite

They are written like [those of PostgreSQL](#transactions), with a `SqliteTransaction`: `transaction` when your program can refuse, and `commit_all` when only an error of the database should undo everything.

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import Result
from vex import SqlTable
from vex import Sqlite
from vex import SqliteTransaction
from vex import SqliteTransactionError
from vex import String

type Account {
  name: String
  cents: Integer
}

type Bank {
  database: Sqlite
  accounts: SqlTable<Account>
  limit: Duration
}

// Both accounts are there, or neither.
async function (bank: Bank) open_both(first: Account, second: Account): Result<Integer, SqliteTransactionError> {
  return await bank.database.commit_all(
    within = Duration(value = 5, unit = DurationUnit.Seconds),
    with = async function (transaction: SqliteTransaction): Result<Integer, SqliteTransactionError> {
      variable one: Integer = try await transaction.execute(change = bank.accounts.insert(row = first), within = bank.limit)

      return await transaction.execute(change = bank.accounts.insert(row = second), within = bank.limit)
    }
  )
}
```

- **The first error ends the transaction**, whatever the program does with it. What comes after gives a `SqlTransactionEndedError`, and so does a `SqlCommit`.
- **The other queries of the database wait for its end.** So does a query of the `Sqlite` itself inside the function: it would wait until its `within` is over. Use the transaction there.
- **A transaction takes the right to write at once**, or waits for it. So another program cannot change what it read before it writes.
- **After an error, a limit or a cancelled task, nothing is kept.** This is always known, also when `within` is over during the commit.

[Back to SQLite](#sqlite)

###### What differs from PostgreSQL

The queries made with functions have the same text for both databases, and find the same rows. A few things differ:

- **The order of the texts.** SQLite puts them in the order of their characters: `Zoo` comes before `apple`, and `été` after `zoo`. PostgreSQL follows the language of its database. This also counts for `is_less_than`, `is_greater_than` and `is_between`.
- **A negative `limit`** gives every row, where PostgreSQL refuses it.
- **[Texts](#queries-written-as-a-text) are in the SQL of each database**: `tags::text` and `for update` are only for PostgreSQL.

[Back to SQLite](#sqlite)

##### Tasks

A task is async work that runs alongside the rest of the program. `spawn`, written before an async call, starts the call as a task and goes on right away, without waiting for it. Later, `await` on the task gives what the call gave.

Everything runs on one thread, so the tasks take turns: each time a task waits at an `await`, for the output, for input, or for [`Clock.sleep`](#sleep-clock), another one goes on.

A loop written with [`return again await`](#repeating) may never have to wait, when what it awaits is there each time, like room in a channel. So once a task went 128 rounds without waiting, it gives the others a turn, and goes on after those that are ready. The rounds of all its loops count, one inside the other or one after the other, until it waits. Each item of an awaited [each](#each-list) is a round too. They are counted in rounds, not in time, so the tasks take the same turns each time the program runs. Any other work that does not wait, like a long computation with no `await` in it, or a `map` over a long list, makes the other tasks wait until it is done.

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String
from vex import Task

type Kettle {
  name: String
}

async function (kettle: Kettle) boil(minutes: Duration): Result<Nothing, OutputError> {
  try await Output.log(message = "${kettle.name} heats up")

  await Clock.sleep(duration = minutes)

  try await Output.log(message = "${kettle.name} boils")

  return Result.Ok
}

variable tea: Kettle = Kettle(name = "tea")
variable soup: Kettle = Kettle(name = "soup")

// Both start now: soup heats up while tea waits.
variable first: Task<Result<Nothing, OutputError>> = spawn tea.boil(minutes = Duration(value = 300, unit = DurationUnit.Milliseconds))
variable second: Task<Result<Nothing, OutputError>> = spawn soup.boil(minutes = Duration(value = 100, unit = DurationUnit.Milliseconds))

// tea heats up, soup heats up, soup boils, tea boils
variable tea_done: Result<Nothing, OutputError> = await first
variable soup_done: Result<Nothing, OutputError> = await second

return match tea_done {
  Result.Ok -> match soup_done {
    Result.Ok -> 0
    Result.Error -> 1
  }
  Result.Error -> 1
}
```

A list of tasks is written `[spawn ..., spawn ...]`, or made by [`map`](#map-list) with a function that spawns a task for each item. `await tasks.all()` gives what each task gave, in the list's order, whether it failed or not, so no error is lost.

```typescript
from vex import File
from vex import FileContentError
from vex import List
from vex import Path
from vex import Result
from vex import String
from vex import Task

variable paths: List<Path> = [Path(value = "notes.txt"), Path(value = "missing.txt")]

// One task per file: both files are read at once.
variable reads: List<Task<Result<String, FileContentError>>> = paths.map(with = function (path: Path): Task<Result<String, FileContentError>> {
  return spawn File(path = path).content()
})

// What each task gave, in the list's order, failed or not.
variable contents: List<Result<String, FileContentError>> = await reads.all()

// Each one is handled: its text, or why there is none.
variable shown: List<String> = contents.map(with = function (content: Result<String, FileContentError>): String {
  return match content {
    Result.Ok(text: String) -> text
    Result.Error(error: FileContentError) -> error.message()
  }
})

return 0
```

No task can be forgotten, and so no error can be lost either. The compiler checks that:

- **a task is awaited where it was spawned**: it lives only in the variables of the function that spawned it, so it cannot be returned, put in a field or in another list, given to a function, or used in an anonymous function;
- **it is awaited once, on every path**: a task left unawaited when a `return` leaves, or awaited in only some arms of a `match`, does not compile, and neither does a second `await` of it;
- **no `try` runs between a `spawn` and its `await`**, since leaving early would lose the task's result: match the error by hand there, or await the task first. The limit of the `await` itself, `await task(within = ...)`, is no exception, nor is a list of `spawn`, from its second item on;
- **a list of tasks is awaited all at once**, with `await tasks.all()`, never one item at a time.

Any async call can be spawned, your own functions and the built-in ones like [`Clock.sleep`](#sleep-clock) or [`File.content`](#content-file), but not a `match`: put it in an async function, and spawn that one. A task never runs on another core: tasks spread over the CPU's cores are planned for a later version.

A task can be given a limit: `await task(within = ...)` gives what the task gave, or a `TimeoutError` once the limit is over. The task is then cancelled the way Ctrl-C stops a program: where it waits, or gives the others a turn, freeing what it holds and the tasks it spawned. It never goes on with its result thrown away, since an error it gave later would vanish.

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Result
from vex import String
from vex import Task
from vex import TimeoutError

type Oven {
  name: String
}

async function (oven: Oven) bake(): String {
  await Clock.sleep(duration = Duration(value = 10, unit = DurationUnit.Seconds))

  return "${oven.name} baked the bread"
}

variable baking: Task<String> = spawn Oven(name = "oven").bake()

// A second later: a TimeoutError, "The task did not end within 1000 milliseconds, so it was cancelled."
variable bread: Result<String, TimeoutError> = await baking(within = Duration(value = 1, unit = DurationUnit.Seconds))

return match bread {
  Result.Ok -> 0
  Result.Error -> 1
}
```

- **The limit shows in the type**: a `Task<T>` awaited with a limit gives a `Result<T, TimeoutError>`. A task that gives a `Result` gives it inside another, like `Result<Result<Page, FetchError>, TimeoutError>`, so its own failure and the limit are told apart.
- **At least the limit**, like [Clock.sleep](#sleep-clock); a task ending at the same moment as the limit wins.
- **A cancelled task leaves where it waits**: a value sent to the channel it was waiting on goes to the next `receive`.
- A list of tasks has no limit yet: `await tasks.all(within = ...)` is to discuss.

A program that runs until it is stopped, like a server, is a loop written with [`return again await`](#repeating), with no other way to end. Ctrl-C stops it.

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

type Metronome {
  sound: String
}

// Ticks every second, until Ctrl-C.
async function (metronome: Metronome) tick(): Result<Nothing, OutputError> {
  try await Output.log(message = metronome.sound)

  await Clock.sleep(duration = Duration(value = 1, unit = DurationUnit.Seconds))

  return again await metronome.tick()
}

variable metronome: Metronome = Metronome(sound = "tick")

return match await metronome.tick() {
  Result.Ok -> 0
  Result.Error -> 1
}
```

Ctrl-C (SIGINT), SIGTERM or SIGHUP stops a program the same way, whatever it does:

- every task stops at its next `await`, the top level included, and each round of a `return again await` loop counts as one, even a round that waits for nothing;
- stopping is not an error: no `match` arm runs for it, and nothing is returned;
- each task frees every value it holds on the way out, and the tasks it spawned and has not awaited yet, so a stopped program frees everything;
- the program prints nothing more, and ends by the signal itself, so the shell sees 130 for Ctrl-C, 143 for SIGTERM and 129 for SIGHUP. Every line written with `Output.log` before is out, since each one is written whole;
- a long computation with no `await` in it goes on until it reaches one. A second Ctrl-C ends the program at once, without waiting;
- an [HTTP server](#http-server) serving until `Stop.on_signal()` is let finish first: it stops accepting, answers the requests in progress for up to its `stop_timeout`, cancels the rest, then the program stops as above.

A signal ignored when the program started stays ignored, like SIGHUP for a program started with `nohup`, so it keeps running once the terminal is closed. In the playground, the Stop button ends the program at once, at any point.

[Back to Types](#types)

##### Channels

A channel carries values from task to task. State that many tasks need, like the people in a chat room, is owned by one task: the others send it what to do, and it keeps the state as the parameters of its loop. Values still never change, and no state is ever touched by two tasks.

`Channel<T>(capacity = ...)` makes a channel, and is its receiving end: [receive](#receive-channel) waits for the oldest value sent. [sender](#sender-channel) gives a [Sender](#sender), which [sends](#send-sender) to it. Each wait has a limit, `within`, after which it gives up with a `TimeoutError`: see [Timeouts](#timeouts). A question that needs an answer sends a channel to reply on, like `reply` here:

```typescript
from vex import Channel
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import List
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import Sender
from vex import String
from vex import Task
from vex import TimeoutError

type Join {
  name: String
  reply: Sender<Integer>
}

type Room {
  title: String
}

// Owns the members, one message at a time, until no one joined for a second.
async function (room: Room) listen(inbox: Channel<Join>, members: List<String>): Result<List<String>, OutputError> {
  return match await inbox.receive(within = Duration(value = 1, unit = DurationUnit.Seconds)) {
    Result.Ok(join: Join) -> {
      variable next: List<String> = members.append(value = join.name)

      try await Output.log(message = "${join.name} joins ${room.title}")

      // Someone who left without reading the answer does not hold up the room.
      match await join.reply.send(value = next.length(), within = Duration(value = 1, unit = DurationUnit.Seconds)) {
        Result.Ok -> Nothing
        Result.Error -> Nothing
      }

      return again await room.listen(inbox = inbox, members = next)
    }
    Result.Error -> Result.Ok(value = members)
  }
}

type Person {
  name: String
}

// Asks to join, and waits for the answer on a channel of its own.
async function (person: Person) enter(room: Sender<Join>): Result<Integer, TimeoutError> {
  variable answers: Channel<Integer> = Channel<Integer>(capacity = 1)

  try await room.send(value = Join(name = person.name, reply = answers.sender()), within = Duration(value = 1, unit = DurationUnit.Seconds))

  return await answers.receive(within = Duration(value = 1, unit = DurationUnit.Seconds))
}

variable inbox: Channel<Join> = Channel<Join>(capacity = 64)
variable room: Sender<Join> = inbox.sender()
variable listening: Task<Result<List<String>, OutputError>> = spawn Room(title = "lobby").listen(inbox = inbox, members = List<String>())

// ada joins lobby, then bob joins lobby
variable ada: Result<Integer, TimeoutError> = await Person(name = "ada").enter(room = room)

// Result.Ok(value = 2): bob is the second one in
variable bob: Result<Integer, TimeoutError> = await Person(name = "bob").enter(room = room)

// A second later, no one else joined, so the room gives its members: ["ada", "bob"]
variable members: Result<List<String>, OutputError> = await listening
```

- **A `Channel` stays with the tasks that receive from it**: it is only the type of a variable, or of a parameter of a function with a name, given to a task when it is spawned. It cannot be returned, put in a field, a list or a `Maybe`, sent, or used in an anonymous function: give `channel.sender()` instead.
- **A `Sender` goes anywhere**, like any value: in a field, in a list of members, in a message, in an anonymous function like a server's handler, and even through the channel it sends to.
- **A channel holds up to its capacity**, a number written in the code, at least 1. Sending to a full channel waits until a value was received, so a fast sender cannot make the memory grow.
- **Values come out in the order they were sent**, and the task that has waited longest to receive gets the next one.
- Once no task holds a channel's receiving end, the values waiting in it are freed, and a value sent after that is freed at once. The channel still counts it, so a full channel stays full.
- **`send` and `receive` are awaits** like the others: Ctrl-C stops a task waiting on them, and frees the values it was sending or that wait in its channels.

In the playground, channels work the same.

[Back to Types](#types)

###### Timeouts

Each wait on a channel has a limit, `within`: [receive](#receive-channel) gives up once no value came in that time, and [send](#send-sender) once the channel stayed full that long. Both then give a `TimeoutError` in their `Result`, so each timeout shows in the call, and in the errors a `match` names.

A chat room sends each line to every member. One who stopped reading only misses lines, instead of holding up the room:

```typescript
from vex import Channel
from vex import Duration
from vex import DurationUnit
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import Sender
from vex import String
from vex import TimeoutError

type Member {
  name: String
  inbox: Sender<String>
}

// Gives the member the line, waiting at most 2 seconds for room in their channel.
async function (member: Member) tell(line: String): Result<Nothing, OutputError> {
  return match await member.inbox.send(value = line, within = Duration(value = 2, unit = DurationUnit.Seconds)) {
    Result.Ok -> Result.Ok
    Result.Error(error: TimeoutError) -> {
      variable why: String = error.message()

      yield await Output.log(message = "${member.name} misses a line: ${why}")
    }
  }
}

// bob reads nothing: the first line fills his channel.
variable lines: Channel<String> = Channel<String>(capacity = 1)
variable bob: Member = Member(name = "bob", inbox = lines.sender())
variable first: Result<Nothing, OutputError> = await bob.tell(line = "hello")

// Two seconds later: bob misses a line: The channel stayed full for 2000 milliseconds, so the value was not sent.
variable second: Result<Nothing, OutputError> = await bob.tell(line = "are you there?")
```

- **30 seconds when it is left out**: `within` has a [default value](#default-values), so a wait always ends. A task meant to wait as long as the program runs, like a room waiting for people, writes `within = `[`Duration.forever()`](#forever-duration), so waiting forever shows in the code.
- **A server needs it most**: without a limit, a room sending to a member whose channel is full would wait for that member, and every other member would wait for the room. Nothing could tell: the server still accepts connections, so the program never looks stuck.
- **At least the limit**: a wait of 500 milliseconds gives up after 500 milliseconds or a little more, never sooner, like [Clock.sleep](#sleep-clock).
- **Nothing is lost**: a `receive` that gave up leaves the channel as it was, and a value sent afterwards waits for the next `receive`. A `send` that gave up frees the value it did not send, and leaves the channel as it was. A value, or room, that comes at the same moment as the limit wins.
- **A limit of 0** takes a value, or room, that is already there. Otherwise it lets the tasks ready to run go first, then gives up.
- **The message says how long**, like "Nothing was received within 500 milliseconds."
- Reading the console's [Input](#input) has no limit yet: `Input.line(within = ...)` comes in 0.4.
- A [task](#tasks) is awaited with a limit the same way, `await task(within = ...)`, and is cancelled once it is over.

In the playground, timeouts work the same.

[Back to Channels](#channels)

##### HTTP server

An [HttpServer](#httpserver) answers HTTP requests. [serve](#serve-httpserver) runs it: each connection gets a task of its own, on the same thread as the rest of the program, and the handler, an async anonymous function, turns each [request](#httprequest) into a [response](#httpresponse).

```typescript
from vex import Boolean
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpServer
from vex import HttpStatus
from vex import Maybe
from vex import Nothing
from vex import Port
from vex import Result
from vex import ServeError
from vex import Stop
from vex import String
from vex import UrlPath

type Library {
  name: String
}

// Greets on /hello, with the name from the query, and finds nothing anywhere else.
async function (library: Library) answer(request: HttpRequest): HttpResponse {
  variable path: UrlPath = request.path()

  return match path.equals(value = UrlPath(segments = ["hello"])) {
    Boolean.True -> {
      variable name: String = match request.query().get(key = "name") {
        Maybe.Some(value: String) -> value
        Maybe.None -> "you"
      }

      yield HttpResponse.text(status = HttpStatus.Ok, content = "${library.name} says hello to ${name}")
    }
    Boolean.False -> HttpResponse.text(status = HttpStatus.NotFound, content = "nothing at ${path}")
  }
}

variable library: Library = Library(name = "vex")
variable server: HttpServer = HttpServer(port = Port(value = 8080), origins = ["http://localhost:8080".to_url()])

// Runs until Ctrl-C.
variable served: Result<Nothing, ServeError> = await server.serve(until = Stop.on_signal(), handler = async function (request: HttpRequest): HttpResponse {
  return await library.answer(request = request)
})

// It could not start, like when the port is taken.
return match served {
  Result.Ok -> 0
  Result.Error -> 1
}
```

From another terminal:

<!-- skip -->
```bash
curl 'http://localhost:8080/hello?name=ada'
# vex says hello to ada
```

- **Routing is a `match`**: the handler compares `path()`, a [UrlPath](#urlpath), with `equals` or [starts_with](#starts_with-urlpath). See [how to read an id in it](#path-httprequest).
- **The handler never fails**: it gives an `HttpResponse`, not a `Result`, so each error it meets is answered, like with `HttpStatus.InternalServerError`.
- **A JSON body** is read into your own type with [`request.json<Book>()`](#json-httprequest), only when its content type says it is JSON, and a value is answered as JSON with [HttpResponse.json](#json-httpresponse-static).
- **A form** is read into your own type too, with the files it sends: see [Forms](#forms).
- **Only the [port](#port) and `origins` are required.** `origins` lists the sites whose pages can send something to the server: see [Requests from other sites](#requests-from-other-sites). The other settings have a [default value](#default-values):
  - `max_connections`, how many connections it holds at once: 1000;
  - `max_body_size`, the largest body it reads, a [FileSize](#filesize): 1 MB;
  - `header_timeout`, how long a client may take to send its request: 30 seconds;
  - `stop_timeout`, how long the requests in progress may take to finish once it stops: 30 seconds;
  - `open_to_every_site`, the paths that the pages of every site can use: none.
- **The port is taken when `serve` is called**, even with `spawn`, so a request sent right after finds the server. `serve` gives a `ServeError` only when it cannot start: `PortInUseError`, `PortPermissionError` or `AddressError`.
- **The server answers some requests itself**, before the handler, and closes the connection after: 400 to a request it cannot read, like a missing `Host` header, two different lengths, or a query with the same key twice; 403 to a request [from another site](#requests-from-other-sites); 413 to a body over `max_body_size`; 431 to headers over 16 KB; 400 to a body in chunks where what surrounds them, like extensions and trailers, takes over 16 KB more than the body; 501 to an unknown method or a transfer encoding other than `chunked`; 505 to a version other than HTTP/1.x; and 408 when the headers take longer than `header_timeout`, then again when the body does. A connection that sent nothing in that time is closed without an answer, and a client hanging up only ends its own connection.
- **No client keeps the server for itself**: reading a request takes a time in proportion to its size, however it is written or cut. A client that sends without a pause, or that sends many requests at once, still lets the other tasks go on, and `header_timeout` counts for it too.
- **HTTP/1.1 basics**: a connection stays open for the next request, requests sent one after the other without waiting are answered in order, a body can come in chunks, and `Expect: 100-continue` is answered. A `HEAD` request gets the headers without the body, and HTTP/1.0 is answered then closed.
- **What a response holds**: the server writes `content-length`, `date`, and `connection: close` when it closes, so they are not in [HttpHeader](#httpheader), and [with_header](#with_header-httpresponse) cannot give them. A 204, a 205 or a 304 has no body. A content type written in the code is checked when compiling; one known only while running that is not a valid content type gives a 500.
- **Stopping**: `until` says what stops the server: `Stop.on_signal()` on Ctrl-C, SIGTERM or SIGHUP, or a [Stop()](#stop) with `await stop.now()`. The server then stops accepting, closes the connections waiting for a request, and lets the requests in progress finish for up to `stop_timeout`. Those still running then are cancelled, like Ctrl-C cancels a task, and their clients see the connection closed. With a `Stop()`, `serve` then gives `Result.Ok`; with `Stop.on_signal()`, the program stops by the signal, ending with 130, 143 or 129. A second Ctrl-C ends it at once.
- **A full server makes new connections wait**, and refuses none. With `max_connections` of them, it closes the one that has waited longest for its client to send a request, for 100 milliseconds at least: HTTP allows it, and the client connects again for its next request. When all of them are busy, new ones wait until one ends. They wait in the system's queue, up to 4096 or what the system allows, and take no memory in the program. Past that, their clients try again by themselves, then give up. So the bodies of requests take `max_connections` times `max_body_size` at most. What is read from them takes memory too: see [Forms](#forms) for the files of a form.
- **What keeps a place**: a request being answered, one that started to come, for up to `header_timeout`, and an open [WebSocket](#websockets), for as long as it is open. So a server with WebSockets needs a high `max_connections`, or new people wait until someone leaves. The limit is for the whole server: a limit for each address is set in the proxy in front.
- **Open files**: each connection holds a file descriptor, so a Vex program raises its limit of open files to the most the system allows, when it starts. A server that has no more of them is full too, whatever its `max_connections`.
- **Plain HTTP only**: HTTPS is done by a proxy in front, like nginx or Caddy.
- `vexc --run` waits with select(2), which only watches descriptors below 1024: it holds about a thousand connections at once, and is full past that. A server under load runs compiled.
- **A connection can become a [WebSocket](#websockets)**, for messages both ways.
- The playground has no network: `serve` and `send` stop the program with a message saying so.

A test starts the server with `spawn`, sends it requests with the client that comes with Vex, an [HttpRequest](#httprequest) and its [send](#send-httprequest), then stops it:

```typescript
from vex import Bytes
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpError
from vex import HttpMethod
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpServer
from vex import HttpStatus
from vex import List
from vex import Nothing
from vex import Port
from vex import Result
from vex import ServeError
from vex import Stop
from vex import Task
from vex import Url

variable stop: Stop = Stop()
variable server: HttpServer = HttpServer(port = Port(value = 18080), origins = List<Url>(), max_connections = 1000, max_body_size = FileSize(value = 1, unit = FileSizeUnit.KiloBytes), header_timeout = Duration(value = 5, unit = DurationUnit.Seconds), stop_timeout = Duration(value = 5, unit = DurationUnit.Seconds))

variable serving: Task<Result<Nothing, ServeError>> = spawn server.serve(until = stop, handler = async function (request: HttpRequest): HttpResponse {
  return HttpResponse.text(status = HttpStatus.Ok, content = "pong")
})

// Result.Ok, a response with the status HttpStatus.Ok and the text "pong".
variable answer: Result<HttpResponse, HttpError> = await HttpRequest(method = HttpMethod.Get, url = "http://localhost:18080/ping".to_url(), body = Bytes(value = [])).send(
  within = Duration(value = 5, unit = DurationUnit.Seconds),
  max_body_size = FileSize(value = 1, unit = FileSizeUnit.MegaBytes)
)

await stop.now()

// Result.Ok
variable served: Result<Nothing, ServeError> = await serving
```

- **`http://` and `https://`**: the [Url](#urls) starts with one of them. Each request opens a connection of its own, closed after the response.
- **With `https://`, the server proves who it is** with a certificate, which is always checked. The request trusts those that the computer trusts, or those of its `tls`: see [TLS](#tls).
- **A redirect is a response like another one**: `send` gives it, and your program reads where it leads in its header `location`. To follow redirects, the request says so: see [with_redirects](#with_redirects-httprequest).
- **`within` covers it all**, from connecting to the last byte of the response, and gives a `TimeoutError` after. The other failures make an [HttpError](#http-errors).
- **A host's name** is looked up by the system, while the other tasks go on. An address like `127.0.0.1` needs no lookup. Requests looking for the same name at the same time share one lookup, and at most 64 names are looked up at once, the others waiting for their turn. Nothing is kept for the next requests: how long a name stays known is up to the system.
- **A host can have many addresses**, like `localhost`, which is often `::1` and `127.0.0.1`. They are tried in the order the system gives: the next one when an address refuses, or when it did not answer within 250 milliseconds. The slow ones are still waited for, up to 8 at a time, and the first to answer gets the request, which is sent once. The error is a `ConnectionRefusedError` when all of them refuse.
- **What `send` skips**: the interim answers a server may write before its response, with a status from 100 to 199, like 103 Early Hints.
- **The headers have a limit**, so a server cannot fill the memory with them: 64 KB with the interim answers, and 256 headers. Over it, the response is an `InvalidResponseError`.
- **`max_body_size` is the largest body it accepts**, a [FileSize](#filesize), so a server cannot fill the memory with it either. A body of exactly this size is accepted. A larger one gives a `ResponseTooLargeError`, and the connection is closed: before any of the body is read when the server says its size, as soon as it goes over otherwise. A response without a body, like the one to a `HEAD` request, is never too large, whatever size the server says.

[Back to Types](#types)

###### Requests from other sites

A page of any site can make the browser of its visitor send a request to your server, with the cookies of this visitor. So a page of `https://evil.example` could delete a book for someone who is logged in on your site. This attack is called CSRF. An `HttpServer` refuses these requests, and `origins` lists the sites that it trusts:

```typescript
from vex import HttpServer
from vex import Port
from vex import UrlPath

variable server: HttpServer = HttpServer(
  port = Port(value = 8080),
  origins = ["https://example.com".to_url(), "http://localhost:8080".to_url()],
  open_to_every_site = [UrlPath(segments = ["payments", "return"])]
)
```

- **Your own site is in the list too.** The server cannot know its address, since a proxy in front has another one. Most programs write two: the address of the site, and the one used on your computer.
- **A server that only programs call** lets no page in: `origins = List<Url>()`.
- **What is checked**: each `POST`, `PUT`, `PATCH` and `DELETE`, and each request that opens a [WebSocket](#websockets). A page of a site that is not in the list gets a 403, with a text that says why. The server answers before the handler, and before it reads the body.
- **A `GET` is not checked**, nor a `HEAD` or an `OPTIONS`: a link from another site to yours is a `GET`. So a `GET` must never change something, like deleting a book or logging out.
- **A request without the header `origin` is let in.** It comes from a program, like `curl`, and not from a page: browsers always send this header with what is checked.
- **An origin is a scheme, a host and a port.** `https://example.com` and `https://example.com:443` are the same one, but `https://www.example.com` is another one. An origin written in the list is checked when compiling: it starts with `http://` or `https://`, and has no path. In a URL known only while running, a path is not looked at, and a `ws://` never matches.
- **A page that does not say its site is refused.** Its origin is `null`, which any site can make its own page send. A page with the header `referrer-policy: no-referrer` sends it too, even to its own site: use `same-origin` instead.
- **`open_to_every_site` lists the paths that every site can use**, like a public API, or the page where a bank sends a customer back. Each one is a [UrlPath](#urlpath), and opens what is below it: `/payments/return` opens `/payments/return/42`, but not `/payments/returned`. `[UrlPath.root()]` opens the whole server.
- **These paths are written in the code**, so whoever reads the server sees them all. They are compared with [request.path()](#path-httprequest), like [starts_with](#starts_with-urlpath) does. A request whose path has a `..` is never open, so `/payments/return/../../books` is checked.
- **It does not say who the visitor is.** A program can write any `origin`, so the handler still checks who is logged in.
- **It does not let the pages of another site read your answers.** For this, the handler gives the header `HttpHeader.AccessControlAllowOrigin`.

[Back to Types](#types)

##### URLs

A [Url](#url) says where a request goes. An [HttpRequest](#httprequest), a [WebSocketRequest](#websocketrequest) and the `origins` of an [HttpServer](#httpserver) take one, and so do a [Tcp](#tcp-1) and a [PostgreSqlConnection](#postgresqlconnection).

It is made from its parts. What it does not need is left out:

```typescript
from vex import Domain
from vex import Maybe
from vex import Port
from vex import Url
from vex import UrlPath
from vex import UrlScheme

// https://example.com
variable site: Url = Url(scheme = UrlScheme.Https, base = "example", domain = Maybe.Some(value = Domain.Com))

// https://api.example.com:8080/books?page=2
variable books: Url = Url(
  scheme = UrlScheme.Https,
  base = "api.example",
  domain = Maybe.Some(value = Domain.Com),
  port = Maybe.Some(value = Port(value = 8080)),
  path = UrlPath(segments = ["books"]),
  query = ["page": "2"]
)

// http://localhost
variable local: Url = Url(scheme = UrlScheme.Http, base = "localhost")
```

Or it is read from a whole text, with [to_url](#to_url-string). The values of your program are given apart, to functions that write them the way a URL needs:

```typescript
from vex import Url
from vex import UrlPath

variable library: Url = "https://example.com/books".to_url()

// https://example.com/books?title=Dune%26author%3DHerbert
variable search: Url = library.with_query(values = ["title": "Dune&author=Herbert"])

// https://example.com/books/Dune%20Messiah
variable book: Url = library.with_path(path = UrlPath(segments = ["books", "Dune Messiah"]))
```

So a value always stays one value. This title holds a `&`, and the server reads it whole, instead of a parameter `author` that the program never wrote.

When everything is written in the code, the URL is checked while compiling, so it gives the `Url` directly. When a part comes from a file or from a user, it gives a [Result](#results):

```typescript
from vex import InvalidUrlError
from vex import Result
from vex import String
from vex import Url
from vex import UrlPath
from vex import UrlScheme

function (text: String) read_url(): Result<Url, InvalidUrlError> {
  return text.to_url()
}

// For "db.example.com": https://db.example.com/status
function (host: String) status_page(): Result<Url, InvalidUrlError> {
  return Url(scheme = UrlScheme.Https, base = host, path = UrlPath(segments = ["status"]))
}
```

- **The domain is the end of the host**, like `Domain.Com`, and `base` is all that comes before: `api.example.co` and `Domain.Uk` for `api.example.co.uk`. So `Domain.Con` does not compile. A misspelled name, like `exampel`, does.
- **A host with no domain leaves it out**: `localhost`, `db`, `127.0.0.1`, or `::1` without brackets. An IP address with a domain is an error.
- **A base written in the code that ends with a domain does not compile without it**: `base = "example.com"` is written `base = "example", domain = Maybe.Some(value = Domain.Com)`. A base known only while running can hold the whole host.
- **A value never goes inside the text**: `"https://example.com/${id}".to_url()` does not compile, since the value could change where the request goes, or what it asks. The message says which function to use.
- **A String is never converted**: `url = "https://example.com"` does not compile, and the message says to write `url = "https://example.com".to_url()`.
- **It starts with a [UrlScheme](#urlscheme)**: `http://` or `https://` for an `HttpRequest`, `ws://` or `wss://` for a `WebSocketRequest`, `tcp://` for a [Tcp](#tcp) and `postgresql://` for a [PostgreSqlConnection](#postgresql). The wrong one does not compile when the URL is written there. With another URL, [send](#send-httprequest), [open](#open-websocketrequest), [connect](#connect-tcp) and the queries give a `UrlSchemeError`, and nothing is sent.
- **What you wrote is never changed.** Only the values given to the functions are written another way.
- **A space or a letter with an accent** is written with `%` in the text of a URL, like `%20` for a space. The functions do it for you.
- **The host** has letters from a to z, digits, `-`, `.` and `_`, or is an address, like `127.0.0.1` or `[::1]`. A name with other letters also has a form without them, which starts with `xn--`: write this one.
- **No user name and no password**: URLs are often written in logs. Send them in a header, with `HttpHeader.Authorization`.
- **Two URLs are equal when their texts are.** `https://example.com` and `https://example.com:443` lead to the same place, but are not equal.
- **`..` can still lead to the folder above.** A [UrlPath](#urlpath) writes it `%2E%2E`, but many servers read that as `..` too. Check a segment that comes from a user when this matters.
- **In JSON, it is a text**, checked when it is read. In a database, it is not the type of a column: write its `to_string()`.

[Back to Types](#types)

##### HTTP requests and responses

An `HttpRequest` asks, an `HttpResponse` answers. Both are used on each side: a [server](#http-server) reads the request it got and makes a response, while a client makes a request and reads the response it got. See their functions in [HttpRequest](#httprequest) and [HttpResponse](#httpresponse).

On a server, the handler reads the request, then picks a status and a body for the response:

```typescript
from vex import HttpMethod
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import Integer
from vex import JsonBodyError
from vex import Result
from vex import String

type Book {
  title: String
  year: Integer
}

type Library {
  name: String
}

// Gives back the book it was sent, or says what is wrong with it.
function (library: Library) add(request: HttpRequest): HttpResponse {
  return match request.json<Book>() {
    Result.Ok(book: Book) -> HttpResponse.json(status = HttpStatus.Created, content = book)
    Result.Error(error: JsonBodyError) -> HttpResponse.text(status = HttpStatus.BadRequest, content = error.message())
  }
}

function (library: Library) answer(request: HttpRequest): HttpResponse {
  return match request.method() {
    HttpMethod.Get -> HttpResponse.text(status = HttpStatus.Ok, content = "Welcome to ${library.name}.")
    HttpMethod.Post -> library.add(request = request)
    HttpMethod.Head
    HttpMethod.Put
    HttpMethod.Patch
    HttpMethod.Delete
    HttpMethod.Options -> HttpResponse.text(status = HttpStatus.MethodNotAllowed, content = "Only GET and POST.")
  }
}
```

On a client, the request is made with a method, a URL and a body, sent with [send](#send-httprequest), and the response is read:

```typescript
from vex import Bytes
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpError
from vex import HttpMethod
from vex import HttpRequest
from vex import HttpResponse
from vex import Integer
from vex import Maybe
from vex import Result
from vex import String
from vex import UrlPath

variable request: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "http://localhost:8080/books?page=2".to_url(), body = Bytes(value = []))

// /books
variable path: UrlPath = request.path()

// "2"
variable page: String = match request.query().get(key = "page") {
  Maybe.Some(value: String) -> value
  Maybe.None -> "1"
}

variable answer: Result<HttpResponse, HttpError> = await request.send(
  within = Duration(value = 5, unit = DurationUnit.Seconds),
  max_body_size = FileSize(value = 1, unit = FileSizeUnit.MegaBytes)
)

// Like "200, text/plain; charset=utf-8", or why no response came.
variable summary: String = match answer {
  Result.Ok(response: HttpResponse) -> {
    variable code: Integer = response.status().code()

    variable kind: String = match response.headers().get(key = "content-type") {
      Maybe.Some(value: String) -> value
      Maybe.None -> "no content type"
    }

    yield "${code}, ${kind}"
  }
  Result.Error(error: HttpError) -> error.message()
}
```

- **Making a response**: `HttpResponse.text`, `HttpResponse.html`, `HttpResponse.json` and `HttpResponse.bytes` each set the content type, and [HttpResponse.websocket](#websocket-httpresponse-static) opens a [WebSocket](#websockets).
- **Reading a body** is the same on both: `body()` gives its [Bytes](#raw-bytes), `text()` a text, and `json<Book>()` a value of your own type. The last two give a [Result](#results), since the body may be something else. A request also has `form<Upload>()`, for the [forms](#forms) of a page.
- **Saving a body in a file** is `create_from_bytes(bytes = request.body())`, see [create_from_bytes](#create_from_bytes-file), for a photo sent to a server or an image downloaded. The body is saved as it came: a form with a file also holds what is around the file, so read it with [form](#forms) first.
- **Headers** are read with `headers()`, a [Map](#maps) whose names are in lowercase. `with_header` changes nothing in place: it gives a new request or response, in a Result, since a value holding a line break is refused.
- **A request to send has no content type** until you give it one: to send JSON, use `with_header` with `HttpHeader.ContentType` and `"application/json"`.
- **A 404 or a 500 is still a response**: `send` gives it in `Result.Ok`, so check its `status()`, which is always one of [HttpStatus](#httpstatus). An [HttpError](#http-errors) means that no valid response came, or one with a body over `max_body_size`.

[Back to Types](#types)

##### Forms

A page sends what its visitor wrote, and the files they chose, with a form:

```html
<form method="post" enctype="multipart/form-data">
  <input name="title">
  <input name="photo" type="file">
  <button>Send</button>
</form>
```

[form](#form-httprequest) reads it into a type of yours, which has a field for each of the fields you want. A file is a [FormFile](#formfile):

```typescript
from vex import File
from vex import FormError
from vex import FormFile
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import InvalidPathError
from vex import Path
from vex import Result
from vex import String

type Upload {
  title: String
  photo: FormFile
}

type Gallery {
  folder: Path
}

async function (gallery: Gallery) add(request: HttpRequest): HttpResponse {
  return match request.form<Upload>() {
    Result.Ok(upload: Upload) -> await gallery.save(photo = upload.photo)
    Result.Error(error: FormError) -> HttpResponse.text(status = HttpStatus.BadRequest, content = error.message())
  }
}

// The program chooses the name of the file, here from its content.
async function (gallery: Gallery) save(photo: FormFile): HttpResponse {
  return match gallery.folder.join(part = photo.content.to_sha256().to_hex()) {
    Result.Ok(path: Path) -> match await File(path = path).create_from_bytes(bytes = photo.content) {
      Result.Ok -> HttpResponse.text(status = HttpStatus.Created, content = "Saved.")
      Result.Error -> HttpResponse.text(status = HttpStatus.InternalServerError, content = "Not saved.")
    }
    Result.Error(error: InvalidPathError) -> HttpResponse.text(status = HttpStatus.InternalServerError, content = error.message())
  }
}
```

The type of a field says what it takes, and how many times:

```typescript
from vex import Boolean
from vex import Date
from vex import FormFile
from vex import Integer
from vex import List
from vex import Maybe
from vex import String
from vex import Time

type Reservation {
  name: String form "full-name"
  guests: Integer
  day: Date
  time: Time
  note: Maybe<String>
  terms: Boolean
  photos: List<FormFile>
}
```

The same function reads a form without files, which browsers send another way: `full-name=Ada&guests=4`. Its page needs no `enctype`.

| Type | In the form |
|---|---|
| `String` | Any text. |
| [FormFile](#formfile) | A file. |
| `Integer`, `Float`, `Decimal` | A number, like `12`, `4.5` or `9.90`. |
| `Boolean` | A box: `on` or `true` for `Boolean.True`, `false` or nothing for `Boolean.False`. |
| [Date](#date) | `2026-12-28` |
| [Time](#time) | `14:30:15`, or `14:30` |
| [DateTime](#datetime) | `2026-12-28T14:30:15`, or `2026-12-28T14:30` |
| [Instant](#instant) | `2026-12-28T13:30:15Z` |
| An [enumerable](#enumerables) | The name of its variant, like `Published`. |
| [Port](#port), [Url](#url) | Their text. |

Each of them can be in a `Maybe` or in a `List`, except a `Boolean` in a `List`. A type with any other field does not compile in `form<T>()`.

- **The name in the form is the name of the field.** To use another one, write it after the type of the field: `name: String form "full-name"`.
- **A missing field is an error**, unless it is a `Maybe`, a `List`, which is then empty, or a `Boolean`. The same name twice is an error too, unless it is a `List`, which keeps the order of the form. A field of the form with no field in your type is ignored.
- **In a `Maybe`, a field left empty is `Maybe.None`**, since browsers send an empty text for it. Without a `Maybe`, a `String` holds this empty text, and it is an error for a number or a date.
- **A box that is not checked sends nothing**, so a missing `Boolean` is `Boolean.False`. A name misspelled in the page is then always `Boolean.False`: check these names twice.
- **A file that was not chosen is a missing one.** An empty file that has a name is a file.
- **Nothing is changed in a text**: spaces around it stay, and browsers send `\r\n` for each line of a `<textarea>`.
- **The name of a file can lie**, and its type too: they are what the client wrote, which is why they are called `sent_name` and `sent_type`. A client can send `../../etc/passwd`, so choose the name on your disk yourself, like in the sample. `folder.join(part = photo.sent_name)` refuses a `/`, but `"uploads/${photo.sent_name}".to_path()` can leave the folder.
- **A page of any site can send a form to your server**, with the cookies of its visitor, as if they had sent it. The server refuses it with a 403, unless this site is in its `origins`: see [Requests from other sites](#requests-from-other-sites).
- **`max_body_size` is the limit of a whole form**, with all its files. The files read are copies, so a form can take twice its size in memory until the handler ends. A `List` of many short texts takes more, like with JSON.
- **A password** is a `String` in the form: make a [Secret](#secret) of it, with `Secret(value = login.password)`.

A request made by the program is read in the same way, so a test needs no server:

```typescript
from vex import FormError
from vex import HttpHeader
from vex import HttpMethod
from vex import HttpRequest
from vex import Integer
from vex import InvalidHeaderError
from vex import Result
from vex import String

type Reservation {
  name: String form "full-name"
  guests: Integer
}

variable bare: HttpRequest = HttpRequest(method = HttpMethod.Post, url = "http://localhost:8080/".to_url(), body = "full-name=Ada&guests=four".to_bytes())

// The text "four" of the field "guests" is not an Integer.
variable said: String = match bare.with_header(name = HttpHeader.ContentType, value = "application/x-www-form-urlencoded") {
  Result.Ok(request: HttpRequest) -> match request.form<Reservation>() {
    Result.Ok(reservation: Reservation) -> reservation.name
    Result.Error(error: FormError) -> error.message()
  }
  Result.Error(error: InvalidHeaderError) -> error.message()
}
```

[Back to Types](#types)

##### WebSockets

A WebSocket is a connection that stays open, on which a browser and a server send each other messages at any time. A handler of an [HTTP server](#http-server) opens one by answering with [HttpResponse.websocket](#websocket-httpresponse-static): the connection then belongs to the WebSocket's own handler, an async anonymous function given the [socket](#websocket), until it returns a [WebSocketClose](#websocketclose).

```typescript
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpServer
from vex import Nothing
from vex import Port
from vex import Result
from vex import ServeError
from vex import Stop
from vex import WebSocket
from vex import WebSocketBytes
from vex import WebSocketClose
from vex import WebSocketError
from vex import WebSocketMessage
from vex import WebSocketText

type Echo {
  limit: Duration
}

// Sends each message back, until the other side leaves.
async function (echo: Echo) answer(socket: WebSocket): Result<Nothing, WebSocketError> {
  variable message: WebSocketMessage = try await socket.receive()

  variable sent: Result<Nothing, WebSocketError> = match message {
    WebSocketText -> await socket.send(text = message.text, within = echo.limit)
    WebSocketBytes -> await socket.send_bytes(bytes = message.bytes, within = echo.limit)
  }

  try sent

  return again await echo.answer(socket = socket)
}

variable echo: Echo = Echo(limit = Duration(value = 5, unit = DurationUnit.Seconds))
variable server: HttpServer = HttpServer(port = Port(value = 8080), origins = ["https://example.com".to_url(), "http://localhost:3000".to_url()])

variable served: Result<Nothing, ServeError> = await server.serve(until = Stop.on_signal(), handler = async function (request: HttpRequest): HttpResponse {
  return HttpResponse.websocket(max_message_size = FileSize(value = 64, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds), handler = async function (socket: WebSocket): WebSocketClose {
    return match await echo.answer(socket = socket) {
      Result.Ok -> WebSocketClose(code = 1000, reason = "bye")
      Result.Error -> WebSocketClose(code = 1000, reason = "")
    }
  })
})

return match served {
  Result.Ok -> 0
  Result.Error -> 1
}
```

In a page of `http://localhost:3000`:

<!-- skip -->
```javascript
const socket = new WebSocket("ws://localhost:8080/")
socket.onmessage = event => console.log(event.data)
socket.onopen = () => socket.send("hello")
```

- **The `origins` of the server say whose pages can connect**, like for the other requests: see [Requests from other sites](#requests-from-other-sites). A page of any site can try to open a WebSocket to your server, with the cookies of its visitor, and no rule of the browser stops it. Here, the page is on another port than the server, so it is another origin.
- **A message is a [WebSocketMessage](#websocketmessage)**, a union of `WebSocketText` and `WebSocketBytes`, so a `match` covers both. One larger than `max_message_size`, a [FileSize](#filesize), closes the socket, before any memory is taken for it.
- **`receive` waits up to 1 hour** when its limit is left out, which is a [default value](#default-values). Someone who only listens can then stay silent for long, and [pings](#websocketrequest) see who is gone much sooner.
- **At most one message waits** for [receive](#receive-websocket). Until it is received, nothing more is read, so the other side is slowed down instead of filling the memory.
- **A socket closes once**. After that, `receive` and `send` give the error saying why, in a [WebSocketError](#websocket-errors), each time they are called. A message that came before the other side left is still received first. The handler is not stopped by a close: it goes on until it returns.
- **The close it returns is sent** when the socket is still open, and changes nothing otherwise. [close](#close-websocket) closes it earlier, from any task.
- **Pings are automatic**: when nothing came for `ping_every`, the server asks the other side whether it is still there, which browsers answer by themselves. When nothing comes for as long again after the ping, the connection is lost. The other side's pings are answered too. A ping and an answer go before the messages still waiting, right after the one on its way, so someone slow to read is not taken for someone who left.
- **A send that takes longer than `within` cuts the connection**, since half a message may be on its way: it gives a `TimeoutError`, and what comes after it a `ConnectionLostError`. A `receive` that gives up changes nothing.
- **Stopping the server** closes each WebSocket with the code 1001, so a `receive` gives an error right away. The handlers have until the server's `stop_timeout` to return, and are then cancelled.
- **The server refuses a request itself**, whatever the handler answered with `HttpResponse.websocket`: 426 when it does not ask for a WebSocket, and 400 when its key is not valid. One [from another site](#requests-from-other-sites) got its 403 before the handler.
- **Each open WebSocket counts in the server's `max_connections`**, and is never closed to make room for another one.
- **To send to everyone connected**, like in a chat, use a [room](#rooms).
- **What is not there**: messages are not compressed (the permessage-deflate extension is never agreed on), no subprotocol is chosen, and `wss://` is done by a proxy in front, like HTTPS.

Two tasks can share a socket, one receiving and one sending. A whole program doing so is [examples/chat.vex](examples/chat.vex), a chat written with tasks and channels. Here, a page gets a line each second, while the handler waits for it to leave:

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpResponse
from vex import Nothing
from vex import Result
from vex import String
from vex import Task
from vex import WebSocket
from vex import WebSocketClose
from vex import WebSocketError
from vex import WebSocketMessage

type Ticker {
  line: String
}

async function (ticker: Ticker) tick(socket: WebSocket): Result<Nothing, WebSocketError> {
  try await socket.send(text = ticker.line, within = Duration(value = 5, unit = DurationUnit.Seconds))

  await Clock.sleep(duration = Duration(value = 1, unit = DurationUnit.Seconds))

  return again await ticker.tick(socket = socket)
}

// Drops what the page sends, until it leaves.
async function (ticker: Ticker) listen(socket: WebSocket): Result<Nothing, WebSocketError> {
  variable message: WebSocketMessage = try await socket.receive()

  return again await ticker.listen(socket = socket)
}

variable ticker: Ticker = Ticker(line = "tick")

variable response: HttpResponse = HttpResponse.websocket(max_message_size = FileSize(value = 1, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds), handler = async function (socket: WebSocket): WebSocketClose {
  variable ticking: Task<Result<Nothing, WebSocketError>> = spawn ticker.tick(socket = socket)

  // Until the page leaves, or says nothing for an hour.
  match await ticker.listen(socket = socket) {
    Result.Ok -> Nothing
    Result.Error -> Nothing
  }

  // The task that sends is cancelled.
  match await ticking(within = Duration(value = 0, unit = DurationUnit.Seconds)) {
    Result.Ok(ended: Result<Nothing, WebSocketError>) -> match ended {
      Result.Ok -> Nothing
      Result.Error -> Nothing
    }
    Result.Error -> Nothing
  }

  return WebSocketClose(code = 1000, reason = "")
})
```

A program opens a WebSocket to a server with a [WebSocketRequest](#websocketrequest), like a test does with its own server. [open](#open-websocketrequest) connects, gives the socket to its handler, and gives back what the handler returns:

```typescript
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import Result
from vex import String
from vex import WebSocket
from vex import WebSocketBytes
from vex import WebSocketConnectError
from vex import WebSocketError
from vex import WebSocketMessage
from vex import WebSocketRequest
from vex import WebSocketText

type Visitor {
  name: String
}

// Says a name, and gives the first answer.
async function (visitor: Visitor) greet(socket: WebSocket): Result<String, WebSocketError> {
  try await socket.send(text = visitor.name, within = Duration(value = 5, unit = DurationUnit.Seconds))

  variable message: WebSocketMessage = try await socket.receive(within = Duration(value = 5, unit = DurationUnit.Seconds))

  return Result.Ok(value = match message {
    WebSocketText -> message.text
    WebSocketBytes -> "bytes"
  })
}

variable visitor: Visitor = Visitor(name = "ada")
variable request: WebSocketRequest = WebSocketRequest(url = "ws://localhost:8080/".to_url(), max_message_size = FileSize(value = 64, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds))

// From the echo server above: Result.Ok, holding a Result.Ok with "ada".
variable greeted: Result<Result<String, WebSocketError>, WebSocketConnectError> = await request.open(within = Duration(value = 5, unit = DurationUnit.Seconds), handler = async function (socket: WebSocket): Result<String, WebSocketError> {
  return await visitor.greet(socket = socket)
})
```

- **The socket lives as long as its handler**: once the handler returned, the socket is closed with the code 1000, unless it is closed already, so none is left open by mistake. Both sides use a [WebSocket](#websocket) the same way.
- **`within` covers connecting**, until the server accepted. The waits on the socket have their own limits.
- **Two errors, two places**: a `WebSocketConnectError` when no socket was opened, and what the handler makes of a `WebSocketError` after that. See [WebSocket errors](#websocket-errors).
- **`ws://` and `wss://`**: the second one is safe, like `https://`. The certificate of the server is always checked, against those that the computer trusts, or those of the request's `tls`: see [TLS](#tls).
- **What is not there**: the client sends no `Origin`, asks for no extension and no subprotocol, and does not follow a redirect.
- The playground has no network: `open` stops the program with a message saying so.

###### Rooms

A socket reaches one person: `socket.send` answers the one who wrote. A `WebSocketRoom` holds the sockets that hear each other. It is made once, outside the handler, and each socket joins it:

```typescript
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpRequest
from vex import HttpResponse
from vex import List
from vex import Maybe
from vex import Result
from vex import String
from vex import WebSocket
from vex import WebSocketClose
from vex import WebSocketError
from vex import WebSocketRoom

type Chat {
  room: WebSocketRoom
}

async function (chat: Chat) talk(name: String, socket: WebSocket): WebSocketClose {
  await chat.room.broadcast(text = "${name} joined", except = List<WebSocket>())

  // Until they leave.
  variable left: Result<WebSocketClose, WebSocketError> = await chat.room.join(socket = socket, on_message = async function (text: String): Maybe<WebSocketClose> {
    await chat.room.broadcast(text = "${name}: ${text}", except = [socket])

    return Maybe.None
  })

  await chat.room.broadcast(text = "${name} left", except = List<WebSocket>())

  return match left {
    Result.Ok(close: WebSocketClose) -> close
    Result.Error -> WebSocketClose(code = 1000, reason = "")
  }
}

// Once, for everyone.
variable chat: Chat = Chat(room = WebSocketRoom(capacity = 64))

function (chat: Chat) answer(request: HttpRequest): HttpResponse {
  variable name: String = match request.query().get(key = "name") {
    Maybe.Some(value: String) -> value
    Maybe.None -> "Someone"
  }

  return HttpResponse.websocket(max_message_size = FileSize(value = 4, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds), handler = async function (socket: WebSocket): WebSocketClose {
    return await chat.talk(name = name, socket = socket)
  })
}
```

- **[join](#join-websocketroom) lasts as long as the socket is in the room**, so what comes before it happens when someone arrives, and what comes after it when they left. Nothing is to be removed by hand.
- **`on_message` gets each text the socket sends**, one after the other. It gives `Maybe.None` to go on, or a [WebSocketClose](#websocketclose) to end the visit, which `join` then gives.
- **[broadcast](#broadcast-websocketroom) sends a text to every socket in the room**, but those of `except`. The room knows who is in it, so nobody is to be tracked: `except = [socket]` leaves out the person the handler is for, and `List<WebSocket>()` nobody.
- **To write to the person the handler is for**, use their socket's [send](#send-websocket). The message comes after the texts broadcast before it, and before those broadcast later. A room holds sockets, not names, so writing to someone else takes a program that keeps each name with its socket.
- **A broadcast gives Nothing**, since nobody knows yet who will get the text: someone whose connection just died looks connected until a ping goes unanswered. What goes wrong with a person ends their own `join`, once, which is the place to log it.
- **Nobody waits for someone slow**: a text that a socket cannot take yet waits for it. At most `capacity` texts wait in a room, whoever they wait for. When one more has to, the sockets still waiting for the oldest one are cut first: their own `join` gives a `ConnectionLostError`, and the others hear everything.
- **A text is kept once**, however many sockets it waits for, and freed when the last of them took it or was cut. A large text said to a thousand slow people takes hardly more memory than said to one, and a room never holds more than `capacity` texts, even when `except` makes each of them wait for different people.
- **Everyone who left is told apart**: `join` gives the [WebSocketError](#websocket-errors) saying why, whether they closed the page, lost their connection, or were cut.
- **Texts only, for now**: bytes close the socket, with the code 1003. Sending any type comes later, with [unions in JSON](#roadmap).
- **A socket is in one room at a time**: in two, each text it sends goes to one of them only.

[Back to WebSockets](#websockets)

[Back to Types](#types)

##### TLS

TLS makes a connection safe: nobody between a program and a server can read or change what they say, and the server proves who it is with a certificate. An [HttpRequest](#httprequest) uses it for `https://`, a [WebSocketRequest](#websocketrequest) for `wss://`, and a [TcpConnection](#tcpconnection) with [secure](#secure-tcpconnection):

```typescript
from vex import Bytes
from vex import HttpMethod
from vex import HttpRequest

variable books: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "https://example.com/books".to_url(), body = Bytes(value = []))
```

This request trusts the certificates that the computer trusts, like a browser does. To trust others, for a server of your own, give it a `Tls`. See its functions in [Tls](#tls-1).

```typescript
from vex import Bytes
from vex import HttpMethod
from vex import HttpRequest
from vex import InvalidCertificateError
from vex import Result
from vex import String
from vex import Tls

variable certificate: String = """
  -----BEGIN CERTIFICATE-----
  MIIBpzCCAU2gAwIBAgIUWdUd9Lal8vtoxcu7yHt5dHgCwgUwCgYIKoZIzj0EAwIw...
  -----END CERTIFICATE-----
  """

// Trusts only this one, and not those of the computer.
variable ours: Result<HttpRequest, InvalidCertificateError> = match Tls.trusting(certificates = certificate) {
  Result.Ok(tls: Tls) -> Result.Ok(value = HttpRequest(method = HttpMethod.Get, url = "https://localhost:8443/books".to_url(), body = Bytes(value = []), tls = tls))
  Result.Error(error: InvalidCertificateError) -> Result.Error(value = error)
}
```

- **`tls` is `Tls.system()` when it is left out** of an `HttpRequest` or a `WebSocketRequest`. It is the only argument of these two with a [default value](#default-values).
- **The certificate is always checked**: who signed it, its dates, and the name of the host. Nothing turns this off. To reach a server that signed its own certificate, trust this certificate.
- **TLS 1.2 and 1.3 only.** The older versions are not safe.
- **The hosts of a certificate are those of its list** (`subjectAltName`), like in a browser. Its common name is not looked at.
- **A connection that is cut is an error**, never taken for the end of what the server says.
- **A certificate that its authority took back** before its last day is still trusted: Vex does not ask for the lists of these.
- **OpenSSL 3 does the work.** A program that opens a connection, or reads certificates, needs it where it is compiled, and where it runs: it follows the updates of the computer. The other programs do not need it: see [Compile a program](#compile-a-program).
- **A server speaks plain HTTP**: a proxy in front of it, like nginx or Caddy, does HTTPS.
- The playground has no network: `Tls.trusting` stops the program with a message saying so.

[Back to Types](#types)

##### Tcp

A `Tcp` is a place to connect to, a [URL](#urls) with a host and a port, to speak a protocol that Vex does not have, like the one of Redis or of a mail server. `connect` gives a `TcpConnection`, which sends and receives [Bytes](#bytes). See its functions in [TcpConnection](#tcpconnection).

This asks a Redis server whether it is there:

```typescript
from vex import Bytes
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import Result
from vex import Tcp
from vex import TcpConnectError
from vex import TcpConnection
from vex import TcpError

union PingError {
  TcpConnectError
  TcpError
}

type Ping {
  server: Tcp
}

async function (ping: Ping) run(): Result<Bytes, PingError> {
  variable limit: Duration = Duration(value = 5, unit = DurationUnit.Seconds)
  variable connection: TcpConnection = try await ping.server.connect(within = limit)

  // PING, then the end of the line
  try await connection.send(bytes = Bytes(value = [80, 73, 78, 71, 13, 10]), within = limit)

  // +PONG, then the end of the line, which is the byte 10
  return await connection.receive_until(byte = 10, within = limit, max_size = FileSize(value = 1, unit = FileSizeUnit.KiloBytes))
}

variable answer: Result<Bytes, PingError> = await Ping(server = Tcp(url = "tcp://localhost:6379".to_url())).run()
```

- **The URL always has a port**, since none is the usual one: `tcp://localhost` is an `InvalidUrlError`. A path or a query is refused, like a wrong scheme.
- **TCP carries bytes, not messages**: what was sent at once can come in two parts, and two parts can come as one. [receive](#receive-tcpconnection) gives what came, [receive_exactly](#receive_exactly-tcpconnection) waits for a number of bytes, and [receive_until](#receive_until-tcpconnection) for a byte, like the one that ends a line.
- **Every call has a limit**, `within`, and gives a `TimeoutError` past it.
- **What was not given stays for the next call**: what came after the bytes asked for, and also what came before an error. So a `receive_exactly` that ran out of time can be asked again.
- **One task receives at a time.** While it waits, a second one gets a `ConnectionBusyError` at once. A task can send while another receives.
- **Tasks that send take turns**, in the order they asked, so what each one sends arrives whole.
- **A `send` past its limit cuts the connection**, since a part may have left. So does cancelling a task in the middle of one.
- **The connection closes after its last use**, like a [FileWriter](#filewriter): there is nothing to close by hand. With `vexc --run`, it can close a little later, once nothing in its block can use it.
- **For TLS, call [secure](#secure-tcpconnection)**, right after `connect` or later, when the protocol starts in plain text.
- **A client only**: a program cannot listen with it. For HTTP and WebSockets, see [HTTP server](#http-server).
- The playground has no network: `connect` stops the program with a message saying so.

[Back to Types](#types)

#### Custom types

A type gives a name to a concept of your program, made of fields. Its name is written in `PascalCase`: capitalized words joined together, with only letters and digits and no `_`, like `ShoppingCart`. The same goes for contracts, unions, enumerables, their variants and type parameters.

```typescript
from vex import Float
from vex import String

type Book {
  title: String
  price: Float
}

variable dune: Book = Book(title = "Dune", price = 9.5)
variable title: String = dune.title
```

A custom type has functions too, written next to it: see [Type functions](#type-functions). A field can also give its key in [JSON](#json), after its type: `first_name: String json "firstName"`. It is the same for the name of its column in a [query](#sql-queries), `pages: Integer sql "page_count"`, and for its name in a [form](#forms), `name: String form "full-name"`. A [`doc`](#documenting-your-code), always last, says what it is: `pages: Integer doc "Without the cover."`. These four are called annotations: they are written after the type of a field, and do not change it. A field that is nearly always the same can also have a [default value](#default-values), before them: `size: Integer = 20`.

[Back to Types](#types)

#### Functions in fields

A field can hold a function. Its type is written like an [anonymous function](#anonymous-functions) or an [async function](#async-functions).

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

type Button {
  label: String
  on_click: function (clicks: Integer): Result<String, ConversionError>
}

variable greeting: String = "Saved"

variable save: Button = Button(label = "Save", on_click = function (clicks: Integer): Result<String, ConversionError> {
  return Result.Ok(value = "${greeting} after ${clicks} clicks")
})

// Result.Ok(value = "Saved after 2 clicks")
variable clicked: Result<String, ConversionError> = save.on_click(clicks = 2)
```

The function given must have the same parameters as the field, with the same names and types, and the same return type.

> [!NOTE]
> A field holding a function is only called, never read: `variable handler = save.on_click` does not compile.

> [!WARNING]
> A value holding a function cannot be compared, since two functions cannot be told equal.

[Back to Types](#types)

#### Check at instantiation (new)

A type can check its values when they are created. For example, a longitude is a [Float](#float) from -180 to 180. By declaring a `new` [static function](#static-functions) on the type, every `Longitude(...)` goes through it, and gets a Result.

```typescript
from vex import Boolean
from vex import Error
from vex import Float
from vex import Result
from vex import String

type Longitude {
  value: Float
}

type OutOfBoundError implements Error {
  value: Float
}

function (error: OutOfBoundError) message(): String {
  return "A longitude is between -180 and 180, not ${error.value}."
}

function Longitude.new(value: Float): Result<Longitude, OutOfBoundError> {
  return match value.is_between(minimum = -180.0, maximum = 180.0) {
    Boolean.True -> Result.Ok(value = Longitude { value = value })
    Boolean.False -> Result.Error(value = OutOfBoundError(value = value))
  }
}

// Checked while compiling: Longitude(value = 200.0) would not compile.
variable paris: Longitude = Longitude(value = 2.35)

// Known only when the program runs: the result can be an error.
variable typed: Float = 2.35
variable checked: Result<Longitude, OutOfBoundError> = Longitude(value = typed)
```

Inside `new`, the value is built with its fields, written with braces: `Longitude { value = value }`. Only the file of the type can do this, so no one can skip the check.

A built-in type, like `Integer` or [WebSocketClose](#websocketclose), cannot be given a `new`: how its values are built never changes.

> [!NOTE]
> When every argument is written directly in the code, like `Longitude(value = 200.0)`, the compiler runs `new` itself: a wrong value does not compile, and a good one gives the value directly, without a Result.

These values are written directly in the code:

- a number, a Boolean, a variant of an enumerable, and a text without `${...}`;
- an empty list, map or set, like `List<String>()`;
- a list, a map, an `Entry`, a `Maybe`, a `Result` or a value of a type, like `Book(title = "Dune")`, when all that it holds is written directly in the code too;
- a text read by a built-in function, like `"1990-02-28".to_date()`: see [Texts read while compiling](#texts-read-while-compiling).

A variable, a function, and what a function gives are not, even `String.tab()`. Only `UrlPath.root()` is, since it is how the path `/` is written. Neither is a `Test`, [which holds one](#testing). A [default value](#default-values) that the call leaves out counts as if it was written.

```typescript
from vex import Boolean
from vex import Entry
from vex import Error
from vex import Integer
from vex import List
from vex import Result
from vex import String

type Library {
  books: List<String>
  shelf: Entry<String, Integer>
}

type FullShelfError implements Error {
  size: Integer
}

function (error: FullShelfError) message(): String {
  return "The shelf holds ${error.size} books."
}

function Library.new(books: List<String>, shelf: Entry<String, Integer>): Result<Library, FullShelfError> {
  return match books.length().is_greater_than(value = shelf.value) {
    Boolean.True -> Result.Error(value = FullShelfError(size = shelf.value))
    Boolean.False -> Result.Ok(value = Library { books = books, shelf = shelf })
  }
}

// Checked while compiling: a Library, not a Result, so there is nothing to match or try.
variable empty: Library = Library(books = List<String>(), shelf = Entry(key = "A", value = 10))

// Known only when the program runs: a Result.
variable books: List<String> = ["Dune"]
variable filled: Result<Library, FullShelfError> = Library(books = books, shelf = Entry(key = "A", value = 10))
```

Where a Result is needed, like in a function that returns one, put the value in it: `Result.Ok(value = Library(...))`.

A `new` that the compiler runs must give the same answer each time, and quickly. If it uses [Random](#random), takes too long, or builds more than 64 MB of texts and lists, the call does not compile, and the message says which. Put a value in a variable first: `new` then runs with the program, and gives a Result.

```typescript
from vex import EmptyRangeError
from vex import Integer
from vex import Random
from vex import Result

type Die {
  sides: Integer
  face: Integer
}

function Die.new(sides: Integer): Result<Die, EmptyRangeError> {
  variable face: Integer = try Random.integer(minimum = 1, maximum = sides)

  return Result.Ok(value = Die { sides = sides, face = face })
}

// Die(sides = 6) would not compile: its face changes at each run.
variable sides: Integer = 6
variable die: Result<Die, EmptyRangeError> = Die(sides = sides)
```

Without any value to give, like `Coin()`, there is nothing to put in a variable: write another [static function](#static-functions), like `Coin.create()`, instead of `new`.

[Back to Types](#types)

#### Texts read while compiling

A built-in function that reads a text follows the same rule. When the text is written in the code, the compiler reads it: a wrong text does not compile, and a right one gives the value directly.

```typescript
from vex import ConversionError
from vex import Date
from vex import Result
from vex import String
from vex import Url

// A Date, not a Result. "1990-02-30" would not compile: February 1990 has 28 days.
variable birthday: Date = "1990-02-28".to_date()

variable library: Url = "https://example.com/books".to_url()

// Known only when the program runs: a Result.
variable typed: String = "1990-02-30"
variable read: Result<Date, ConversionError> = typed.to_date()
```

- **These functions do it**: [to_url](#to_url-string), [to_date](#to_date-string), [to_time](#to_time-string), [to_date_time](#to_date_time-string), [to_instant](#to_instant-string), [to_timezone](#to_timezone-string), [to_path](#to_path-string), [to_integer](#to_integer-string), [to_float](#to_float-string), [to_decimal](#to_decimal-string), [parse_hex](#parse_hex-string) and [parse_base64](#parse_base64-string).
- **A text with `${...}`, or in a variable, gives a Result.** So moving a text to a variable changes the type of the call. A URL is stricter: [a value never goes inside its text](#urls).
- **`parse_json` always gives a Result**, since what it reads comes from elsewhere. A value known in advance is written `Book(title = "Dune")`.
- **A function of yours that reads a text** runs with the program. Only `new` runs while compiling.

[Back to Types](#types)

#### Equality

`equals(value =)` compares two values of the same type. It works on numbers, texts, Booleans, lists, dates and times, your own types, enumerables and unions, and compares everything inside them.

```typescript
from vex import Boolean
from vex import Float

type Point {
  x: Float
  y: Float
}

variable a: Point = Point(x = 1.0, y = 2.0)
variable b: Point = Point(y = 2.0, x = 1.0)
variable same: Boolean = a.equals(value = b)
```

A `Maybe` has no `equals`: [match](#conditions) it, then compare its value. Inside a list or one of your types, it is compared with the rest.

Two [Secrets](#secret) are compared too, and [always read to the end](#equals-secret), so the time it takes does not help anyone to guess one.

Errors cannot be compared, and so cannot the types that hold them.

[Back to Types](#types)

[Back to Documentation](#documentation)

### Functions

- [Type functions](#type-functions)
- [Static functions](#static-functions)
- [Default values](#default-values)
- [Functions on built-in types](#functions-on-built-in-types)
- [Async functions](#async-functions)
- [Anonymous functions](#anonymous-functions)

#### Type functions

Functions on types are the core of Vex. Functions define behavior to be run on a given type.

The value a function works on, called its receiver, comes first, in parentheses. Then come the function's name, its parameters with their types, and the type it gives back.

```typescript
from vex import Error
from vex import Result
from vex import String

enumerable InvoiceStatus {
  Pending
  Sent
  Paid
}

function (status: InvoiceStatus) to_string(): String {
  return match status {
    InvoiceStatus.Pending -> "pending"
    InvoiceStatus.Sent -> "sent"
    InvoiceStatus.Paid -> "paid"
  }
}

type InvoiceStatusError implements Error {
  current_status: InvoiceStatus
  desired_status: InvoiceStatus
}

function (error: InvoiceStatusError) message(): String {
  return "Cannot move from ${error.current_status} to ${error.desired_status}."
}

type Invoice {
  id: String
  status: InvoiceStatus
}

function (invoice: Invoice) mark_as_paid(): Result<Invoice, InvoiceStatusError> {
  return match invoice.status {
    InvoiceStatus.Pending
    InvoiceStatus.Paid -> Result.Error(value = InvoiceStatusError(current_status = invoice.status, desired_status = InvoiceStatus.Paid))
    InvoiceStatus.Sent -> Result.Ok(value = Invoice(id = invoice.id, status = InvoiceStatus.Paid))
  }
}

variable invoice: Invoice = Invoice(id = "F-42", status = InvoiceStatus.Sent)
variable paid: Result<Invoice, InvoiceStatusError> = invoice.mark_as_paid()
```

> [!NOTE]
> Every argument of a function is named, so you can write them in any order.

> [!NOTE]
> Function names are written in `snake_case`.

##### Choosing the type of a function

Before writing a function, find the concept it works on, and give it a type with the fields it needs. A function that prints a receipt belongs to a `Receipt`, and a function that checks an order belongs to an `Order`.

> [!TIP]
> Avoid **catch-all types**, like `type Utils {}` or `type Helpers {}`, that only exist to hold unrelated functions. Each function belongs with the concept it works on.

> [!TIP]
> Avoid **super types**, like an `App` or a `Manager` holding every value of the program. A type with many unrelated fields holds several concepts: split it, one type per concept.

[Back to Type functions](#type-functions)

[Back to Functions](#functions)

#### Static functions

A static function belongs to the [type](#types) itself rather than to one of its values: it has no receiver, and it is called on the type's name. It suits the work that makes a value, like a shortcut to create one.

```typescript
from vex import String

type Employee {
  email: String
  position: String
}

function Employee.intern(email: String): Employee {
  return Employee(email = email, position = "Intern")
}

variable ada: Employee = Employee.intern(email = "ada@company.com")
```

`new` is a special static function: it checks every value of the type. See [Check at instantiation](#check-at-instantiation-new).

[Back to Functions](#functions)

#### Default values

A field or a parameter that is nearly always the same can say its value where it is declared. A call that leaves it out takes this one.

```typescript
from vex import Boolean
from vex import Integer
from vex import List
from vex import String

type Page {
  number: Integer
  size: Integer = 20
}

type Library {
  books: List<String>
}

function (library: Library) find(text: String, exact: Boolean = Boolean.False): List<String> {
  return library.books.filter(with = function (book: String): Boolean {
    return match exact {
      Boolean.True -> book.equals(value = text)
      Boolean.False -> book.contains(value = text)
    }
  })
}

// Its size is 20
variable first: Page = Page(number = 1)
variable large: Page = Page(number = 1, size = 100)

variable library: Library = Library(books = ["Dune", "Dune Messiah"])

// ["Dune", "Dune Messiah"]: exact is Boolean.False
variable found: List<String> = library.find(text = "Dune")

// ["Dune"]
variable only: List<String> = library.find(text = "Dune", exact = Boolean.True)
```

- **Any of them can have one**, the first or the last: arguments are named, so their place does not matter. Fields, `new`, static functions, and the types and functions with [type parameters](#generics), like `items: List<T> = List<T>()`, can all have some.
- **It is written in the code**, like `20`, `"new"`, `["a", "b"]` or `Duration(value = 5, unit = DurationUnit.Seconds)`: see [what counts](#check-at-instantiation-new). It cannot use a variable or another parameter, nor call a function like `Clock.now()`. The functions that always give the same value are the only exception: [Duration.forever()](#forever-duration), [Tls.system()](#tls), [String.line_break()](#line_break-string), [String.tab()](#tab-string), [String.carriage_return()](#carriage_return-string) and [UrlPath.root()](#root-urlpath-static).
- **It is checked while compiling**, where it is declared, even when no call takes it. A wrong one, like `Port(value = 0)`, does not compile.
- **Leaving it out and writing it are the same.** `vexc --format` never removes an argument for being equal to its default: it can be there to be seen.
- **With `new`**, its parameters are what a call can leave out. The defaults of the fields then only serve inside the type, for `Page { ... }`.
- **The annotations come after**: `first_name: String = "Ada" json "firstName"`. It is the same for `sql`, `form` and `doc`.
- **Reading data never takes a default.** A field missing in [JSON](#json), in a [form](#forms) or in a row of a database stays an error: a default is for who writes the code, not for who sends the data.

A default is a value that the call does not show. So the [VS Code extension](#visual-studio-code) shows it in gray at the end of the call, while you hold `Ctrl+Option` on macOS or `Ctrl+Alt` elsewhere, and the message about a missing argument says what can be left out:

```text
main.vex:21:16
The call to "Page" is missing the argument "number".
Only what has a default can be left out: size = 20.
```

Three places take none, since who calls only sees a type, and could not tell which default is used: a function in a [contract](#contracts), the type of a [function in a field or a parameter](#functions-in-fields), and an [anonymous function](#anonymous-functions). A type that keeps a contract can give some to its own functions, for the calls made on the type itself.

<!-- error -->
```typescript
from vex import Integer

type Page {
  number: Integer
}

// Does not compile: a default cannot use another parameter
function (page: Page) jump(by: Integer, most: Integer = by): Integer {
  return most
}
```

[Back to Functions](#functions)

#### Functions on built-in types

`Integer`, `Float`, `Decimal`, `Symbol`, `String` and `Boolean` accept your own functions too, as long as their names are not already taken by a [built-in function](#api). This is "extending" a type.

```typescript
from vex import String

function (text: String) shout(): String {
  return "${text}!"
}

variable greeting: String = "Hello"

// "Hello!"
variable shouted: String = greeting.shout()
```

They can have [type parameters](#generics) of their own, like any function.

In a project, they go in a file named after the type, like `text/String.vex`: see [Modules and imports](#modules-and-imports).

[Back to Functions](#functions)

#### Async functions

Some work takes time, like writing to the output. Such functions are `async`, and their result must be awaited with `await`: the compiler refuses a call that is never awaited, since it would never run.

A function that awaits must itself be `async`.

```typescript
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

type Customer {
  name: String
}

async function (customer: Customer) greet(): Result<Nothing, OutputError> {
  try await Output.log(message = "Hello ${customer.name}")

  return Result.Ok
}

variable ada: Customer = Customer(name = "Ada")
variable greeted: Result<Nothing, OutputError> = await ada.greet()
```

> [!NOTE]
> [try](#error-bubbling-try) passes an error on to the caller, instead of handling it with `match`.

An `await` before a `match` is the same as an `await` in each of its arms, so every arm gives an async call:

```typescript
from vex import Boolean
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

variable name: String = "Ada"
variable greeted: Result<Nothing, OutputError> = await match name.is_empty() {
  Boolean.True -> Output.log(message = "Hello, whoever you are")
  Boolean.False -> Output.log(message = "Hello ${name}")
}

return match greeted {
  Result.Ok -> 0
  Result.Error -> 1
}
```

To run several async calls at once, start each one as a [task](#tasks).

[Back to Functions](#functions)

#### Anonymous functions

An anonymous function has no name: it is written where it is given, as an argument. For example, [`map`](#map-list) changes each item of a list with the function given as its `with` parameter, here to discount each price.

```typescript
from vex import Float
from vex import List
from vex import Result

variable prices: List<Float> = [9.5, 12.0]
variable discount: Float = 0.9

variable discounted: List<Float> = prices.map(with = function (price: Float): Float {
  return match price.multiplied_by(value = discount) {
    Result.Ok(total: Float) -> total
    Result.Error -> price
  }
})
```

It can use the values around it, like `discount` here.

[Back to Functions](#functions)

[Back to Documentation](#documentation)

### Conditions

Vex has no `if`: a program makes choices with `match`. It checks a value against each possibility, and gives the value of the arm that fits. A Boolean is matched like an [enumerable](#enumerables): the match must cover both `Boolean.True` and `Boolean.False`.

A match must cover every possibility of [Booleans](#boolean), [Maybe](#maybe), [Results](#result), [enumerables](#enumerables) and [unions](#unions), so adding a variant shows you every place to update.

```typescript
from vex import Boolean
from vex import Integer
from vex import String

variable age: Integer = 34

variable label: String = match age.is_greater_than(value = 17) {
  Boolean.True -> "adult"
  Boolean.False -> "minor"
}
```

Several possibilities can share an arm: write them one per line, and the arm after the last one.

```typescript
from vex import String

enumerable Day {
  Monday
  Tuesday
  Wednesday
  Thursday
  Friday
  Saturday
  Sunday
}

variable today: Day = Day.Saturday

variable plan: String = match today {
  Day.Saturday
  Day.Sunday -> "Rest."
  Day.Monday
  Day.Tuesday
  Day.Wednesday
  Day.Thursday
  Day.Friday -> "Work."
}
```

> [!NOTE]
> When a possibility holds a value, like `Result.Ok`, the arm names it, with its type: `Result.Ok(total: Float) -> ...`. Such a possibility has an arm of its own. See [Errors (Result)](#errors-result).
>
> An arm that never uses the value leaves its name out, `Result.Ok -> ...`: naming it without using it does not compile, like an import never used. When the value is itself a `Result` or a `Maybe`, the arm [names it and reads it](#errors-result).

#### Match that stands alone

A match does not have to give a value. Written on its own, as a step of a function or of the program, its arms do something, and an arm with nothing to do gives `Nothing`.

```typescript
from vex import Boolean
from vex import Integer
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

type Order {
  number: Integer
  paid: Boolean
}

async function (order: Order) ship(): Result<String, OutputError> {
  // Leaves the function here when the order is not paid.
  match order.paid {
    Boolean.True -> Nothing
    Boolean.False -> {
      return Result.Ok(value = "waiting for the payment")
    }
  }

  // Goes on, whether the line was written or not.
  match await Output.log(message = "Shipping ${order.number}") {
    Result.Ok -> Nothing
    Result.Error -> Nothing
  }

  return Result.Ok(value = "shipped")
}
```

- **An arm gives `Nothing`**, a call that gives nothing, like [`await Clock.sleep(...)`](#sleep-clock), or another match that stands alone. A block with several steps ends with `yield Nothing`, or leaves the function with `return`.
- **Any other value does not compile**, since nothing would use it: an arm giving an Integer, or a Result, which would then never be handled.
- **It covers every possibility**, like any match: doing nothing about an error is written, never forgotten.

[Back to Conditions](#conditions)

[Back to Documentation](#documentation)

### Yield and return

When an arm of a [match](#conditions) needs several steps, write them between braces: this is a block. A block ends in one of two ways.

- `yield` gives the arm its value. Only the block ends: the match takes that value, and the code after the match goes on. `yield` is only allowed in a block of a match.
- `return` leaves the whole function, right away, with its value. The rest of the function never runs.

```typescript
from vex import Boolean
from vex import Decimal
from vex import Result
from vex import String

variable price: Decimal = Decimal(value = 10.95)
variable apply_discount: Boolean = Boolean.True

variable message: String = match apply_discount {
  Boolean.True -> {
    variable discounted_price: Decimal = match price.minus(value = Decimal(value = 5.00)) {
      Result.Ok(cheaper: Decimal) -> cheaper
      Result.Error -> price
    }

    yield "Price is ${discounted_price} (discounted)"
  }
  Boolean.False -> "Price is ${price} (no discount)"
}
```

Here, an adult gets a drink with `yield`, then the welcome message. A minor gets a polite refusal, and `return` leaves `welcome` at once, so the welcome message is never printed for them.

```typescript
from vex import Boolean
from vex import Integer
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

type Guest {
  name: String
  age: Integer
}

async function (guest: Guest) welcome(): Result<Nothing, OutputError> {
  variable drink: String = match guest.age.is_greater_than(value = 17) {
    Boolean.True -> {
      try await Output.log(message = "Checking the ID of ${guest.name}: ok.")

      yield "a glass of wine"
    }
    Boolean.False -> {
      try await Output.log(message = "Sorry ${guest.name}, the bar is for adults.")

      return Result.Ok
    }
  }

  try await Output.log(message = "Welcome ${guest.name}, here is ${drink}.")

  return Result.Ok
}

variable ada: Guest = Guest(name = "Ada", age = 34)
variable sam: Guest = Guest(name = "Sam", age = 12)
variable first: Result<Nothing, OutputError> = await ada.welcome()
variable second: Result<Nothing, OutputError> = await sam.welcome()
```

It prints:

```text
Checking the ID of Ada: ok.
Welcome Ada, here is a glass of wine.
Sorry Sam, the bar is for adults.
```

The compiler checks three rules, so a block always says clearly how it ends:

- A block must end with `yield` or `return`.
- Nothing can come after them in the block, since it would never run.
- `yield` only ends a block of a match. To leave a function, use `return`.

[Back to Documentation](#documentation)

### Repeating

Vex has no loop keyword. Since values never change, repeating is written in two ways.

To work on each item of a list, give a function to the list's functions, like `map`, `filter` or `aggregate`: see [List](#list).

```typescript
from vex import Boolean
from vex import Float
from vex import Integer
from vex import List

variable prices: List<Float> = [9.5, 12.0, 30.0]

variable cheap: List<Float> = prices.filter(with = function (price: Float): Boolean {
  return price.is_less_than(value = 20.0)
})

variable count: Integer = cheap.length()
```

To do something for each item, without making a value, use [each](#each-list). It stops at the first error, and gives it back:

```typescript
from vex import Float
from vex import List
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result

type Receipt {
  prices: List<Float>
}

async function (receipt: Receipt) print(): Result<Nothing, OutputError> {
  try await receipt.prices.each(with = async function (price: Float): Result<Nothing, OutputError> {
    return await Output.log(message = "${price} €")
  })

  return await Output.log(message = "Thank you!")
}
```

For anything else, a function calls itself, each time with a value closer to the end. When calling itself is its last step, it says so with `again`: `return again` starts the function over with the new values, as a loop. It runs in constant memory, however many rounds it takes.

```typescript
from vex import Boolean
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

type Rocket {
  name: String
}

// Gives "3, 2, 1, Apollo takes off!" for 3 seconds.
function (rocket: Rocket) countdown(seconds: Integer, text: String): Result<String, OverflowError> {
  return match seconds.is_greater_than(value = 0) {
    Boolean.True -> {
      variable next: Integer = try seconds.minus(value = 1)

      return again rocket.countdown(seconds = next, text = "${text}${seconds}, ")
    }
    Boolean.False -> Result.Ok(value = "${text}${rocket.name} takes off!")
  }
}

variable apollo: Rocket = Rocket(name = "Apollo")
variable launch: Result<String, OverflowError> = apollo.countdown(seconds = 3, text = "")
```

Every loop shows in the code:

- `again` only follows `return`, and calls the function it is written in, on any value of its type: the receiver can be the loop's state, like `return again next.settle()`.
- A last step that calls the function itself without `again` does not compile. In a match, the arm becomes a block that leaves with `return again`.
- In an async function, the next round is awaited like any async call: `return again await server.serve()`. A program that runs until Ctrl-C is such a loop. One that never has to wait still gives the other tasks a turn, every 128 rounds: see [Tasks](#tasks).
- Each round frees what it made before the next one starts, except what it passes on, so a loop running for months uses as much memory as on its first round.

> [!WARNING]
> Without `again`, a function that calls itself is not a loop. This happens when it still has work to do with the result, like adding a text to it: each call stays in memory until the next one is done. After a few tens of thousands of calls, the memory kept for them runs out: the program writes `The program called itself too deeply, and stopped.` on its error output, and ends with the exit code `2`.
>
> To repeat that many times, do the work before the call and pass the result on as a parameter, like `text` in `countdown` above. The call is then the last step, and can use `return again`.

[Back to Documentation](#documentation)

### Enumerables

An enumerable is a value that is one of a fixed number of possibilities, called variants. Each variant is written on its own line, and is only a name: to give each possibility its own values, use a [union](#unions) of types.

```typescript
from vex import String

enumerable InvoiceStatus {
  Pending
  Sent
  Paid
  Canceled
}

variable status: InvoiceStatus = InvoiceStatus.Sent

variable message: String = match status {
  InvoiceStatus.Pending -> "Invoice not sent yet."
  InvoiceStatus.Sent -> "Invoice sent."
  InvoiceStatus.Paid -> "Invoice paid."
  InvoiceStatus.Canceled -> "Invoice canceled."
}
```

Like a type, an enumerable can have functions.

```typescript
from vex import Boolean

enumerable InvoiceStatus {
  Pending
  Sent
  Paid
  Canceled
}

function (status: InvoiceStatus) is_open(): Boolean {
  return match status {
    InvoiceStatus.Pending
    InvoiceStatus.Sent -> Boolean.True
    InvoiceStatus.Paid
    InvoiceStatus.Canceled -> Boolean.False
  }
}
```

The built-in [`Boolean`](#boolean) is an enumerable with two possibilities: `True` or `False`.

> [!NOTE]
> A variant belongs to its enumerable: `Light.Red` and `Color.Red` are two different values, even with the same name, and cannot be compared.

[Back to Documentation](#documentation)

### Unions

A union is like an [enumerable](#enumerables), except that it joins [types](#types) that already exist, one per line. A value of the union is a value of one of them.

```typescript
from vex import ConversionError
from vex import OverflowError

union NumberError {
  ConversionError
  OverflowError
}
```

A union of errors is an error itself: see [Custom errors](#custom-errors).

A union is matched like an enumerable, by naming its types. Inside an arm, the variable matched has the arm's type: in `Rgb -> ...`, `yellow` is an `Rgb`, so its fields can be read.

```typescript
from vex import Float
from vex import Integer
from vex import String

type Rgb {
  red: Integer
  green: Integer
  blue: Integer
}

type Rgba {
  red: Integer
  green: Integer
  blue: Integer
  alpha: Float
}

union Color {
  Rgb
  Rgba
}

variable yellow: Color = Rgb(red = 255, green = 255, blue = 0)

variable message: String = match yellow {
  Rgb -> "Color is RGB (${yellow.red}, ${yellow.green}, ${yellow.blue})"
  Rgba -> "Color is RGBA (${yellow.red}, ${yellow.green}, ${yellow.blue}, ${yellow.alpha})"
}
```

> [!NOTE]
> An arm never gives the value a second name: `Rgb(rgb: Rgb) -> ...` does not compile. To read the fields of a value that is not in a variable, like what a function returns, give it a variable first, then match it.

A union can join other unions, and an arm can name one of them, to cover all of its types at once:

```typescript
from vex import Float
from vex import Integer
from vex import String

type Rgb {
  red: Integer
  green: Integer
  blue: Integer
}

type Rgba {
  red: Integer
  green: Integer
  blue: Integer
  alpha: Float
}

type Named {
  name: String
}

union Exact {
  Rgb
  Rgba
}

union Color {
  Exact
  Named
}

variable teal: Color = Named(name = "teal")

variable kind: String = match teal {
  Exact -> "exact"
  Named -> "named ${teal.name}"
}
```

A union can have type parameters, like `Tree<T>`: see [Generic unions](#generic-unions).

A value goes where its union is expected as it is, like `Rgb(...)` in a `Color` variable. A list is not converted: a `List<Rgb>` is not a `List<Color>`, so give a list its type where it is made: `variable colors: List<Color> = [...]`.

> [!NOTE]
> A union joins errors, or other types, but not both. It has no functions of its own: its types have them. To call the same function on each of its types, the union can [keep a contract](#unions-keeping-a-promise).

[Back to Documentation](#documentation)

### Contracts

A contract is a promise that a type has certain functions, so different types can be used the same way.

A contract lists the signatures of its functions, one per line, without a body. Each type that implements it writes the bodies.

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

contract Shape {
  name(): String
  area(): Result<Integer, OverflowError>
}
```

A type keeps the promise by writing `implements Shape` and declaring each of these functions, with the same parameters and the same result. If one is missing or different, the program does not compile, and the compiler shows the function to write. A contract cannot promise `equals` nor `to_json`, which types already have.

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

contract Shape {
  name(): String
  area(): Result<Integer, OverflowError>
}

type Square implements Shape {
  side: Integer
}

function (square: Square) name(): String {
  return "square"
}

function (square: Square) area(): Result<Integer, OverflowError> {
  return square.side.multiplied_by(value = square.side)
}

type Rectangle implements Shape {
  width: Integer
  height: Integer
}

function (rectangle: Rectangle) name(): String {
  return "rectangle"
}

function (rectangle: Rectangle) area(): Result<Integer, OverflowError> {
  return rectangle.width.multiplied_by(value = rectangle.height)
}
```

A contract is then used like a type: a parameter, a field or a list of `Shape` accepts squares and rectangles alike. Calling `shape.area()` runs the function of the type the value really is.

```typescript
from vex import Integer
from vex import List
from vex import String

contract Shape {
  name(): String
}

type Square implements Shape {
  side: Integer
}

function (square: Square) name(): String {
  return "square"
}

type Circle implements Shape {
  radius: Integer
}

function (circle: Circle) name(): String {
  return "circle"
}

variable shapes: List<Shape> = [Square(side = 3), Circle(radius = 2)]

// "square and circle"
variable names: String = shapes.map(with = function (shape: Shape): String { return shape.name() }).join(separator = " and ")
```

The example [Printing shapes](#printing-shapes) prints the area of any shape.

A type may not need every parameter that the contract asks for. One that holds a [Maybe](#absent-values-maybe) or a [Result](#errors-result) must still be read, so nobody wonders whether it was forgotten:

```typescript
from vex import Integer
from vex import Maybe
from vex import Nothing
from vex import String

contract Notice {
  text(order: String, discount: Maybe<Integer>): String
}

type MailNotice implements Notice {
  name: String
}

function (notice: MailNotice) text(order: String, discount: Maybe<Integer>): String {
  return match discount {
    Maybe.Some(percent: Integer) -> "Dear ${notice.name}, ${order} is on its way, with ${percent} % off."
    Maybe.None -> "Dear ${notice.name}, ${order} is on its way."
  }
}

// A text message is short: it never shows the discount.
type PhoneNotice implements Notice {
  number: String
}

function (notice: PhoneNotice) text(order: String, discount: Maybe<Integer>): String {
  match discount {
    Maybe.Some -> Nothing
    Maybe.None -> Nothing
  }

  return "${order} is on its way."
}
```

> **A quicker way**: when both cases give the same value, they can share an arm. The function does the same, and still says that it saw the discount.

```typescript
from vex import Integer
from vex import Maybe
from vex import String

contract Notice {
  text(order: String, discount: Maybe<Integer>): String
}

type PhoneNotice implements Notice {
  number: String
}

function (notice: PhoneNotice) text(order: String, discount: Maybe<Integer>): String {
  return match discount {
    Maybe.Some
    Maybe.None -> "${order} is on its way."
  }
}
```

An [enumerable](#enumerables) keeps promises the same way, with one function for all its variants:

```typescript
from vex import String

contract Describable {
  describe(): String
}

enumerable InvoiceStatus implements Describable {
  Pending
  Paid
}

function (status: InvoiceStatus) describe(): String {
  return match status {
    InvoiceStatus.Pending -> "waiting for payment"
    InvoiceStatus.Paid -> "paid"
  }
}
```

A type can keep several promises, separated by commas: `type PaymentRefusedError implements Error, Describable { ... }`.

#### Unions keeping a promise

A [union](#unions) of types can keep a promise too, when each of its types keeps it. It writes no functions: calling one runs the function of the type the value really is, so there is no need to match first.

```typescript
from vex import Float
from vex import String

contract Describable {
  describe(): String
}

type Circle implements Describable {
  radius: Float
}

function (circle: Circle) describe(): String {
  return "a circle of radius ${circle.radius}"
}

type Square implements Describable {
  side: Float
}

function (square: Square) describe(): String {
  return "a square of side ${square.side}"
}

union Shape implements Describable {
  Circle
  Square
}

variable shape: Shape = Square(side = 2.0)

// "a square of side 2.0"
variable description: String = shape.describe()
```

A `Shape` can then also be given where a `Describable` is expected. If one of its types does not implement the contract, the program does not compile, and the compiler names that type.

> [!NOTE]
> A union of errors is already an `Error`, through its members, so it keeps no other promise: each of its errors does.

[Back to Documentation](#documentation)

### Generics

A generic type leaves some of its types open, as type parameters written after its name, like `T` in `DatabaseResults<T>`. Each use names them: a `DatabaseResults<Book>` holds books, a `DatabaseResults<User>` holds users. Lists, maps and `Maybe` work this way already.

```typescript
from vex import Integer
from vex import List
from vex import String

type DatabaseResults<T> {
  count: Integer
  results: List<T>
}

type Book {
  title: String
  author: String
}

type User {
  name: String
  email: String
}

variable books: DatabaseResults<Book> = DatabaseResults(count = 1, results = [Book(title = "Dune", author = "Frank Herbert")])
variable users: DatabaseResults<User> = DatabaseResults(count = 0, results = List<User>())
```

A type parameter is any `PascalCase` name that is not already a type: `T`, `Item`, `Key`. A type can have several, separated by commas, like `Pair<A, B>`.

The functions of a generic type name its type parameters again: on the receiver, like `(page: Page<T>)`, and after the type's name for the functions of the type itself, like `function Page<T>.empty()`. They are written once and work for every `Page`.

```typescript
from vex import Integer
from vex import List
from vex import Maybe
from vex import String

type Page<T> {
  items: List<T>
  number: Integer
}

function Page<T>.empty(): Page<T> {
  return Page { items = List<T>(), number = 1 }
}

function (page: Page<T>) first(): Maybe<T> {
  return page.items.first()
}

variable titles: Page<String> = Page.empty()

variable first: String = match titles.first() {
  Maybe.Some(value: String) -> value
  Maybe.None -> "none"
}
```

The compiler works out what each type parameter stands for, from the arguments, or from where the value goes: in `variable titles: Page<String> = Page.empty()`, `T` is `String`. A call behind `await`, `try` or `spawn` finds it there too: in `variable titles: Page<String> = try await Page.load()`, `T` is `String`. When nothing tells it, write the types after the name: `Page<String>.empty()`.

> [!NOTE]
> Nothing is guessed: if `T` cannot be worked out, the program does not compile and the message says where to write it.

A function can also have its own type parameters, after its name. Here `map` turns a `Page<T>` into a `Page<U>`, and `U` comes from the function given:

```typescript
from vex import Integer
from vex import List
from vex import String

type Page<T> {
  items: List<T>
  number: Integer
}

function (page: Page<T>) map<U>(change: function (item: T): U): Page<U> {
  return Page {
    items = page.items.map(with = function (item: T): U { return change(item = item) }),
    number = page.number
  }
}

variable words: Page<String> = Page(items = ["a", "bb"], number = 1)
variable lengths: Page<Integer> = words.map(change = function (item: String): Integer { return item.length() })
```

So can the [functions on built-in types](#functions-on-built-in-types), and [new](#check-at-instantiation-new):

```typescript
from vex import Boolean
from vex import Integer
from vex import List
from vex import String

function (condition: Boolean) choose<T>(yes: T, no: T): T {
  return match condition {
    Boolean.True -> yes
    Boolean.False -> no
  }
}

type Report {
  title: String
  lines: Integer
}

function Report.new<Item>(title: String, items: List<Item>): Report {
  return Report { title = title, lines = items.length() }
}

variable is_member: Boolean = Boolean.True

// 5: T is Integer
variable discount: Integer = is_member.choose(yes = 5, no = 0)

// Item is String
variable report: Report = Report(title = "Books", items = ["Dune", "Emma"])
```

A type parameter of a function's own appears in one of its parameters or in its result (for `new`, in one of its parameters), since each call finds there what it stands for: one that appears in neither is refused where it is written.

Inside generic code, a `T` can be stored, passed and given back, but it has no functions, cannot go inside `${...}` and cannot be compared, since it stands for any type.

A [type cannot keep a Result](#errors-result), so its `T` cannot stand for one: a `DatabaseResults<Result<Book, ConversionError>>` does not compile.

The `T` of a function can, and no error is lost there either:

- A parameter that holds a `T` is used, or removed.
- A function that does not look at each `T` cannot be given a Result or a [Maybe](#absent-values-maybe).
- A function that puts its `T` in a field of a type cannot be given a Result.

```typescript
from vex import Integer
from vex import List
from vex import String

type Shop {
  name: String
}

function (shop: Shop) count<T>(items: List<T>): Integer {
  return items.length()
}

function (shop: Shop) twice<T>(work: function (): T): List<T> {
  return [work(), work()]
}

// 2
variable books: Integer = Shop(name = "Books").count(items = ["Dune", "Emma"])
```

Here, `count` takes a list of texts, but not a list of Results, since it would count the errors without looking at them. `twice` takes a function that gives a Result: it gives both back, so the caller reads them.

> [!NOTE]
> Saying what a type parameter must allow, like being comparable or implementing a contract, comes later, with constraints. Until then, a generic type or union cannot implement a contract. An error cannot be generic, nor a union of errors, nor an enumerable.

#### Generic unions

A [union](#unions) can have type parameters too, each used by at least one of its types:

```typescript
from vex import Integer
from vex import String

type Leaf<T> {
  value: T
}

type Branch<T> {
  left: Tree<T>
  right: Tree<T>
}

union Tree<T> {
  Leaf<T>
  Branch<T>
}

variable numbers: Tree<Integer> = Branch(left = Leaf(value = 1), right = Leaf(value = 2))

variable shape: String = match numbers {
  Leaf -> "a leaf with ${numbers.value}"
  Branch -> "a branch"
}
```

An arm names the type alone, `Leaf` and not `Leaf<Integer>`: the variable matched already says what `T` is.

A function made for any program can then give back one of several cases, and each one holds a value of that program:

```typescript
from vex import Integer
from vex import List
from vex import Nothing
from vex import String

type Accepted<Kept> {
  value: Kept
}

type Refused<Reason> {
  value: Reason
}

union Answer<Kept, Reason> {
  Accepted<Kept>
  Refused<Reason>
}

type Desk {
  name: String
}

function (desk: Desk) describe<Kept>(answer: Answer<Kept, String>): String {
  return match answer {
    Accepted -> "${desk.name}: accepted"
    Refused -> "${desk.name}: refused, ${answer.value}"
  }
}

variable desk: Desk = Desk(name = "Returns")

variable books: Answer<Integer, String> = Accepted(value = 3)
variable late: Answer<Integer, String> = Refused(value = "too late")

// Nothing to hold, so nothing to give.
variable done: Answer<Nothing, String> = Accepted()

variable messages: List<String> = [desk.describe(answer = books), desk.describe(answer = late), desk.describe(answer = done)]
```

A field whose type is `Nothing` is left out when the value is made, like `Accepted()` above, and cannot be read.

A union with no type parameters can hold a generic type, whose types are then written:

```typescript
from vex import List
from vex import String

type Page<T> {
  items: List<T>
}

type EmptyShelf {}

union Shelf {
  Page<String>
  EmptyShelf
}

variable shelf: Shelf = Page(items = ["Dune", "Emma"])
```

> [!NOTE]
> A union holds a generic type only once: with `Page<Book>` and `Page<User>` in the same one, an arm `Page` could not tell which one it is. A type parameter is not one of its types either: `union Either<A, B> { A  B }` does not compile, since an arm would have no type to name. In both cases, hold the values in types with their own names.

[Back to Documentation](#documentation)

### Error handling

In Vex, a function that can fail says so: it returns a [Result](#result). There are no exceptions that jump out of nowhere.

- [Absent values (Maybe)](#absent-values-maybe)
- [Errors (Result)](#errors-result)
- [Error bubbling (try)](#error-bubbling-try)
- [Custom errors](#custom-errors)
- [Built-in errors](#built-in-errors)
  - [OutputError](#outputerror)
  - [File and folder errors](#file-and-folder-errors)
  - [InputError](#inputerror)
  - [JsonError](#jsonerror)
  - [Form errors](#form-errors)
  - [HTTP errors](#http-errors)
  - [WebSocket errors](#websocket-errors)
  - [Tcp errors](#tcp-errors)
  - [TLS errors](#tls-errors)
  - [PostgreSQL errors](#postgresql-errors)
  - [SQLite errors](#sqlite-errors)

#### Absent values (Maybe)

A Maybe is a value that may be missing: either `Maybe.Some(value = ...)` or `Maybe.None`. It replaces `null`, found in other languages: since the type says the value may be missing, you cannot forget to check.

You read it with [match](#conditions). The arm of `Maybe.Some` names the value, with its type.

```typescript
from vex import List
from vex import Maybe
from vex import String

variable names: List<String> = ["Ada", "Grace"]

variable third_name: String = match names.get(index = 2) {
  Maybe.Some(name: String) -> name
  Maybe.None -> "nobody"
}
```

The arm of `Maybe.None` gives a default value, like `"nobody"` here, or an error, in a [Result](#errors-result):

```typescript
from vex import Error
from vex import List
from vex import Maybe
from vex import Result
from vex import String

type NoGuestError implements Error {}

function (error: NoGuestError) message(): String {
  return "Nobody is invited."
}

type Party {
  guests: List<String>
}

function (party: Party) welcome(): Result<String, NoGuestError> {
  return match party.guests.first() {
    Maybe.Some(name: String) -> Result.Ok(value = "Welcome to the party of ${name}.")
    Maybe.None -> Result.Error(value = NoGuestError())
  }
}
```

To compare it, match it too, then use the `equals` of its value:

```typescript
from vex import Boolean
from vex import List
from vex import Maybe
from vex import String

variable names: List<String> = ["Ada", "Grace"]

variable starts_with_ada: Boolean = match names.first() {
  Maybe.Some(name: String) -> name.equals(value = "Ada")
  Maybe.None -> Boolean.False
}
```

A Maybe kept in a variable that nothing reads does not compile, like a [Result](#errors-result): match it, or remove the variable.

[Back to Error handling](#error-handling)

#### Errors (Result)

A Result is the outcome of something that can fail: either `Result.Ok(value = ...)`, or `Result.Error(value = ...)` with an error. `Result<Integer, ConversionError>` is an Integer, or a `ConversionError`.

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

variable text: String = "12"
variable typed: Result<Integer, ConversionError> = text.to_integer()

variable message: String = match typed {
  Result.Ok(number: Integer) -> "You typed ${number}."
  Result.Error(error: ConversionError) -> error.message()
}
```

A Result must be handled: the compiler refuses a program that ignores one, whether the call is written on its own or its Result is kept in a variable that nothing reads. The usual way is [match](#conditions).

```typescript
from vex import Integer
from vex import Result

variable year: Integer = 2026

variable next_year: Integer = match year.plus(value = 1) {
  Result.Ok(next: Integer) -> next
  Result.Error -> year
}
```

Sometimes there is nothing to do about an error, like a line of a log that could not be written. A [match that stands alone](#match-that-stands-alone) says so, and anyone reading the code sees which error is dropped.

```typescript
from vex import Nothing
from vex import Output
from vex import Result

match await Output.log(message = "Starting") {
  Result.Ok -> Nothing
  Result.Error -> Nothing
}
```

A list or a map of Results is read too: [map](#map-list) handles each one, and [find](#find-list) looks for one that failed. `length()` and `is_empty()` look at none of them, so a list that is only counted does not compile:

<!-- error -->
```typescript
from vex import Boolean
from vex import ConversionError
from vex import Integer
from vex import List
from vex import Result
from vex import String

variable typed: List<String> = ["12", "twelve"]

variable numbers: List<Result<Integer, ConversionError>> = typed.map(with = function (text: String): Result<Integer, ConversionError> {
  return text.to_integer()
})

// Boolean.False, and nobody knows that "twelve" is not a number.
variable nothing_typed: Boolean = numbers.is_empty()
```

It is the same for a map: `length()`, `is_empty()`, `keys()` and `has(key = ...)` look at none of its values. Read them with [get](#get-map) or [values](#values-map).

To count the errors, choose them with [filter](#filter-list), whose function looks at each Result. What it gives can then be counted:

```typescript
from vex import Boolean
from vex import ConversionError
from vex import Integer
from vex import List
from vex import Result
from vex import String

variable typed: List<String> = ["12", "twelve"]

variable numbers: List<Result<Integer, ConversionError>> = typed.map(with = function (text: String): Result<Integer, ConversionError> {
  return text.to_integer()
})

variable wrong: List<Result<Integer, ConversionError>> = numbers.filter(with = function (number: Result<Integer, ConversionError>): Boolean {
  return match number {
    Result.Ok -> Boolean.False
    Result.Error -> Boolean.True
  }
})

// 1
variable mistakes: Integer = wrong.length()
```

A Result can hold another one, like a [task awaited with a limit](#tasks): the task can be too long, or end with an error of its own. An arm then names what it holds, and matches it. With only `Result.Ok -> ...`, the second error would be lost, so it does not compile:

```typescript
from vex import ConversionError
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

type Shop {
  name: String
}

function (shop: Shop) save(quantity: String): Result<Result<Integer, ConversionError>, OverflowError> {
  return Result.Ok(value = quantity.to_integer())
}

variable text: String = match Shop(name = "Books").save(quantity = "x") {
  Result.Ok(saved: Result<Integer, ConversionError>) -> match saved {
    Result.Ok -> "The order is saved."
    Result.Error(error: ConversionError) -> error.message()
  }
  Result.Error(error: OverflowError) -> error.message()
}
```

It is the same for a [Maybe](#absent-values-maybe) in an arm, and for a list, a map or a [Secret](#secret) that holds Results or Maybes.

A parameter is read too, so a function cannot ignore an error that it is given:

<!-- error -->
```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

type Shop {
  name: String
}

function (shop: Shop) label(order: Result<Integer, ConversionError>): String {
  return shop.name
}
```

Read it, or remove it. A function that a [contract](#contracts) asks for keeps its parameters, and so does a function without a name: when one changes nothing, both cases [share an arm](#contracts), or a [match that stands alone](#match-that-stands-alone) says that nothing is done with it.

Giving it to another function is enough, since that one reads it. But a parameter that only goes round is read nowhere, so it does not compile: given to the next round of `return again`, or between two functions that call each other.

A type cannot keep a Result in a field, also inside a list, a map or a Maybe: nothing would make sure that its error is handled.

<!-- error -->
```typescript
from vex import ConversionError
from vex import Integer
from vex import Result

type Order {
  quantity: Result<Integer, ConversionError>
}
```

Handle it first, and keep what comes out of it. When the error matters later, a [union](#unions) says both cases, and a field can hold an error:

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

type Order {
  quantity: Integer
}

type RefusedOrder {
  text: String
  error: ConversionError
}

union Answer {
  Order
  RefusedOrder
}

type Shop {
  name: String
}

function (shop: Shop) read(text: String): Answer {
  return match text.to_integer() {
    Result.Ok(quantity: Integer) -> Order(quantity = quantity)
    Result.Error(error: ConversionError) -> RefusedOrder(text = text, error = error)
  }
}
```

A field can still hold a [Maybe](#absent-values-maybe), since a value that can be absent is part of what a type says. It can also hold a [function](#functions-in-fields) that gives a Result: who calls it reads the Result.

[Back to Error handling](#error-handling)

#### Error bubbling (try)

Inside a function that returns a Result, `try` takes the value out of a Result, or, on an error, stops the function and returns the error to its caller.

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result

type Invoice {
  price: Integer
  tax: Integer
}

function (invoice: Invoice) total(): Result<Integer, OverflowError> {
  variable sum: Integer = try invoice.price.plus(value = invoice.tax)

  return Result.Ok(value = sum)
}
```

[Back to Error handling](#error-handling)

#### Custom errors

An error is a type that fulfills the `Error` [contract](#contracts): it has a `message()` function that describes the problem to a human.

```typescript
from vex import Error
from vex import String

type OutOfStockError implements Error {
  product: String
}

function (error: OutOfStockError) message(): String {
  return "${error.product} is out of stock."
}
```

A function that can fail in several ways returns a [union](#unions) of errors.

To react to each error, match it, naming every error the value can be. A match on errors has no catch-all, so an error added later is a compile error everywhere it must be handled, instead of a surprise in production. Naming a union, like `OutputError`, names all of its errors at once. As in any match on types, the error is of the arm's type inside it.

```typescript
from vex import Boolean
from vex import Error
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

type OutOfStockError implements Error {
  product: String
}

function (error: OutOfStockError) message(): String {
  return "${error.product} is out of stock."
}

union OrderError {
  OutOfStockError
  OverflowError
}

type Order {
  product: String
  quantity: Integer
}

// Gives what is left in stock once the order is taken.
function (order: Order) take_from(stock: Integer): Result<Integer, OrderError> {
  variable left: Integer = try stock.minus(value = order.quantity)

  return match left.is_less_than(value = 0) {
    Boolean.True -> Result.Error(value = OutOfStockError(product = order.product))
    Boolean.False -> Result.Ok(value = left)
  }
}

variable tea: Order = Order(product = "tea", quantity = 3)

variable message: String = match tea.take_from(stock = 2) {
  Result.Ok(left: Integer) -> "${left} left."
  Result.Error(error: OrderError) -> match error {
    OutOfStockError -> "Sorry, no more ${error.product}."
    OverflowError -> "The quantity is too large."
  }
}
```

`Error` itself is a contract, never a type: `Result<Nothing, Error>` does not compile. A `Result` names the errors it can give, so every match on them reads against a fixed list.

[Back to Error handling](#error-handling)

#### Built-in errors

| Error | When |
|---|---|
| `OverflowError` | A number is too large for its type. |
| `DivisionByZeroError` | A number is divided by zero. |
| `DivisionError` | Either of the two above, from `divided_by`. |
| `DuplicateValueError` | A list made into a [Set](#set) holds a value twice: see [unique](#unique-list). |
| `DuplicateKeyError` | A list of entries made into a [Map](#map) holds a key twice, or the [query](#query-url) of a [Url](#url) does. |
| `EmptyRangeError` | A [Random](#random) range holds no value: its minimum is above its maximum, or no value with the digits asked lies between them. |
| `NegativeLengthError` | A length is below 0, like in [Random.bytes](#bytes-random). |
| `DifferentLengthsError` | Two [Bytes](#bytes) must have the same length, and do not: see [xor](#xor-bytes). |
| `RandomDecimalError` | Either an `EmptyRangeError` or an `OverflowError`, from [Random.decimal](#decimal-random). |
| `NegativeDurationError` | A [Duration](#duration) is made from a number below 0, [minus](#minus-duration) takes away a longer one, or [duration_since](#duration_since-instant) is given a later instant. |
| `DurationError` | Either a `NegativeDurationError` or an `OverflowError`, from a [Duration](#duration) made from a number known only while the program runs. |
| `NegativeFileSizeError` | A [FileSize](#filesize) is made from a number below 0. |
| `FileSizeError` | Either a `NegativeFileSizeError` or an `OverflowError`, from a [FileSize](#filesize) made from a number known only while the program runs. |
| `InvalidPortError` | A [Port](#port) is made from a number that is not from 1 to 65535. |
| `InvalidUrlError` | A [Url](#url) is read from a text that is not one, or made from parts that are not right, like a base with a port. |
| `InvalidDateError` | A [Date](#date) is made from numbers that are no date: 30 February, or a year not from 1 to 9999. |
| `InvalidTimeError` | A [Time](#time) is made from an hour, a minute, a second or a microsecond out of its range. |
| `NegativePeriodError` | A [Period](#period) is made from a number below 0. |
| `PeriodError` | Either a `MissingDayError` or an `OverflowError`, from a [Date](#date) moved by a Period. |
| `MissingDayError` | The month has no such day, like 31 February. It holds two dates: `last_of_month` and `first_of_next_month`. |
| `LocalTimeError` | Either a `SkippedTimeError`, a `RepeatedTimeError` or an `OverflowError`, from [to_instant](#to_instant-datetime). |
| `SkippedTimeError` | The clocks jump over this time. It holds `clock_change`, the [Instant](#instant) when they do. |
| `RepeatedTimeError` | The clocks show this time twice. It holds both instants, `first` and `second`. |
| `TimeoutError` | A wait on a [channel](#timeouts), on a [task](#tasks), on a [WebSocket](#websockets), or for a [request sent](#send-httprequest), lasted longer than its limit, `within`. Its message says how long. |
| `ConversionError` | A value cannot be converted: a text that is not a number, a date, a time, a timezone, hexadecimal digits or base64, a number that does not fit, codes that do not make one symbol, or bytes that are not a text. |
| `AssertionError` | A [test](#testing) assertion fails. |
| `OutputError` | Writing to the output fails: one of the [errors below](#outputerror). |
| `FileNotFoundError`, ... | A file or a folder cannot be read, written or found: see [File and folder errors](#file-and-folder-errors). |
| `InvalidPathError` | A text or parts do not make a valid [Path](#path). |
| `InputError` | Reading the console's input fails: see [InputError](#inputerror). |
| `JsonError` | A text is not JSON, or does not fit the type it is read into: see [JsonError](#jsonerror). |
| `JsonBodyError` | The body of an HTTP request or response cannot be read as JSON: see [JsonError](#jsonerror). |
| `FormError` | The body of an HTTP request cannot be read as a form: see [Form errors](#form-errors). |
| `ServeError` | An [HTTP server](#http-server) cannot start: see [HTTP errors](#http-errors). |
| `HttpError` | A request [sent](#send-httprequest) got no response, or one too large: see [HTTP errors](#http-errors). |
| `InvalidHeaderError` | A header given with [with_header](#with_header-httprequest) cannot be sent: see [HTTP errors](#http-errors). |
| `WebSocketError` | A [WebSocket](#websockets) closed, or a wait on it lasted too long: see [WebSocket errors](#websocket-errors). |
| `WebSocketConnectError` | A [WebSocketRequest](#websocketrequest) opened no WebSocket: see [WebSocket errors](#websocket-errors). |
| `InvalidCertificateError` | A text given to [Tls.trusting](#trusting-tls) does not hold certificates, or holds something else: see [TLS errors](#tls-errors). |
| `TlsError` | A connection cannot be made safe: see [TLS errors](#tls-errors). |
| `TcpConnectError`, `TcpError` | A [Tcp](#tcp) could not connect, or its connection could not send or receive: see [Tcp errors](#tcp-errors). |

Every error has a `message()`.

#### OutputError

A failed write gives the error matching what the system reports:

| Error | When |
|---|---|
| `BrokenPipeError` | The output was closed before everything was written, like a program reading it that stopped early. |
| `ConnectionResetError` | The connection was reset. |
| `DestinationUnavailableError` | The output has no destination. |
| `DeviceError` | The device failed to write. |
| `DeviceNotFoundError` | The output device does not exist. |
| `DiskFullError` | The disk is full. |
| `FileDescriptorUnavailableError` | The output is not open. |
| `FileNotDownloadedError` | The file is not downloaded yet, like a file kept in the cloud. |
| `FileTooLargeError` | The file is too large. |
| `InvalidOutputError` | This output cannot be written to. |
| `NetworkDownError` | The network is down. |
| `NetworkUnreachableError` | The network cannot be reached. |
| `PermissionDeniedError` | Writing was not permitted. |
| `QuotaExceededError` | The disk quota is exceeded. |
| `SystemBuffersFullError` | The system has no buffer space left. |
| `UnknownOutputError` | Any other failure the system reports. |

To handle them one by one, a match names all sixteen. Errors handled the same way share an arm:

```typescript
platform console

from vex import BrokenPipeError
from vex import ConnectionResetError
from vex import DestinationUnavailableError
from vex import DeviceError
from vex import DeviceNotFoundError
from vex import DiskFullError
from vex import FileDescriptorUnavailableError
from vex import FileNotDownloadedError
from vex import FileTooLargeError
from vex import InvalidOutputError
from vex import NetworkDownError
from vex import NetworkUnreachableError
from vex import Output
from vex import OutputError
from vex import PermissionDeniedError
from vex import QuotaExceededError
from vex import Result
from vex import SystemBuffersFullError
from vex import UnknownOutputError

return match await Output.log(message = "Report saved.") {
  Result.Ok -> 0
  Result.Error(error: OutputError) -> match error {
    // The reader stopped early, like `head`: nothing went wrong.
    BrokenPipeError -> 0
    DiskFullError
    FileTooLargeError
    QuotaExceededError -> 2
    PermissionDeniedError -> 3
    ConnectionResetError
    DestinationUnavailableError
    DeviceError
    DeviceNotFoundError
    FileDescriptorUnavailableError
    FileNotDownloadedError
    InvalidOutputError
    NetworkDownError
    NetworkUnreachableError
    SystemBuffersFullError
    UnknownOutputError -> 1
  }
}
```

When every output error is handled the same way, skip the inner match: `Result.Error -> 1`, or `Result.Error(error: OutputError) -> error.message()`.

The playground prints to the page, where writing does not fail.

[Back to Error handling](#error-handling)

#### File and folder errors

Each function of [File](#file) and [Directory](#directory) that can fail gives a union of only the errors it can give, like `FileContentError`. They share these errors:

| Error | When |
|---|---|
| `FileNotFoundError` | The file does not exist, or a folder on its path does not. |
| `DirectoryNotFoundError` | The folder does not exist. |
| `FileAlreadyExistsError` | A file is already where a new one would go: from [create](#create-file), [create_from_bytes](#create_from_bytes-file), [copy](#copy-file) and [move](#move-file), which never replace one. |
| `DirectoryAlreadyExistsError` | The folder to [create](#create-directory) is already there. |
| `NotAFileError` | The path names a folder, where a file is expected. |
| `NotADirectoryError` | The path names a file, where a folder is expected. |
| `ParentDirectoryNotFoundError` | The folder that should hold a new file or folder does not exist. |
| `DirectoryNotEmptyError` | A folder to [delete](#delete-directory) is not empty. |
| `AccessDeniedError` | The program is not allowed to do this, or the disk is read-only. |
| `NotUtf8TextError` | A file read with [content](#content-file) or [next (LineReader)](#next-linereader) is not a UTF-8 text. The same error comes from the console's input: see [InputError](#inputerror). |
| `DiskFullError` | The disk is full, or the disk quota is exceeded. |
| `UnknownFileSystemError` | Any other failure the system reports. |
| `InvalidPathError` | A text or parts do not make a valid [Path](#path). |

Each function gives one of these unions:

| Union | What it is |
|---|---|
| `FileReadError` | What can happen in [bytes](#bytes-file) and [size](#size-file). |
| `FileContentError` | What can happen in [content](#content-file) and [next (LineReader)](#next-linereader). |
| `FileCreateError` | What can happen in [create](#create-file) and [create_from_bytes](#create_from_bytes-file). |
| `FileOpenError` | What can happen in [writer](#writer-file). |
| `FileWriteError` | What can happen in [overwrite](#overwrite-file), [overwrite_from_bytes](#overwrite_from_bytes-file), [append](#append-file), [append_bytes](#append_bytes-file), [append_line](#append_line-filewriter) and [append_bytes (FileWriter)](#append_bytes-filewriter). |
| `FileCopyError` | What can happen in [copy](#copy-file). |
| `FileMoveError` | What can happen in [move](#move-file). |
| `FileDeleteError` | What can happen in [delete](#delete-file). |
| `DirectoryReadError` | What can happen in [files](#files-directory). |
| `DirectoryCreateError` | What can happen in [create](#create-directory). |
| `DirectoryDeleteError` | What can happen in [delete](#delete-directory). |

In the playground, files and folders are kept in memory: each run starts with an empty folder.

[Back to Error handling](#error-handling)

#### InputError

Reading a line of the console's input, with [Input.line](#line-input) or [next (InputReader)](#next-inputreader), gives an `InputError`, a union of:

| Error | When |
|---|---|
| `NotUtf8TextError` | The line is not a UTF-8 text, or holds a byte 0. The lines after it can still be read. |
| `UnknownInputError` | Any other failure the system reports, like an input that is a folder. |

The end of the input is not an error: it is `Maybe.None`.

When the input fails, the whole lines read before come first, then the error. The next read asks the system again: a folder fails each time, but another input may go on. The start of a line that came before the failure is not lost: the next read goes on with it, up to its `\n`, or to the end of the input.

[Back to Error handling](#error-handling)

#### JsonError

Reading JSON with [parse_json](#parse_json-string) gives a `JsonError`, a union of the errors below. Each message says where, with the line and column of the text, or the place of the value, like `$.authors[2].born`.

| Error | When | Message |
|---|---|---|
| `JsonSyntaxError` | The text is not JSON, or its values are nested more than 512 deep. | `The text is not JSON: expected "," or "]" at line 1, column 6.` |
| `JsonMissingFieldError` | A field that is not a `Maybe` is missing. | `The field "title" is missing at $[0].` |
| `JsonTypeError` | A value is not of the type expected, like a text for an `Integer`, or `null` for a field that is not a `Maybe`. | `Expected a text at $.title, found a number.` |
| `JsonTypeError` | A text is not a date, a time, or both, as its type asks. | `The text "2026-02-30" at $.born is not a date like 2026-12-28.` |
| `JsonTypeError` | A text is not a URL, as its type asks. | `The text "localhost" at $.home is not a URL like https://example.com/books.` |
| `JsonNumberError` | A number does not fit its type: a fraction for an `Integer`, a number out of its range, like 0 for a [Port](#port), or more than 18 digits after the dot for a `Decimal`. | `The number 1.5 at $.year is not an Integer: it has a fraction or an exponent.` |
| `JsonVariantError` | A text is not a variant of its enumerable. | `The text "Gone" at $.status is not a variant of Status: Draft, Published.` |
| `JsonDuplicateKeyError` | An object read into a type or a `Map` has the same key twice. | `The key "title" is there twice at $.` |

Reading the body of an HTTP request or response with [json](#json-httprequest) gives a `JsonBodyError`: one of the errors above, or one of these two, which a text cannot have.

| Error | When | Message |
|---|---|---|
| `JsonContentTypeError` | The content type is missing, or does not say JSON. | `The body is not said to be JSON: its content type is "text/plain".` |
| `JsonNotUtf8Error` | The body is not UTF-8. | `The body is not JSON: it is not UTF-8.` |

[Back to Error handling](#error-handling)

#### Form errors

[form (HttpRequest)](#form-httprequest) gives a `FormError`, a union of the errors below. The first mistake found is the one given.

| Error | When | Message, like |
|---|---|---|
| `FormContentTypeError` | The content type is missing, or is not the one of a form. | `The body is not said to be a form: its content type is "application/json".` |
| `FormSyntaxError` | The body is not a valid form. | `The body is not a form: its last line is missing.` |
| `FormNotUtf8Error` | A name or a text is not UTF-8, or holds a byte 0. | `The field "title" is not a UTF-8 text.` |
| `FormMissingFieldError` | A field is missing, or its file was not chosen. | `The field "photo" is missing.` |
| `FormDuplicateFieldError` | A name is there twice, for a field that is not a `List`. | `The field "title" is there twice.` |
| `FormTypeError` | A file came for a text, or a text for a file. | `The field "photo" is a text, not a file: the page needs enctype="multipart/form-data" on its form.` |
| `FormValueError` | A text is not a number, a date, a variant, or another value of the type. | `The text "four" of the field "guests" is not an Integer.` |

[Back to Error handling](#error-handling)

#### HTTP errors

[serve (HttpServer)](#serve-httpserver) gives a `ServeError` when the server cannot start, and [send (HttpRequest)](#send-httprequest) gives an `HttpError` when no response came, or one too large. [with_header](#with_header-httprequest) gives an `InvalidHeaderError`.

| Error | In | When | Message |
|---|---|---|---|
| `PortInUseError` | `ServeError` | Another program listens on the port. | `The port is already used by another program.` |
| `PortPermissionError` | `ServeError` | The program may not listen on the port, like one below 1024. | `The program is not allowed to listen on this port: on most systems, ports below 1024 need special rights.` |
| `AddressError` | `ServeError` | The address cannot be used. | `The server cannot listen there: the address cannot be used.` |
| `UrlSchemeError` | `HttpError` | The URL starts with something else, like `ws://`. Or the request is one that a server received, which has no URL to send it to. | `An HttpRequest takes a URL that starts with http:// or https://, and this one starts with ws://.` |
| `HostNotFoundError` | `HttpError` | No address has this name. | `The host was not found.` |
| `ConnectionRefusedError` | `HttpError` | No server listens at the address. | `The connection was refused: no server listens at this address.` |
| `ConnectionResetError` | `HttpError` | The server closed the connection before any response. | `The connection was reset.` |
| `CertificateError` | `HttpError` | With `https://`, the certificate of the server is not trusted, is out of date, or is for another host. | `The certificate of example.com is out of date.` |
| `TlsProtocolError` | `HttpError` | With `https://`, the server only speaks a version of TLS older than 1.2, or does not speak TLS at all. | `The server does not speak TLS on this connection.` |
| `ConnectionLostError` | `HttpError` | With `https://`, the connection was cut before the end of the response. | `The connection was lost: it was cut without a word.` |
| `InvalidResponseError` | `HttpError` | The server's response is not HTTP/1.x, stops before its end, has a status that is not from 100 to 599, or has more than 64 KB of headers or 256 of them. | `The server's answer is not valid HTTP.` |
| `ResponseTooLargeError` | `HttpError` | The response's body is larger than `max_body_size`. | `The server's answer has a body larger than 1000000 bytes.` |
| `RedirectError` | `HttpError` | A redirect cannot be followed: see [with_redirects](#with_redirects-httprequest). | `The server redirects more than 5 times.` |
| `TimeoutError` | `HttpError` | No whole response came within `within`. | `No response came within 5000 milliseconds.` |
| `InvalidHeaderError` | | A header's value holds a line break or another control character. | `The header is not valid: its value holds a line break or another control character.` |

[Back to Error handling](#error-handling)

#### WebSocket errors

[receive](#receive-websocket), [send](#send-websocket) and [send_bytes](#send_bytes-websocket) give a `WebSocketError`. Each says what happened in its message, for a log. Once a [WebSocket](#websockets) is closed, every call gives the same error again.

| Error | When | Message, like |
|---|---|---|
| `WebSocketClosedError` | The WebSocket was closed by the other side, by the program, or by the server stopping. | `The other side closed the WebSocket with the code 1001.` |
| `ConnectionLostError` | The connection ended without a close, did not answer a ping, or was cut after a send that took too long, or in a [room](#rooms), for reading too slowly. | `The connection was lost: the other side hung up without closing the WebSocket.` |
| `WebSocketProtocolError` | The other side sent what the protocol does not allow, a message larger than `max_message_size`, or bytes in a [room](#rooms). It is told so, with the code 1002, 1003, 1007 or 1009. | `The other side sent a message larger than 65536 bytes.` |
| `TimeoutError` | No message came within `within`, or the other side did not take one in that time. | `Nothing was received within 5000 milliseconds.` |

[open](#open-websocketrequest) gives a `WebSocketConnectError` when it opened no socket:

| Error | When | Message, like |
|---|---|---|
| `UrlSchemeError` | The URL starts with something else, like `https://`. | `A WebSocketRequest takes a URL that starts with ws:// or wss://, and this one starts with https://.` |
| `HostNotFoundError` | No address has this name. | `The host was not found.` |
| `ConnectionRefusedError` | No server listens at the address. | `The connection was refused: no server listens at this address.` |
| `ConnectionResetError` | The server closed the connection before any answer. | `The connection was reset.` |
| `CertificateError` | With `wss://`, the certificate of the server is not trusted, is out of date, or is for another host. | `The certificate of example.com is out of date.` |
| `TlsProtocolError` | With `wss://`, the server only speaks a version of TLS older than 1.2, or does not speak TLS at all. | `The server does not speak TLS on this connection.` |
| `ConnectionLostError` | With `wss://`, the connection was cut before the end of the answer. | `The connection was lost: it was cut without a word.` |
| `InvalidResponseError` | The server's answer is not HTTP/1.x, stops before its end, or has more than 16 KB of headers or 256 of them. | `The server's answer is not valid HTTP.` |
| `WebSocketRefusedError` | The server answered, but did not open the WebSocket. | `The server did not open a WebSocket: it answered with the status 403.` |
| `TimeoutError` | The server did not accept within `within`. | `The WebSocket was not open within 5000 milliseconds.` |

[Back to Error handling](#error-handling)

#### Tcp errors

[connect](#connect-tcp) gives a `TcpConnectError` when it opened no connection:

| Error | When | Message, like |
|---|---|---|
| `UrlSchemeError` | The URL does not start with `tcp://`, or it has a path or a query. | `A Tcp takes a URL that starts with tcp://, and this one starts with https://.` |
| `HostNotFoundError` | No address has this name. | `The host was not found.` |
| `ConnectionRefusedError` | No server listens at the address. | `The connection was refused: no server listens at this address.` |
| `TimeoutError` | The connection was not open within `within`. | `The connection was not open within 5000 milliseconds.` |

The functions of a [TcpConnection](#tcpconnection) that send and receive give a `TcpError`:

| Error | When | Message, like |
|---|---|---|
| `ConnectionLostError` | The connection was cut, or it ended before the bytes that [receive_exactly](#receive_exactly-tcpconnection) or [receive_until](#receive_until-tcpconnection) waits for. Also given by the first connection, once [secure](#secure-tcpconnection) was called on it. | `The connection ended after 3 of the 8 bytes.` |
| `TimeoutError` | It took longer than `within`. | `Only 3 of the 8 bytes came within 5000 milliseconds.` |
| `ConnectionBusyError` | Another task receives already. | `Another task already receives on this connection.` |
| `ResponseTooLargeError` | The byte of `receive_until` is not in the first `max_size` bytes. | `The byte 10 is not in the first 1000 bytes.` |
| `NegativeLengthError` | The `length` of `receive_exactly`, known only while running, is negative. | `The length is negative: a length counts something, from 0.` |
| `ConversionError` | The `byte` of `receive_until`, known only while running, is not from 0 to 255. | `The value cannot be converted: ...` |

[Back to Error handling](#error-handling)

#### TLS errors

[Tls.trusting](#trusting-tls) gives an `InvalidCertificateError`, whose message says what is wrong in the text, like `The certificate number 2 is cut or damaged.`

A `TlsError` says why a connection cannot be made safe with [TLS](#tls). [send (HttpRequest)](#send-httprequest) and [open (WebSocketRequest)](#open-websocketrequest) have these errors among theirs, in `HttpError` and `WebSocketConnectError`. [secure (TcpConnection)](#secure-tcpconnection) gives a `TlsError`.

| Error | When | Message, like |
|---|---|---|
| `CertificateError` | The certificate of the server is not trusted, is out of date, or is for another host. | `The certificate of db.example.com is out of date.` |
| `TlsProtocolError` | The server only speaks a version of TLS older than 1.2, or does not speak TLS at all. | `The server does not speak TLS on this connection.` |
| `ConnectionLostError` | The connection ended before it was safe. | `The connection ended before TLS was ready.` |
| `TimeoutError` | It took longer than its limit. | `TLS was not ready within 5000 milliseconds.` |
| `ConnectionBusyError` | Another task sends or receives on the connection. | `Another task sends or receives on this connection, so TLS cannot start.` |

[Back to Error handling](#error-handling)

#### PostgreSQL errors

Each function gives one of these unions:

| Union | What it is |
|---|---|
| `PostgreSqlExecuteError` | What can happen in [execute](#execute-postgresqlconnection). |
| `PostgreSqlQueryError` | What can happen in [query](#query-postgresqlconnection): the same, or a `SqlRowError`. |
| `PostgreSqlTransactionError` | What can happen in a [transaction](#transactions): the same as in a query, or a `SqlTransactionEndedError`. |

They are made of these errors:

| Error | When | Message, like |
|---|---|---|
| `UrlSchemeError` | The URL does not start with `postgresql://`, or it has a path or a query. | `A PostgreSqlConnection takes a URL that starts with postgresql://, and this one starts with tcp://.` |
| `HostNotFoundError`, `ConnectionRefusedError` | It could not connect: see [Tcp errors](#tcp-errors). | `The host was not found.` |
| `CertificateError`, `TlsProtocolError` | The connection could not be made safe: see [TLS errors](#tls-errors). | `The database does not accept TLS, and this connection asks for it.` |
| `InvalidResponseError` | What answers is not a PostgreSQL server. | `What answers there is not a PostgreSQL server, or it does not keep to its protocol.` |
| `SqlLoginError` | The server did not accept the program: the user, the password or the database is wrong, it checks the password in an older way, or it has no room left. | `password authentication failed for user "librarian"` |
| `SqlUniqueError` | A row with the same key is already there. `constraint` is the name of the rule in the database, like `books_title_key`. | `duplicate key value violates unique constraint "books_title_key"` |
| `SqlQueryError` | The server refused the query. `code` is [the one of PostgreSQL](https://www.postgresql.org/docs/current/errcodes-appendix.html), like `23503`. | `relation "bookz" does not exist` |
| `SqlRowError` | The rows do not fit their type. | `The column price is of the type numeric, which cannot be read into the type Float.` |
| `SqlTransactionEndedError` | The transaction already ended, so this did not run, or was not committed. | `An error or a cancelled query already ended the transaction, so nothing more runs in it.` |
| `ConnectionLostError` | The connection was lost before the answer. | `The connection was lost: the database ended it.` |
| `TimeoutError` | It took longer than `within`. | `The query did not end within 5000 milliseconds, so it was cancelled.` |

`SqlUniqueError` is apart from the others because it is common, and a program often has something to do about it:

```typescript
from vex import Boolean
from vex import CertificateError
from vex import ConnectionLostError
from vex import ConnectionRefusedError
from vex import HostNotFoundError
from vex import InvalidResponseError
from vex import PostgreSqlExecuteError
from vex import SqlLoginError
from vex import SqlQueryError
from vex import SqlUniqueError
from vex import String
from vex import TimeoutError
from vex import TlsProtocolError
from vex import UrlSchemeError

type Refusal {
  error: PostgreSqlExecuteError
}

function (refusal: Refusal) for_people(): String {
  variable later: String = "The book was not added. Try again later."
  variable error: PostgreSqlExecuteError = refusal.error

  return match error {
    SqlUniqueError -> match error.constraint.equals(value = "books_title_key") {
      Boolean.True -> "This book is already there."
      Boolean.False -> "Something like it is already there."
    }
    ConnectionLostError -> "The book may have been added. Look at the list first."
    TimeoutError -> "The book may have been added. Look at the list first."
    UrlSchemeError -> later
    HostNotFoundError -> later
    ConnectionRefusedError -> later
    CertificateError -> later
    TlsProtocolError -> later
    InvalidResponseError -> later
    SqlLoginError -> later
    SqlQueryError -> later
  }
}
```

The messages are those of the server, without its details: PostgreSQL writes values there, like an email address, and a message often ends in a log. A few messages show a value themselves, like `invalid input syntax for type integer: "abc"`.

[Back to Error handling](#error-handling)

#### SQLite errors

[create](#create-sqlite) and [open](#open-sqlite) give a `SqliteOpenError`. It is the same for both, so a program that creates the file when `open` does not find it gives a single type of error:

| Error | When |
|---|---|
| `FileAlreadyExistsError` | From `create`: a file already has this name. |
| `FileNotFoundError` | From `open`: no file has this name. |
| `NotADatabaseError` | From `open`: the file holds something else. |
| `ParentDirectoryNotFoundError`, `NotAFileError`, `AccessDeniedError`, `DiskFullError`, `UnknownFileSystemError` | See [File and folder errors](#file-and-folder-errors). |

Each function gives one of these unions:

| Union | What it is |
|---|---|
| `SqliteOpenError` | What can happen in [create](#create-sqlite) and [open](#open-sqlite). |
| `SqliteExecuteError` | What can happen in [execute](#execute-sqlite). |
| `SqliteQueryError` | What can happen in [query](#query-sqlite): the same, or a `SqlRowError`. |
| `SqliteTransactionError` | What can happen in a [transaction](#transactions-in-sqlite): the same as in a query, or a `SqlTransactionEndedError`. |

The last three are made of these errors:

| Error | When | Message, like |
|---|---|---|
| `SqlUniqueError` | A row with the same key is already there. SQLite does not name the rule, so `constraint` holds its columns, like `books.isbn`. | `UNIQUE constraint failed: books.isbn` |
| `SqlQueryError` | SQLite refused the query. `code` is [its number in SQLite](https://www.sqlite.org/rescode.html), like `787` for a foreign key. | `no such table: bookz` |
| `SqlRowError` | The rows do not fit their type. | `The column pages holds a text in a row, which cannot be read into the type Integer.` |
| `SqlTransactionEndedError` | The transaction already ended, so this did not run, or was not committed. | `The transaction is over, so nothing more runs in it.` |
| `SqliteBusyError` | Another program, or another `Sqlite` of this one, used the file for all of `within`. | `Another program, or another Sqlite of this one, used the file for 5000 milliseconds, so this query did not run.` |
| `DiskFullError` | There is no room left for the change, which is undone. | `The disk is full.` |
| `TimeoutError` | It took longer than `within`, and nothing was changed. | `The change did not end within 5000 milliseconds, so it was cancelled, and nothing was changed.` |

[Back to Error handling](#error-handling)

[Back to Documentation](#documentation)

### Modules and imports

A larger program is split into files: the program, and its modules. Each file of a module holds one thing, a type, an enumerable, a union or a contract, with its functions, and is named after it. Here is the [places](examples/places) example:

<!-- skip -->
```text
places/
├── main.vex                    the program
├── geography/
│   ├── Longitude.vex           a type, with its functions
│   ├── Longitude_test.vex      its tests
│   └── OutOfBoundError.vex     an error
└── place/
    ├── Place.vex               a type, with its functions
    └── PlaceError.vex          a union
```

**A module is a folder.** `from geography import Longitude` is the file `geography/Longitude.vex`, from the folder of the program.

- **A file in a folder starts with `module`** and the name of this folder, like `module geography`. When they differ, it does not compile.
- **There is one level of folders.** A module cannot be in the folder of another one, so its name never has a dot. All the modules of a project are side by side.
- **A program next to these folders has no `module` line.** A program in a folder, like a [test](#testing), has both lines.
- **A module is always in a folder**, even in a program of two files. Next to the program, there are only other programs.
- **`vex` is the only name that a folder cannot have** there, since the built-ins come from it.

<!-- skip -->
```typescript
// geography/OutOfBoundError.vex
module geography

from vex import Error
from vex import Float
from vex import String

type OutOfBoundError implements Error {
  value: Float
}

function (error: OutOfBoundError) message(): String {
  return "Longitude must be between -180 and 180 (${error.value} provided)."
}
```

Another file imports it by its name, even one of the same folder:

<!-- skip -->
```typescript
// place/PlaceError.vex
module place

from vex import OutputError

from geography import OutOfBoundError

union PlaceError {
  OutOfBoundError
  OutputError
}
```

> [!NOTE]
> The compiler refuses an import that is never used, so the top of a file is always the exact list of what it depends on.

Your own functions on a built-in type, like `String`, go in a file named after it, like `text/String.vex`, which holds only them. A file that uses them imports it from this folder, `from text import String`, instead of from `vex`.

[Back to Documentation](#documentation)

#### Two types with the same name

Two folders can each have a `Server`. To use both in one file, give another name to one of them, with `as`:

<!-- skip -->
```typescript
from web import Server
from mcp import Server as McpServer

variable web: Server = Server(port = 8080)
variable tools: McpServer = McpServer.start()
```

- **The new name is only for this file**, and it is the only one that the type has there. The errors of this file use it too.
- **It works everywhere the name is written**: in types like `List<McpServer>`, in calls, and in the arms of a `match`.
- **Two imports with the same name do not compile**: the message proposes `as`.
- **Any import can have another name**, even when nothing has the same one.
- **What your program prints does not change.** The error of a wrong JSON still says `Server`.

A built-in can have another name too:

```typescript
from vex import Integer
from vex import Random as VexRandom
from vex import Result

variable face: Integer = match VexRandom.integer(minimum = 1, maximum = 6) {
  Result.Ok(value: Integer) -> value
  Result.Error -> 1
}
```

There are two limits:

- **Nothing you declare can have the name of a built-in**, like `Url` or `Random`, even when you never import it. `Url` is then the same thing in every program.
- **The functions added to a built-in type keep its name.** `from text import String` gives the built-in `String`, with your functions.

[Back to Modules and imports](#modules-and-imports)

### Documenting your code

`doc` says what something is, for whoever uses it. It is a text on one line, written just after what it describes:

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

type Book doc "What the library lends." {
  title: String json "bookTitle" doc "The title on its cover."
  pages: Integer = 100 doc "Without the cover."
}

function (book: Book) pages_left(
  read: Integer doc "The page where the reader stopped."
): Result<Integer, OverflowError> doc "How many pages are still to read." {
  return book.pages.minus(value = read)
}
```

It works the same way for [enumerables](#enumerables), [unions](#unions) and [contracts](#contracts):

```typescript
from vex import String

enumerable Shelf doc "Where a book is kept." {
  Front doc "Next to the door."
  Back
}

contract Printable doc "What can be printed." {
  label(): String doc "One line, for a label."
}
```

- **It always comes last**: after the type, the [default value](#default-values), and the other annotations, which are `json`, `sql` and `form`. When there is a `{`, it comes just before.
- **It is never required**, and changes nothing in your program.
- **It is a text as it is**, without `${...}`, and not an empty one. It cannot hold a `"`.
- **A function can say something else than its contract.** A `doc` is not a part of the type.
- **The parameters in the type of a function can have one**: `allows: function (age: Integer doc "In years."): Boolean`.
- **Three things have none.** The receiver of a function has the one of its type. A function without a name has the one of the parameter or of the field that holds it. For a variable, a [comment](#comments) above it is enough.

Editors show it when the mouse is over a name: see [Hover](#hover). It is shown as you wrote it: a `*` stays a `*`.

[Back to Documentation](#documentation)

### Testing

Tests live next to the code they check, in a file ending with `_test.vex`, like `Longitude_test.vex`. A test file is a program that lists tests with `Test(name =, run =)`, and runs them with `Test.run(tests =)`.

Inside a test, `Assert` checks values: `Assert.true(value =)`, `Assert.false(value =)`, `Assert.equal(actual =, expected =)` and `Assert.fail(message =)`. A failed check gives an `AssertionError`.

A test's function returns the errors it can fail with: `Result<Nothing, AssertionError>` when it only asserts, or a [union](#unions) of errors when it also uses `try` on something else that can fail.

<!-- skip -->
```typescript
// geography/Longitude_test.vex
platform console
module geography

from vex import Assert
from vex import AssertionError
from vex import Nothing
from vex import Result
from vex import Test
from geography import Longitude

return await Test.run(tests = [
  Test(name = "keeps a valid longitude", run = function (): Result<Nothing, AssertionError> {
    variable paris: Longitude = Longitude(value = 2.3522)
    try Assert.equal(actual = paris.value, expected = 2.3522)
    return Result.Ok
  }),
  Test(name = "is east of Greenwich", run = function (): Result<Nothing, AssertionError> {
    variable paris: Longitude = Longitude(value = 2.3522)
    try Assert.true(value = paris.is_east())
    return Result.Ok
  })
])
```

A test file is compiled and run like any program:

```bash
vexc geography/Longitude_test.vex
./geography/Longitude_test
```

It prints each result, and exits with `0` when every test passed, `1` otherwise.

```text
✓ keeps a valid longitude
✓ is east of Greenwich
2 passed, 0 failed
```

[Back to Documentation](#documentation)

### Where values live

You never allocate or free memory yourself: the compiler chooses where each value lives, by its type. Knowing how it chooses helps when a program must be fast, or use little memory. This is for compiled programs: with [`vexc --run`](#run-a-program), values are managed by the interpreter.

These values take no memory of their own. They are held in the variable, the field or the list item they are given to:

- `Integer`, `Float`, `Decimal`, `Boolean`, `Duration`, `FileSize`, and the types of [dates and times](#dates-and-times);
- [enumerables](#enumerables);
- your own [types](#custom-types), which are their fields side by side, and a [Result](#errors-result). A text or a list in a field still has its own block;
- texts written in the code, which are part of the program itself.

These ones take a block of memory, asked for while the program runs:

- a text made by the program, like `"${name} is ${age}"`;
- the items of a [List](#list), in one block, side by side, and [Bytes](#bytes) too. A [Map](#map) and a [Set](#set) keep theirs in a few blocks;
- each `Maybe.Some`, even for an `Integer`;
- each value given as a [union](#unions) or as a [contract](#contracts), since it can be of several types;
- each [Secret](#secret), even for an `Integer`: it is filled with zeros after its last use;
- the fields of a [custom error](#custom-errors);
- each call of an async function, until its result is read;
- an anonymous function kept in a variable or a field. Given directly to a function like `map`, it takes none.

```typescript
from vex import Integer
from vex import List
from vex import Maybe

type Point {
  x: Integer
  y: Integer
}

// No block: the variable holds the two numbers.
variable origin: Point = Point(x = 0, y = 0)

// One block, holding the two points side by side.
variable path: List<Point> = [origin, Point(x = 3, y = 4)]

// One block for the Maybe.Some, freed once it was read.
variable start: Integer = match path.first() {
  Maybe.Some(point: Point) -> point.x
  Maybe.None -> 0
}
```

Each block counts what uses it, and is freed after the last statement using it. Since values never change, two variables can share the same block safely. There is no garbage collector, so a program never pauses to look for unused values.

> [!TIP]
> To go through a large list, use its functions, like [aggregate](#aggregate-list), rather than [get](#get-list) in a loop: `get` gives a `Maybe`, so each item read takes a block, while `aggregate` takes none to read them. A `Maybe` without a block of its own is planned: see the [Roadmap](#roadmap).

You cannot choose where a value lives: there is no list of a fixed size kept out of these blocks, and no way to refuse them in a part of the program. When every byte must be under your control, like in a device with very little memory, a language made for it, like Zig or Odin, is a better choice.

When the system has no memory left to give, the program stops: it writes `vex: out of memory` on its error output, and ends with the exit code `134`. This is not an error you can `match`, since almost any statement could then fail. What the program wrote before stays, and what it held in memory is not saved on the disk.

- Some systems, like most Linux ones, promise more memory than they have. When they run out, they may kill the program themselves, and it writes nothing.
- With [`vexc --run`](#run-a-program), it is the same message and exit code. When the interpreter has no memory for its own work, the message is its own instead, and starts with `Fatal error`.

[Back to Documentation](#documentation)

### Examples

- [A shopping receipt](#a-shopping-receipt)
- [Reading a number](#reading-a-number)
- [Printing shapes](#printing-shapes)
- [A Hello World HTTP server](#a-hello-world-http-server)
- [A live chat](#a-live-chat)

#### A shopping receipt

Prints the items of a basket and their total. Adding prices can overflow, and printing can fail, so the program handles both.

```typescript
platform console

from vex import Float
from vex import List
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import OverflowError
from vex import Result
from vex import String

type Item {
  name: String
  price: Float
}

type Receipt {
  items: List<Item>
}

union ReceiptError {
  OutputError
  OverflowError
}

async function (receipt: Receipt) print(): Result<Nothing, ReceiptError> {
  variable names: String = receipt.items.map(with = function (item: Item): String {
    return item.name
  }).join(separator = ", ")

  variable prices: List<Float> = receipt.items.map(with = function (item: Item): Float {
    return item.price
  })

  variable total: Float = try prices.sum()

  try await Output.log(message = "${names}: ${total} €")

  return Result.Ok
}

variable receipt: Receipt = Receipt(items = [
  Item(name = "bread", price = 2.5),
  Item(name = "tea", price = 4.75)
])

return match await receipt.print() {
  Result.Ok -> 0
  Result.Error -> 1
}
```

```text
bread, tea: 7.25 €
```

[Back to Examples](#examples)

#### Reading a number

Reads a quantity typed as text, and explains the problem when it is not a number.

```typescript
platform console

from vex import ConversionError
from vex import Integer
from vex import Output
from vex import Result
from vex import String

variable typed: String = "12"

variable message: String = match typed.to_integer() {
  Result.Ok(quantity: Integer) -> "You ordered ${quantity} items."
  Result.Error(error: ConversionError) -> error.message()
}

return match await Output.log(message = message) {
  Result.Ok -> 0
  Result.Error -> 1
}
```

[Back to Examples](#examples)

#### Printing shapes

Prints squares and rectangles with the same function, thanks to a [contract](#contracts): `print` takes any `Shape`.

```typescript
platform console

from vex import Integer
from vex import List
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import OverflowError
from vex import Result
from vex import String

// A Shape is any type that has these two functions.
contract Shape {
  name(): String
  area(): Result<Integer, OverflowError>
}

type Square implements Shape {
  side: Integer
}

function (square: Square) name(): String {
  return "square"
}

function (square: Square) area(): Result<Integer, OverflowError> {
  return square.side.multiplied_by(value = square.side)
}

type Rectangle implements Shape {
  width: Integer
  height: Integer
}

function (rectangle: Rectangle) name(): String {
  return "rectangle"
}

function (rectangle: Rectangle) area(): Result<Integer, OverflowError> {
  return rectangle.width.multiplied_by(value = rectangle.height)
}

union PrintError {
  OutputError
  OverflowError
}

type Printer {
  prefix: String
}

// Any shape can be printed: area() runs the function of the shape's own type.
async function (printer: Printer) print(shape: Shape): Result<Nothing, PrintError> {
  variable name: String = shape.name()
  variable area: Integer = try shape.area()

  try await Output.log(message = "${printer.prefix}The ${name} has an area of ${area}.")

  return Result.Ok
}

variable printer: Printer = Printer(prefix = "- ")

// A list of shapes can hold squares and rectangles.
variable shapes: List<Shape> = [Square(side = 3), Rectangle(width = 2, height = 5)]
variable names: String = shapes.map(with = function (shape: Shape): String { return shape.name() }).join(separator = " and ")

return match await Output.log(message = "Shapes: ${names}.") {
  Result.Error -> 1
  Result.Ok -> match await printer.print(shape = Square(side = 3)) {
    Result.Error -> 1
    Result.Ok -> match await printer.print(shape = Rectangle(width = 2, height = 5)) {
      Result.Error -> 1
      Result.Ok -> 0
    }
  }
}
```

[Back to Examples](#examples)

#### A Hello World HTTP server

This examples shows a simple server that answers all request/path with the same "hello world" message.

```typescript
platform console

from vex import HttpRequest
from vex import HttpResponse
from vex import HttpServer
from vex import HttpStatus
from vex import Nothing
from vex import Port
from vex import Result
from vex import ServeError
from vex import Stop

variable server: HttpServer = HttpServer(port = Port(value = 80), origins = ["http://localhost".to_url()])

variable served: Result<Nothing, ServeError> = await server.serve(until = Stop.on_signal(), handler = async function (request: HttpRequest): HttpResponse {
  return HttpResponse.html(content = "<h1>Hello world</h1>", status = HttpStatus.Ok)
})

return match served {
  Result.Ok -> 0
  Result.Error -> 1
}
```

[Back to Examples](#examples)

#### A live chat

This example shows how to create a super simple real time public chat room, with a [WebSocketRoom](#rooms). Each time you browse [http://localhost](http://localhost), this represents a new participant.

Any participant is asked their name to join the room. Every other participant that already joined the room will see a message showing who joined the room. Any participant will see who left the room (when the client's tab is closed).

```typescript
platform console

from vex import Boolean
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpServer
from vex import HttpStatus
from vex import List
from vex import Maybe
from vex import Nothing
from vex import Output
from vex import Port
from vex import Result
from vex import ServeError
from vex import Stop
from vex import String
from vex import UrlPath
from vex import WebSocket
from vex import WebSocketClose
from vex import WebSocketError
from vex import WebSocketRoom

variable server: HttpServer = HttpServer(
  port = Port(value = 80),
  origins = ["http://localhost".to_url()],
  max_connections = 10000,
  max_body_size = FileSize(value = 2, unit = FileSizeUnit.MegaBytes),
  header_timeout = Duration(value = 10, unit = DurationUnit.Seconds),
  stop_timeout = Duration(value = 5, unit = DurationUnit.Seconds)
)

variable general_room: WebSocketRoom = WebSocketRoom(capacity = 64)

variable served: Result<Nothing, ServeError> = await server.serve(
  until = Stop.on_signal(),
  handler = async function (request: HttpRequest): HttpResponse {
    return match request.path().equals(value = UrlPath(segments = ["chat"])) {
      Boolean.True -> {
        variable name: String = match request.query().get(key = "name") {
          Maybe.Some(value: String) -> value
          Maybe.None -> "Unknown"
        }

        yield HttpResponse.websocket(
          max_message_size = FileSize(value = 4, unit = FileSizeUnit.KiloBytes),
          ping_every = Duration(value = 30, unit = DurationUnit.Seconds),
          handler = async function (socket: WebSocket): WebSocketClose {
            await general_room.broadcast(text = "${name}: joined.", except = List<WebSocket>())

            return match await general_room.join(
              socket = socket,
              on_message = async function (text: String): Maybe<WebSocketClose> {
                await general_room.broadcast(text = "${name}: ${text}", except = List<WebSocket>())

                return Maybe.None
              }
            ) {
              Result.Ok(value: WebSocketClose) -> value
              Result.Error(value: WebSocketError) -> {
                variable error: String = value.message()

                await general_room.broadcast(
                  text = "${name} left the chat (reason: ${error}).",
                  except = List<WebSocket>()
                )

                yield WebSocketClose(code = 4000, reason = value.message())
              }
            }
          }
        )
      }
      Boolean.False -> HttpResponse.html(
        status = HttpStatus.Ok,
        content = """
            <!DOCTYPE html>
            <meta charset="utf-8" />
            <title>Vex chat</title>
            <head>
              <meta charset="UTF-8" />
              <meta name="viewport" content="width=device-width, initial-scale=1.0" />
              <title>Vex - Real Time Chat</title>
            </head>
            <body>
              <ul id="lines"></ul>
              <form id="form">
                <input id="text" placeholder="Your name" autocomplete="off" maxlength="500" required autofocus>
                <button>Send</button>
              </form>
            </body>
            <script>
              const text = document.getElementById("text")
              let socket = null

              const show = line => {
                const item = document.createElement("li")
                item.textContent = line
                document.getElementById("lines").append(item)
              }

              const join = name => {
                socket = new WebSocket("ws://" + location.host + "/chat?name=" + encodeURIComponent(name))
                socket.onopen = () => text.placeholder = "Your message"
                socket.onmessage = event => show(event.data)

                socket.onclose = event => {
                  show(event.reason || "Disconnected.")
                  text.placeholder = "Your name"
                  socket = null
                }
              }

              // The first text is a name, the next ones are messages.
              document.getElementById("form").onsubmit = event => {
                event.preventDefault()
                if (socket === null) {
                  join(text.value)
                }
                else if (socket.readyState === WebSocket.OPEN) {
                  socket.send(text.value)
                }

                text.value = ""
              }
            </script>
          """
      )
    }
  }
)

return match served {
  Result.Ok -> 0
  Result.Error(value: ServeError) -> match await Output.log(message = value.message()) {
    Result.Ok
    Result.Error -> 1
  }
}
```

Save it as `main.vex` (it is also in [examples/real-time-chat/main.vex](examples/real-time-chat/main.vex)), run it, then open http://localhost in two tabs, and join as ada, then as bob:

<!-- skip -->
```bash
vexc --run main.vex
```

Once bob wrote a message and closed his tab, ada sees:

```text
bob: joined.
bob: hi ada ✨
bob left the chat (reason: The other side closed the WebSocket with the code 1001.).
```

With Docker Compose, publish the port: `docker compose run --rm --service-ports ocaml --run examples/real-time-chat/main.vex`.

To put it on another address or port, also change `origins`, which names the site whose pages may connect: `"http://localhost:8080".to_url()` for the port 8080. On Linux, the port 80 may need administrator rights. Behind a proxy doing HTTPS, also change `ws://` to `wss://` in the page.

[Back to Examples](#examples)

[Back to Documentation](#documentation)

### API

The functions of every built-in type.

- [Boolean](#boolean)
- [Integer](#integer)
- [Float](#float)
- [Decimal](#decimal)
- [Rounding](#rounding)
- [String](#string)
- [Symbol](#symbol)
- [Bytes](#bytes)
- [IntegerFormat](#integerformat)
- [ByteOrder](#byteorder)
- [Base64Format](#base64format)
- [List](#list)
- [Map](#map)
- [Entry](#entry)
- [Set](#set)
- [Maybe](#maybe)
- [Result](#result)
- [Error](#error)
- [Secret](#secret)
- [Random](#random)
- [Duration](#duration)
- [DurationUnit](#durationunit)
- [Clock](#clock)
- [Stopwatch](#stopwatch)
- [Instant](#instant)
- [DateTime](#datetime)
- [Date](#date)
- [Time](#time)
- [Period](#period)
- [PeriodUnit](#periodunit)
- [Month](#month)
- [Weekday](#weekday)
- [Timezone](#timezone)
- [Task](#task)
- [Channel](#channel)
- [Sender](#sender)
- [Path](#path)
- [File](#file)
- [Directory](#directory)
- [FileSize](#filesize)
- [FileSizeUnit](#filesizeunit)
- [LineReader](#linereader)
- [Line](#line)
- [FileWriter](#filewriter)
- [Output](#output)
- [Input](#input)
- [InputReader](#inputreader)
- [InputLine](#inputline)
- [HttpServer](#httpserver)
- [HttpRequest](#httprequest)
- [HttpResponse](#httpresponse)
- [HttpMethod](#httpmethod)
- [HttpStatus](#httpstatus)
- [HttpHeader](#httpheader)
- [FormFile](#formfile)
- [WebSocket](#websocket)
- [WebSocketMessage](#websocketmessage)
- [WebSocketText](#websockettext)
- [WebSocketBytes](#websocketbytes)
- [WebSocketClose](#websocketclose)
- [WebSocketRequest](#websocketrequest)
- [WebSocketRoom](#websocketroom)
- [Stop](#stop)
- [Tls](#tls-1)
- [Port](#port)
- [Url](#url)
- [UrlPath](#urlpath)
- [UrlScheme](#urlscheme)
- [Domain](#domain)
- [Tcp](#tcp-1)
- [TcpConnection](#tcpconnection)
- [JSON](#json)
- [SqlTable](#sqltable)
- [SqlColumn](#sqlcolumn)
- [SqlCondition](#sqlcondition)
- [SqlFilter](#sqlfilter)
- [SqlOrder](#sqlorder)
- [SqlLimit](#sqllimit)
- [SqlUpdate](#sqlupdate)
- [SqlQuery](#sqlquery)
- [SqlChange](#sqlchange)
- [SqlDirection](#sqldirection)
- [SqlValue](#sqlvalue)
- [PostgreSqlConnection](#postgresqlconnection)
- [PostgreSqlTransaction](#postgresqltransaction)
- [Sqlite](#sqlite-1)
- [SqliteTransaction](#sqlitetransaction)
- [SqlTransactionOutcome](#sqltransactionoutcome)
- [SqlCommit](#sqlcommit)
- [SqlRollback](#sqlrollback)
- [Test](#test)
- [Assert](#assert)

Each function is shown with its signature: the value it is called on comes first, in parentheses, then the function's name, its parameters, and the type it gives back. In `List<T>`, `T` stands for the type of the items.

<!-- skip -->
```typescript
function (number: Integer) plus(value: Integer): Result<Integer, OverflowError>
```

#### Boolean

A Boolean is either `Boolean.True` or `Boolean.False`. See [Conditions](#conditions).

- [not (Boolean)](#not-boolean)
- [and (Boolean)](#and-boolean)
- [or (Boolean)](#or-boolean)
- [equals (Boolean)](#equals-boolean)
- [to_string (Boolean)](#to_string-boolean)

##### not (Boolean)

Gives the opposite value.

<!-- skip -->
```typescript
function (boolean: Boolean) not(): Boolean
```

```typescript
from vex import Boolean

variable is_banned: Boolean = Boolean.False

// Boolean.True
variable is_allowed: Boolean = is_banned.not()
```

[Back to Boolean](#boolean)

##### and (Boolean)

Gives `Boolean.True` when both values are true.

<!-- skip -->
```typescript
function (boolean: Boolean) and(value: Boolean): Boolean
```

```typescript
from vex import Boolean

variable is_adult: Boolean = Boolean.True
variable has_card: Boolean = Boolean.False

// Boolean.False
variable can_borrow: Boolean = is_adult.and(value = has_card)
```

[Back to Boolean](#boolean)

##### or (Boolean)

Gives `Boolean.True` when at least one of the values is true.

<!-- skip -->
```typescript
function (boolean: Boolean) or(value: Boolean): Boolean
```

```typescript
from vex import Boolean

variable is_admin: Boolean = Boolean.False
variable is_author: Boolean = Boolean.True

// Boolean.True
variable can_edit: Boolean = is_admin.or(value = is_author)
```

[Back to Boolean](#boolean)

##### equals (Boolean)

Gives `Boolean.True` when both values are the same.

<!-- skip -->
```typescript
function (boolean: Boolean) equals(value: Boolean): Boolean
```

```typescript
from vex import Boolean

variable wants_newsletter: Boolean = Boolean.True
variable subscribed: Boolean = Boolean.False

// Boolean.False
variable up_to_date: Boolean = wants_newsletter.equals(value = subscribed)
```

[Back to Boolean](#boolean)

##### to_string (Boolean)

Gives `"true"` or `"false"`. It is what `${...}` writes for a Boolean.

<!-- skip -->
```typescript
function (boolean: Boolean) to_string(): String
```

```typescript
from vex import Boolean
from vex import String

variable is_paid: Boolean = Boolean.True

// "true"
variable text: String = is_paid.to_string()
```

[Back to Boolean](#boolean)

[Back to API](#api)

#### Integer

An Integer is a whole number. Arithmetic can fail: a result too large for an Integer is an `OverflowError`, and dividing by zero is a `DivisionByZeroError`. So these functions return a [Result](#result).

- [plus (Integer)](#plus-integer)
- [minus (Integer)](#minus-integer)
- [multiplied_by (Integer)](#multiplied_by-integer)
- [divided_by (Integer)](#divided_by-integer)
- [remainder (Integer)](#remainder-integer)
- [equals (Integer)](#equals-integer)
- [is_less_than (Integer)](#is_less_than-integer)
- [is_greater_than (Integer)](#is_greater_than-integer)
- [is_between (Integer)](#is_between-integer)
- [to_string (Integer)](#to_string-integer)
- [to_float (Integer)](#to_float-integer)
- [to_decimal (Integer)](#to_decimal-integer)
- [to_bytes (Integer)](#to_bytes-integer)

##### plus (Integer)

Adds a number.

<!-- skip -->
```typescript
function (number: Integer) plus(value: Integer): Result<Integer, OverflowError>
```

```typescript
from vex import Integer
from vex import Result

variable age: Integer = 25

// 35
variable age_in_ten_years: Integer = match age.plus(value = 10) {
  Result.Ok(older: Integer) -> older
  Result.Error -> age
}
```

[Back to Integer](#integer)

##### minus (Integer)

Subtracts a number.

<!-- skip -->
```typescript
function (number: Integer) minus(value: Integer): Result<Integer, OverflowError>
```

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result

variable stock: Integer = 12

// Result.Ok(value = 9)
variable left: Result<Integer, OverflowError> = stock.minus(value = 3)
```

[Back to Integer](#integer)

##### multiplied_by (Integer)

Multiplies by a number.

<!-- skip -->
```typescript
function (number: Integer) multiplied_by(value: Integer): Result<Integer, OverflowError>
```

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result

variable delay: Integer = 5

// Result.Ok(value = 10)
variable next_delay: Result<Integer, OverflowError> = delay.multiplied_by(value = 2)
```

[Back to Integer](#integer)

##### divided_by (Integer)

Divides by a number, and rounds toward zero: `7` divided by `2` is `3`. It fails with a `DivisionError`, which is either a `DivisionByZeroError` or an `OverflowError`.

<!-- skip -->
```typescript
function (number: Integer) divided_by(value: Integer): Result<Integer, DivisionError>
```

```typescript
from vex import DivisionError
from vex import Integer
from vex import Result

variable minutes: Integer = 135

// Result.Ok(value = 2)
variable hours: Result<Integer, DivisionError> = minutes.divided_by(value = 60)
```

[Back to Integer](#integer)

##### remainder (Integer)

What is left after dividing, with the sign of the divided number.

<!-- skip -->
```typescript
function (number: Integer) remainder(value: Integer): Result<Integer, DivisionByZeroError>
```

```typescript
from vex import DivisionByZeroError
from vex import Integer
from vex import Result

variable minutes: Integer = 135

// Result.Ok(value = 15)
variable minutes_left: Result<Integer, DivisionByZeroError> = minutes.remainder(value = 60)
```

[Back to Integer](#integer)

##### equals (Integer)

Gives `Boolean.True` when both numbers are the same.

<!-- skip -->
```typescript
function (number: Integer) equals(value: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable answer: Integer = 42

// Boolean.True
variable is_right: Boolean = answer.equals(value = 42)
```

[Back to Integer](#integer)

##### is_less_than (Integer)

Gives `Boolean.True` when the number is smaller than the other.

<!-- skip -->
```typescript
function (number: Integer) is_less_than(value: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable age: Integer = 16

// Boolean.True
variable is_minor: Boolean = age.is_less_than(value = 18)
```

[Back to Integer](#integer)

##### is_greater_than (Integer)

Gives `Boolean.True` when the number is larger than the other.

<!-- skip -->
```typescript
function (number: Integer) is_greater_than(value: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable cart_total: Integer = 120

// Boolean.True
variable free_shipping: Boolean = cart_total.is_greater_than(value = 100)
```

[Back to Integer](#integer)

##### is_between (Integer)

Gives `Boolean.True` when the number is between the minimum and the maximum, both included.

<!-- skip -->
```typescript
function (number: Integer) is_between(minimum: Integer, maximum: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable rating: Integer = 5

// Boolean.True
variable is_valid: Boolean = rating.is_between(minimum = 1, maximum = 5)
```

[Back to Integer](#integer)

##### to_string (Integer)

Gives the number as a text.

<!-- skip -->
```typescript
function (number: Integer) to_string(): String
```

```typescript
from vex import Integer
from vex import String

variable year: Integer = 2026

// "2026"
variable text: String = year.to_string()
```

[Back to Integer](#integer)

##### to_float (Integer)

Gives the number as a Float. It is exact up to 2⁵³, about 9 million billion.

<!-- skip -->
```typescript
function (number: Integer) to_float(): Float
```

```typescript
from vex import Float
from vex import Integer

variable quantity: Integer = 3

// 3.0
variable amount: Float = quantity.to_float()
```

[Back to Integer](#integer)

##### to_decimal (Integer)

Gives the number as a [Decimal](#decimal), always exactly, with no digit after the dot.

<!-- skip -->
```typescript
function (number: Integer) to_decimal(): Decimal
```

```typescript
from vex import Decimal
from vex import Integer

variable quantity: Integer = 3

// 3
variable amount: Decimal = quantity.to_decimal()
```

[Back to Integer](#integer)

##### to_bytes (Integer)

Writes the number on 2, 4 or 8 bytes, as an [IntegerFormat](#integerformat) and a [ByteOrder](#byteorder) say. It fails with a `ConversionError` when the number does not fit, like 70,000 on 2 bytes, or -1 in an unsigned format. [integer_at](#integer_at-bytes) reads it again.

<!-- skip -->
```typescript
function (number: Integer) to_bytes(format: IntegerFormat, order: ByteOrder): Result<Bytes, ConversionError>
```

```typescript
from vex import ByteOrder
from vex import Bytes
from vex import ConversionError
from vex import Integer
from vex import IntegerFormat
from vex import Result

variable length: Integer = 256

// Result.Ok(value = Bytes(value = [0, 0, 1, 0]))
variable written: Result<Bytes, ConversionError> = length.to_bytes(format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)
```

For one byte, use [Bytes.from_integers](#from_integers-bytes).

[Back to Integer](#integer)

[Back to API](#api)

#### Float

A Float is always a real number: a result too large to fit, or a division by zero, is an error, never "infinity". So arithmetic returns a [Result](#result), like for Integers.

- [plus (Float)](#plus-float)
- [minus (Float)](#minus-float)
- [multiplied_by (Float)](#multiplied_by-float)
- [divided_by (Float)](#divided_by-float)
- [equals (Float)](#equals-float)
- [is_less_than (Float)](#is_less_than-float)
- [is_greater_than (Float)](#is_greater_than-float)
- [is_between (Float)](#is_between-float)
- [round (Float)](#round-float)
- [floor (Float)](#floor-float)
- [ceil (Float)](#ceil-float)
- [to_string (Float)](#to_string-float)
- [to_decimal (Float)](#to_decimal-float)

##### plus (Float)

Adds a number.

<!-- skip -->
```typescript
function (number: Float) plus(value: Float): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import Result

variable price: Float = 9.5

// 11.5
variable with_shipping: Float = match price.plus(value = 2.0) {
  Result.Ok(total: Float) -> total
  Result.Error -> price
}
```

[Back to Float](#float)

##### minus (Float)

Subtracts a number.

<!-- skip -->
```typescript
function (number: Float) minus(value: Float): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import OverflowError
from vex import Result

variable balance: Float = 100.0

// Result.Ok(value = 75.5)
variable after_payment: Result<Float, OverflowError> = balance.minus(value = 24.5)
```

[Back to Float](#float)

##### multiplied_by (Float)

Multiplies by a number.

<!-- skip -->
```typescript
function (number: Float) multiplied_by(value: Float): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import OverflowError
from vex import Result

variable price: Float = 20.0

// Result.Ok(value = 24.0)
variable with_tax: Result<Float, OverflowError> = price.multiplied_by(value = 1.2)
```

[Back to Float](#float)

##### divided_by (Float)

Divides by a number. It fails with a `DivisionError`, which is either a `DivisionByZeroError` or an `OverflowError`.

<!-- skip -->
```typescript
function (number: Float) divided_by(value: Float): Result<Float, DivisionError>
```

```typescript
from vex import DivisionError
from vex import Float
from vex import Result

variable bill: Float = 90.0

// Result.Ok(value = 30.0)
variable share: Result<Float, DivisionError> = bill.divided_by(value = 3.0)
```

[Back to Float](#float)

##### equals (Float)

Gives `Boolean.True` when both numbers are the same.

<!-- skip -->
```typescript
function (number: Float) equals(value: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable temperature: Float = 0.0

// Boolean.True
variable is_freezing_point: Boolean = temperature.equals(value = 0.0)
```

[Back to Float](#float)

##### is_less_than (Float)

Gives `Boolean.True` when the number is smaller than the other.

<!-- skip -->
```typescript
function (number: Float) is_less_than(value: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable grade: Float = 9.5

// Boolean.True
variable failed: Boolean = grade.is_less_than(value = 10.0)
```

[Back to Float](#float)

##### is_greater_than (Float)

Gives `Boolean.True` when the number is larger than the other.

<!-- skip -->
```typescript
function (number: Float) is_greater_than(value: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable temperature: Float = 38.5

// Boolean.True
variable has_fever: Boolean = temperature.is_greater_than(value = 38.0)
```

[Back to Float](#float)

##### is_between (Float)

Gives `Boolean.True` when the number is between the minimum and the maximum, both included.

<!-- skip -->
```typescript
function (number: Float) is_between(minimum: Float, maximum: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable latitude: Float = 48.85

// Boolean.True
variable is_valid: Boolean = latitude.is_between(minimum = -90.0, maximum = 90.0)
```

[Back to Float](#float)

##### round (Float)

Gives the nearest Integer. Halves go away from zero: `2.5` gives `3`, and `-2.5` gives `-3`. A Float too large for an Integer is an `OverflowError`.

<!-- skip -->
```typescript
function (number: Float) round(): Result<Integer, OverflowError>
```

```typescript
from vex import Float
from vex import Integer
from vex import OverflowError
from vex import Result

variable grade: Float = 17.79

// Result.Ok(value = 18)
variable rounded: Result<Integer, OverflowError> = grade.round()
```

[Back to Float](#float)

##### floor (Float)

Gives the nearest Integer below, or equal.

<!-- skip -->
```typescript
function (number: Float) floor(): Result<Integer, OverflowError>
```

```typescript
from vex import Float
from vex import Integer
from vex import OverflowError
from vex import Result

variable age: Float = 17.9

// Result.Ok(value = 17)
variable full_years: Result<Integer, OverflowError> = age.floor()
```

[Back to Float](#float)

##### ceil (Float)

Gives the nearest Integer above, or equal.

<!-- skip -->
```typescript
function (number: Float) ceil(): Result<Integer, OverflowError>
```

```typescript
from vex import Float
from vex import Integer
from vex import OverflowError
from vex import Result

variable boxes_needed: Float = 4.2

// Result.Ok(value = 5)
variable boxes: Result<Integer, OverflowError> = boxes_needed.ceil()
```

[Back to Float](#float)

##### to_string (Float)

Gives the number as a text.

<!-- skip -->
```typescript
function (number: Float) to_string(): String
```

```typescript
from vex import Float
from vex import String

variable price: Float = 9.5

// "9.5"
variable text: String = price.to_string()
```

##### to_decimal (Float)

Gives the number as a [Decimal](#decimal), rounded to `scale` digits after the dot. The Float is read as [to_string](#to_string-float) writes it, with 15 digits: `0.1` gives `0.1`, and not the `0.1000000000000000055` a Float really holds. It fails with an `OverflowError` when the number does not fit in a Decimal.

<!-- skip -->
```typescript
function (number: Float) to_decimal(scale: Integer, rounding: Rounding): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import Float
from vex import OverflowError
from vex import Result
from vex import Rounding

variable ratio: Float = 2.675

// Result.Ok(value = 2.68)
variable rounded: Result<Decimal, OverflowError> = ratio.to_decimal(scale = 2, rounding = Rounding.HalfUp)
```

[Back to Float](#float)

[Back to API](#api)

#### Decimal

A Decimal is an exact number, for money and anything counted in fixed units: `0.1` plus `0.2` is exactly `0.3`, where Floats give `0.30000000000000004`.

It is written `Decimal(value = 2.50)`, with a number written directly in the code. The compiler reads its digits as they are written, so `2.50` keeps its last `0` and reads `"2.50"`. To make a Decimal from a value, use `to_decimal` on an [Integer](#to_decimal-integer), a [String](#to_decimal-string) or a [Float](#to_decimal-float).

```typescript
from vex import Decimal

variable price: Decimal = Decimal(value = 2.50)
variable discount: Decimal = Decimal(value = -0.05)
```

Each Decimal keeps its own number of digits after the dot, its scale: `2.50` has a scale of 2, and `1.2` a scale of 1. Its digits, without the dot, fit in 64 bits, like an [Integer](#integer), and the scale goes from 0 to 18.

- `plus`, `minus` and `multiplied_by` keep every digit: `2.50` times `1.2` is `3.000`. When the result does not fit, it is an `OverflowError`. That is also the case when a multiplication would need more than 18 digits after the dot: round first.
- `divided_by` and `round` always say how many digits to keep, and how to round. Nothing is rounded without being written.
- Decimals are compared by their value: `2.5` equals `2.50`.

How to round is a `Rounding`, a built-in [enumerable](#enumerables):

| Rounding | Rounds | Example |
|---|---|---|
| `Rounding.HalfEven` | To the nearest, and a half to the even digit. Also called banker's rounding, the usual choice for accounting. | `2.5` gives `2`, `3.5` gives `4` |
| `Rounding.HalfUp` | To the nearest, and a half away from zero, as taught at school. | `2.5` gives `3`, `-2.5` gives `-3` |
| `Rounding.Up` | Away from zero. | `2.41` gives `2.5` |
| `Rounding.Down` | Toward zero. | `-2.49` gives `-2.4` |
| `Rounding.Ceiling` | Toward the larger number. | `-2.41` gives `-2.4` |
| `Rounding.Floor` | Toward the smaller number. | `-2.41` gives `-2.5` |

- [plus (Decimal)](#plus-decimal)
- [minus (Decimal)](#minus-decimal)
- [multiplied_by (Decimal)](#multiplied_by-decimal)
- [divided_by (Decimal)](#divided_by-decimal)
- [round (Decimal)](#round-decimal)
- [equals (Decimal)](#equals-decimal)
- [is_less_than (Decimal)](#is_less_than-decimal)
- [is_greater_than (Decimal)](#is_greater_than-decimal)
- [is_between (Decimal)](#is_between-decimal)
- [to_string (Decimal)](#to_string-decimal)
- [to_float (Decimal)](#to_float-decimal)

##### plus (Decimal)

Adds a number. The result keeps the larger scale: `0.1` plus `0.20` is `0.30`.

<!-- skip -->
```typescript
function (number: Decimal) plus(value: Decimal): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import Result

variable price: Decimal = Decimal(value = 0.1)

// 0.30
variable total: Decimal = match price.plus(value = Decimal(value = 0.20)) {
  Result.Ok(sum: Decimal) -> sum
  Result.Error -> price
}
```

[Back to Decimal](#decimal)

##### minus (Decimal)

Subtracts a number. The result keeps the larger scale.

<!-- skip -->
```typescript
function (number: Decimal) minus(value: Decimal): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result

variable balance: Decimal = Decimal(value = 100.00)

// Result.Ok(value = 75.50)
variable after_payment: Result<Decimal, OverflowError> = balance.minus(value = Decimal(value = 24.50))
```

[Back to Decimal](#decimal)

##### multiplied_by (Decimal)

Multiplies by a number, keeping every digit: the result's scale is the sum of both scales. Past 18 digits after the dot, it is an `OverflowError`.

<!-- skip -->
```typescript
function (number: Decimal) multiplied_by(value: Decimal): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result

variable price: Decimal = Decimal(value = 19.90)

// Result.Ok(value = 23.880)
variable with_tax: Result<Decimal, OverflowError> = price.multiplied_by(value = Decimal(value = 1.2))
```

[Back to Decimal](#decimal)

##### divided_by (Decimal)

Divides by a number, keeping `scale` digits after the dot, from 0 to 18, rounded with `rounding`. It fails with a `DivisionError`: a `DivisionByZeroError`, or an `OverflowError` when the result does not fit.

<!-- skip -->
```typescript
function (number: Decimal) divided_by(value: Decimal, scale: Integer, rounding: Rounding): Result<Decimal, DivisionError>
```

```typescript
from vex import Decimal
from vex import DivisionError
from vex import Result
from vex import Rounding

variable bill: Decimal = Decimal(value = 100.00)

// Result.Ok(value = 33.33)
variable share: Result<Decimal, DivisionError> = bill.divided_by(value = Decimal(value = 3), scale = 2, rounding = Rounding.HalfEven)
```

[Back to Decimal](#decimal)

##### round (Decimal)

Keeps `scale` digits after the dot, from 0 to 18, rounded with `rounding`. A larger scale adds zeros: `2.5` rounded to a scale of 2 is `2.50`. That can make the digits too many for 64 bits, so it returns a Result.

<!-- skip -->
```typescript
function (number: Decimal) round(scale: Integer, rounding: Rounding): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result
from vex import Rounding

variable with_tax: Decimal = Decimal(value = 23.885)

// Result.Ok(value = 23.88)
variable charged: Result<Decimal, OverflowError> = with_tax.round(scale = 2, rounding = Rounding.HalfEven)
```

[Back to Decimal](#decimal)

##### equals (Decimal)

Checks that two numbers have the same value, whatever their scale.

<!-- skip -->
```typescript
function (number: Decimal) equals(value: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable price: Decimal = Decimal(value = 2.50)

// Boolean.True
variable same: Boolean = price.equals(value = Decimal(value = 2.5))
```

[Back to Decimal](#decimal)

##### is_less_than (Decimal)

Checks that the number is smaller than another.

<!-- skip -->
```typescript
function (number: Decimal) is_less_than(value: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable balance: Decimal = Decimal(value = 12.30)

// Boolean.True
variable low: Boolean = balance.is_less_than(value = Decimal(value = 20))
```

[Back to Decimal](#decimal)

##### is_greater_than (Decimal)

Checks that the number is larger than another.

<!-- skip -->
```typescript
function (number: Decimal) is_greater_than(value: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable total: Decimal = Decimal(value = 120.00)

// Boolean.True
variable free_shipping: Boolean = total.is_greater_than(value = Decimal(value = 100))
```

[Back to Decimal](#decimal)

##### is_between (Decimal)

Checks that the number is between a minimum and a maximum, both included.

<!-- skip -->
```typescript
function (number: Decimal) is_between(minimum: Decimal, maximum: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable rate: Decimal = Decimal(value = 0.055)

// Boolean.True
variable usual: Boolean = rate.is_between(minimum = Decimal(value = 0.05), maximum = Decimal(value = 0.20))
```

[Back to Decimal](#decimal)

##### to_string (Decimal)

Gives the number as a text, with every digit of its scale.

<!-- skip -->
```typescript
function (number: Decimal) to_string(): String
```

```typescript
from vex import Decimal
from vex import String

variable price: Decimal = Decimal(value = 2.50)

// "2.50"
variable text: String = price.to_string()
```

[Back to Decimal](#decimal)

##### to_float (Decimal)

Gives the number as the nearest Float, which may not be exact.

<!-- skip -->
```typescript
function (number: Decimal) to_float(): Float
```

```typescript
from vex import Decimal
from vex import Float

variable price: Decimal = Decimal(value = 2.50)

// 2.5
variable amount: Float = price.to_float()
```

[Back to Decimal](#decimal)

[Back to API](#api)

#### Rounding

An [enumerable](#enumerables) of the ways to round a [Decimal](#decimal): `Rounding.HalfEven`, `HalfUp`, `Up`, `Down`, `Ceiling` and `Floor`. What each one gives is in [Decimal](#decimal).

[Back to API](#api)

#### String

A String is a piece of text. It counts in [symbols](#symbol), characters as people see them, never in bytes: `"été🇫🇷"` has a length of 4.

- [line_break (String)](#line_break-string)
- [carriage_return (String)](#carriage_return-string)
- [tab (String)](#tab-string)
- [length (String)](#length-string)
- [is_empty (String)](#is_empty-string)
- [equals (String)](#equals-string)
- [contains (String)](#contains-string)
- [starts_with (String)](#starts_with-string)
- [ends_with (String)](#ends_with-string)
- [split (String)](#split-string)
- [to_string (String)](#to_string-string)
- [to_integer (String)](#to_integer-string)
- [to_float (String)](#to_float-string)
- [to_decimal (String)](#to_decimal-string)
- [to_symbols (String)](#to_symbols-string)
- [to_bytes (String)](#to_bytes-string)
- [parse_hex (String)](#parse_hex-string)
- [parse_base64 (String)](#parse_base64-string)
- [to_url (String)](#to_url-string)

Other functions read a text too, and are with the type that they give: [to_path](#to_path-string), [to_date](#to_date-string), [to_time](#to_time-string), [to_date_time](#to_date_time-string), [to_instant](#to_instant-string) and [to_timezone](#to_timezone-string). A text written in the code is [read while compiling](#texts-read-while-compiling).

##### line_break (String)

Gives a line break, `\n`, on every system. It is the one of a [text over several lines](#strings), and the one that ends the lines of a file.

<!-- skip -->
```typescript
function String.line_break(): String
```

```typescript
from vex import List
from vex import String

variable books: List<String> = ["Dune", "Emma"]

// Dune
// Emma
variable shelf: String = books.join(separator = String.line_break())
```

[Back to String](#string)

##### carriage_return (String)

Gives a carriage return, `\r`. HTTP, emails and files made on Windows end each line with one, then a line break.

<!-- skip -->
```typescript
function String.carriage_return(): String
```

```typescript
from vex import String

variable carriage_return: String = String.carriage_return()
variable line_break: String = String.line_break()
variable end_of_line: String = "${carriage_return}${line_break}"
variable command: String = "PING${end_of_line}"
```

> [!NOTE]
> A carriage return followed by a line break is one [symbol](#symbol), so the `length()` of `end_of_line` is `1`. It is 2 bytes.

[Back to String](#string)

##### tab (String)

Gives a tab, `\t`, like the one between the columns of a TSV file.

<!-- skip -->
```typescript
function String.tab(): String
```

```typescript
from vex import List
from vex import String

variable cells: List<String> = ["Dune", "412"]

// "Dune" and "412", with a tab between them
variable row: String = cells.join(separator = String.tab())
```

[Back to String](#string)

##### length (String)

Gives the number of [symbols](#symbol), characters as people see them: `"été🇫🇷"` has a length of `4`, even though the flag is made of two Unicode code points.

<!-- skip -->
```typescript
function (text: String) length(): Integer
```

```typescript
from vex import Integer
from vex import String

variable city: String = "Orléans"

// 7
variable letters: Integer = city.length()
```

[Back to String](#string)

##### is_empty (String)

Gives `Boolean.True` when the text has no characters.

<!-- skip -->
```typescript
function (text: String) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable comment: String = ""

// Boolean.True
variable no_comment: Boolean = comment.is_empty()
```

[Back to String](#string)

##### equals (String)

Gives `Boolean.True` when both texts are the same, character for character.

<!-- skip -->
```typescript
function (text: String) equals(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable answer: String = "yes"

// Boolean.True
variable agreed: Boolean = answer.equals(value = "yes")
```

[Back to String](#string)

##### contains (String)

Gives `Boolean.True` when the other text appears in this one.

<!-- skip -->
```typescript
function (text: String) contains(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable email: String = "ada@example.com"

// Boolean.True
variable has_at_sign: Boolean = email.contains(value = "@")
```

[Back to String](#string)

##### starts_with (String)

Gives `Boolean.True` when the text begins with the other one.

<!-- skip -->
```typescript
function (text: String) starts_with(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable title: String = "Dune Messiah"

// Boolean.True
variable is_dune: Boolean = title.starts_with(value = "Dune")
```

[Back to String](#string)

##### ends_with (String)

Gives `Boolean.True` when the text ends with the other one.

<!-- skip -->
```typescript
function (text: String) ends_with(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable file_name: String = "invoice.pdf"

// Boolean.True
variable is_pdf: Boolean = file_name.ends_with(value = ".pdf")
```

[Back to String](#string)

##### split (String)

Cuts the text at each separator, and gives the pieces. An empty separator gives each [symbol](#symbol), as a String.

<!-- skip -->
```typescript
function (text: String) split(separator: String): List<String>
```

```typescript
from vex import List
from vex import String

variable tags: String = "vex,compiler,ocaml"

// ["vex", "compiler", "ocaml"]
variable each_tag: List<String> = tags.split(separator = ",")
```

[Back to String](#string)

##### to_string (String)

Gives the same text. Every built-in has a `to_string()`, so any of them can go inside `${...}`.

<!-- skip -->
```typescript
function (text: String) to_string(): String
```

```typescript
from vex import String

variable name: String = "Ada"

// "Ada"
variable same: String = name.to_string()
```

[Back to String](#string)

##### to_integer (String)

Reads a whole number. The text must be written like an Integer in Vex, like `"-12"`, without spaces or a `+`. Otherwise, or when the number is too large, the result is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_integer(): Result<Integer, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

variable typed: String = "42"

// Result.Ok(value = 42)
variable age: Result<Integer, ConversionError> = typed.to_integer()
```

[Back to String](#string)

##### to_float (String)

Reads a number with or without decimals, like `"2.5"` or `"3"`. Otherwise, the result is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_float(): Result<Float, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Float
from vex import Result
from vex import String

variable typed: String = "19.99"

// Result.Ok(value = 19.99)
variable price: Result<Float, ConversionError> = typed.to_float()
```

[Back to String](#string)

##### to_decimal (String)

Reads a [Decimal](#decimal), keeping every digit as written: `"2.50"` gives `2.50`. The text is written like a number in Vex, with at most 18 digits after the dot. Otherwise, the result is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_decimal(): Result<Decimal, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Decimal
from vex import Result
from vex import String

variable typed: String = "19.90"

// Result.Ok(value = 19.90)
variable price: Result<Decimal, ConversionError> = typed.to_decimal()
```

[Back to String](#string)

##### to_symbols (String)

Cuts the text into its [symbols](#symbol).

<!-- skip -->
```typescript
function (text: String) to_symbols(): List<Symbol>
```

```typescript
from vex import List
from vex import String
from vex import Symbol

variable greeting: String = "😇🇫🇷🇫🇷"

// [😇, 🇫🇷, 🇫🇷]
variable symbols: List<Symbol> = greeting.to_symbols()
```

[Back to String](#string)

##### to_bytes (String)

Gives the text's [bytes](#bytes), in UTF-8: `é` is two bytes, and `🇫🇷` is eight.

<!-- skip -->
```typescript
function (text: String) to_bytes(): Bytes
```

```typescript
from vex import Bytes
from vex import String

variable word: String = "été"

// Bytes(value = [195, 169, 116, 195, 169])
variable bytes: Bytes = word.to_bytes()
```

[Back to String](#string)

##### parse_hex (String)

Reads what [to_hex](#to_hex-bytes) writes: two hexadecimal digits for each byte, in lowercase or in capitals. An empty text gives no bytes. It fails with a `ConversionError` when the text holds anything else, like a space or `0x`, or an odd number of digits.

<!-- skip -->
```typescript
function (text: String) parse_hex(): Result<Bytes, ConversionError>
```

```typescript
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import String

// Bytes(value = [0, 16, 255])
variable key: Bytes = "0010ff".parse_hex()

// Result.Ok(value = Bytes(value = [0, 16, 255]))
variable typed: String = "0010ff"
variable read: Result<Bytes, ConversionError> = typed.parse_hex()
```

[Back to String](#string)

##### parse_base64 (String)

Reads what [to_base64](#to_base64-bytes) writes, in the form that a [Base64Format](#base64format) says. An empty text gives no bytes. It fails with a `ConversionError` when the text is not exactly what `to_base64` writes: a space, a line break, a missing `=` or a digit of the other form is never skipped.

<!-- skip -->
```typescript
function (text: String) parse_base64(format: Base64Format): Result<Bytes, ConversionError>
```

```typescript
from vex import Base64Format
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import String

// The bytes of "abc"
variable written: Bytes = "YWJj".parse_base64(format = Base64Format.Standard)

// Result.Ok, with the same bytes
variable received: String = "YWJj"
variable decoded: Result<Bytes, ConversionError> = received.parse_base64(format = Base64Format.Standard)
```

Emails and certificates write base64 on several lines. Remove the line breaks first:

```typescript
from vex import Base64Format
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import String

variable lines: String = """
  Zm9v
  YmFy
  """

variable one_line: String = lines.split(separator = String.line_break()).join(separator = "")

// Result.Ok, with the bytes of "foobar"
variable decoded: Result<Bytes, ConversionError> = one_line.parse_base64(format = Base64Format.Standard)
```

> [!NOTE]
> Emails, and files made on Windows, end each line with a [carriage return](#carriage_return-string), then a line break. Removing only the line breaks leaves the carriage returns, and reading then fails.

[Back to String](#string)

##### to_url (String)

Reads a whole [Url](#url), like `https://example.com/books?page=2`. It fails with an `InvalidUrlError` when the text is not one, like `example.com`, which does not say `https://`. To make one from its parts, see [Url](#url).

<!-- skip -->
```typescript
function (text: String) to_url(): Result<Url, InvalidUrlError>
```

```typescript
from vex import InvalidUrlError
from vex import Result
from vex import String
from vex import Url

// Read while compiling: a Url, not a Result
variable books: Url = "https://example.com/books?page=2".to_url()

function (text: String) read_url(): Result<Url, InvalidUrlError> {
  return text.to_url()
}
```

A text with a value inside does not compile, since the value could change where the request goes: see [URLs](#urls).

[Back to String](#string)

[Back to API](#api)

#### Symbol

A Symbol is one character as people see it: `é`, `😇` and `🇫🇷` are one symbol each. Some characters are made of several Unicode code points: the French flag is two regional letters, 🇫 then 🇷, and `👍🏽` is a thumb then a skin tone. A symbol holds all of them, following Unicode's extended grapheme clusters (Unicode 16).

A symbol is what people count on a screen, like a `Character` in Swift, and not a single Unicode code point like a rune in Go.

It is written `Symbol(value = "é")`, with a text written directly in the code, holding exactly one symbol. The compiler checks it: `Symbol(value = "🇫🇷🇧🇪")` does not compile, since it holds two. To make symbols from a value, use [to_symbols](#to_symbols-string) on a String, or [Symbol.from_codes](#from_codes-symbol).

```typescript
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")
```

Symbols are compared by their code points. `é` can be written as one code point, or as an `e` followed by an accent: both are one symbol, but two different symbols for now.

- [from_codes (Symbol)](#from_codes-symbol)
- [equals (Symbol)](#equals-symbol)
- [codes (Symbol)](#codes-symbol)
- [to_string (Symbol)](#to_string-symbol)

##### from_codes (Symbol)

Makes a symbol from its Unicode code points, called on the type itself. It fails with a `ConversionError` when a number is not a character, or when the codes do not make exactly one symbol.

<!-- skip -->
```typescript
function Symbol.from_codes(codes: List<Integer>): Result<Symbol, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Result
from vex import Symbol

// Result.Ok(value = 🇫🇷)
variable flag: Result<Symbol, ConversionError> = Symbol.from_codes(codes = [127467, 127479])
```

[Back to Symbol](#symbol)

##### equals (Symbol)

Checks that two symbols are the same.

<!-- skip -->
```typescript
function (symbol: Symbol) equals(value: Symbol): Boolean
```

```typescript
from vex import Boolean
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// Boolean.False
variable same: Boolean = flag.equals(value = Symbol(value = "🇧🇪"))
```

[Back to Symbol](#symbol)

##### codes (Symbol)

Gives the Unicode code points the symbol is made of.

<!-- skip -->
```typescript
function (symbol: Symbol) codes(): List<Integer>
```

```typescript
from vex import Integer
from vex import List
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// [127467, 127479]
variable codes: List<Integer> = flag.codes()
```

[Back to Symbol](#symbol)

##### to_string (Symbol)

Gives the symbol as a text.

<!-- skip -->
```typescript
function (symbol: Symbol) to_string(): String
```

```typescript
from vex import String
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// "🇫🇷"
variable text: String = flag.to_string()
```

[Back to Symbol](#symbol)

[Back to API](#api)

#### Bytes

Bytes are raw data, like the content of a file, an image or the body of an HTTP request: a sequence of bytes, each a number from 0 to 255. They never change: `append` gives new bytes.

They are written `Bytes(value = [104, 105])`, with numbers written directly in the code. The compiler checks each one: `Bytes(value = [256])` does not compile. To make bytes from a value, use [to_bytes](#to_bytes-string) on a String or [on an Integer](#to_bytes-integer), or [Bytes.from_integers](#from_integers-bytes). To read bytes written as a text, use [parse_hex](#parse_hex-string) or [parse_base64](#parse_base64-string).

```typescript
from vex import Bytes

variable greeting: Bytes = Bytes(value = [104, 105])
```

Bytes may not be a text, so they do not go inside `"${...}"`: write them with [to_hex](#to_hex-bytes) or [to_base64](#to_base64-bytes), or read them as a text with [to_string](#to_string-bytes), which can fail. They cannot be the keys of a Map or the values of a Set yet.

The messages of a protocol mix numbers, texts and lengths in the same bytes. Here, a message starts with a letter, then says its length on 4 bytes, like those of PostgreSQL:

```typescript
from vex import ByteOrder
from vex import Bytes
from vex import Integer
from vex import IntegerFormat
from vex import Maybe

variable message: Bytes = Bytes(value = [82, 0, 0, 0, 8, 0, 0, 0, 0])

// Maybe.Some(value = 8)
variable length: Maybe<Integer> = message.integer_at(index = 1, format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)

// Maybe.Some, with the 4 bytes that follow
variable content: Maybe<Bytes> = message.slice(start = 5, length = 4)
```

- [from_integers (Bytes)](#from_integers-bytes)
- [length (Bytes)](#length-bytes)
- [is_empty (Bytes)](#is_empty-bytes)
- [get (Bytes)](#get-bytes)
- [integer_at (Bytes)](#integer_at-bytes)
- [slice (Bytes)](#slice-bytes)
- [position_of (Bytes)](#position_of-bytes)
- [append (Bytes)](#append-bytes)
- [xor (Bytes)](#xor-bytes)
- [equals (Bytes)](#equals-bytes)
- [to_integers (Bytes)](#to_integers-bytes)
- [to_hex (Bytes)](#to_hex-bytes)
- [to_base64 (Bytes)](#to_base64-bytes)
- [to_sha256 (Bytes)](#to_sha256-bytes)
- [to_hmac_sha256 (Bytes)](#to_hmac_sha256-bytes)
- [to_string (Bytes)](#to_string-bytes)

##### from_integers (Bytes)

Makes bytes from numbers, called on the type itself. It fails with a `ConversionError` when a number is not from 0 to 255.

<!-- skip -->
```typescript
function Bytes.from_integers(integers: List<Integer>): Result<Bytes, ConversionError>
```

```typescript
from vex import Bytes
from vex import ConversionError
from vex import Result

// Result.Ok(value = Bytes(value = [104, 105]))
variable greeting: Result<Bytes, ConversionError> = Bytes.from_integers(integers = [104, 105])
```

[Back to Bytes](#bytes)

##### length (Bytes)

Gives the number of bytes.

<!-- skip -->
```typescript
function (bytes: Bytes) length(): Integer
```

```typescript
from vex import Integer

// 8
variable length: Integer = "🇫🇷".to_bytes().length()
```

[Back to Bytes](#bytes)

##### is_empty (Bytes)

Checks that there is no byte.

<!-- skip -->
```typescript
function (bytes: Bytes) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import Bytes

// Boolean.True
variable empty: Boolean = Bytes(value = []).is_empty()
```

[Back to Bytes](#bytes)

##### get (Bytes)

Gives the byte at a position, counted from 0, or `Maybe.None` when there is none.

<!-- skip -->
```typescript
function (bytes: Bytes) get(index: Integer): Maybe<Integer>
```

```typescript
from vex import Bytes
from vex import Integer
from vex import Maybe

variable greeting: Bytes = Bytes(value = [104, 105])

// Maybe.Some(value = 105)
variable second: Maybe<Integer> = greeting.get(index = 1)
```

[Back to Bytes](#bytes)

##### integer_at (Bytes)

Reads a number written on 2, 4 or 8 bytes, as an [IntegerFormat](#integerformat) and a [ByteOrder](#byteorder) say. `index` is the position of its first byte, counted from 0. It gives `Maybe.None` when its bytes are not all there. [get](#get-bytes) reads a single byte.

<!-- skip -->
```typescript
function (bytes: Bytes) integer_at(index: Integer, format: IntegerFormat, order: ByteOrder): Maybe<Integer>
```

```typescript
from vex import ByteOrder
from vex import Bytes
from vex import Integer
from vex import IntegerFormat
from vex import Maybe

variable message: Bytes = Bytes(value = [82, 0, 0, 0, 8])

// Maybe.Some(value = 8)
variable length: Maybe<Integer> = message.integer_at(index = 1, format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)

// Maybe.None: only 3 bytes are left
variable cut: Maybe<Integer> = message.integer_at(index = 2, format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)
```

[Back to Bytes](#bytes)

##### slice (Bytes)

Gives a part: `length` bytes from the position `start`, counted from 0. It gives `Maybe.None` when they are not all there, never a shorter part, and when `start` or `length` is below 0. A `length` of 0 gives no bytes.

<!-- skip -->
```typescript
function (bytes: Bytes) slice(start: Integer, length: Integer): Maybe<Bytes>
```

```typescript
from vex import Bytes
from vex import Maybe

variable message: Bytes = Bytes(value = [82, 0, 0, 0, 8])

// Maybe.Some(value = Bytes(value = [0, 0, 0, 8]))
variable length: Maybe<Bytes> = message.slice(start = 1, length = 4)

// Maybe.None: there are 5 bytes
variable cut: Maybe<Bytes> = message.slice(start = 1, length = 5)
```

[Back to Bytes](#bytes)

##### position_of (Bytes)

Finds one byte, or several in a row, from the position `start`. The position it gives is counted from the first byte of all, not from `start`. It gives `Maybe.None` when they are not found, and when `start` is below 0 or past the end. Empty bytes are found at `start`.

<!-- skip -->
```typescript
function (bytes: Bytes) position_of(value: Bytes, start: Integer): Maybe<Integer>
```

```typescript
from vex import Bytes
from vex import Integer
from vex import Maybe

// Two names, which end with a 0
variable names: Bytes = Bytes(value = [105, 100, 0, 97, 103, 101, 0])
variable zero: Bytes = Bytes(value = [0])

// Maybe.Some(value = 2)
variable first: Maybe<Integer> = names.position_of(value = zero, start = 0)

// Maybe.Some(value = 6)
variable second: Maybe<Integer> = names.position_of(value = zero, start = 3)
```

[Back to Bytes](#bytes)

##### append (Bytes)

Gives new bytes: these ones, then the bytes of the value. When nothing else uses these ones, they grow in place, so bytes can be put together from many small parts.

<!-- skip -->
```typescript
function (bytes: Bytes) append(value: Bytes): Bytes
```

```typescript
from vex import Bytes

variable greeting: Bytes = Bytes(value = [104, 105])

// Bytes(value = [104, 105, 33])
variable shout: Bytes = greeting.append(value = Bytes(value = [33]))
```

[Back to Bytes](#bytes)

##### xor (Bytes)

Combines each byte with the one at the same position in the value: a bit is 1 when only one of the two is. Doing it twice with the same value gives the first bytes again. Protocols use it to mask data or to prove a password. It fails with a `DifferentLengthsError` when the two do not have the same length.

<!-- skip -->
```typescript
function (bytes: Bytes) xor(value: Bytes): Result<Bytes, DifferentLengthsError>
```

```typescript
from vex import Bytes
from vex import DifferentLengthsError
from vex import Result

variable data: Bytes = Bytes(value = [1, 2])
variable mask: Bytes = Bytes(value = [255, 2])

// Result.Ok(value = Bytes(value = [254, 0]))
variable masked: Result<Bytes, DifferentLengthsError> = data.xor(value = mask)
```

> [!WARNING]
> `xor` alone does not encrypt anything safely.

[Back to Bytes](#bytes)

##### equals (Bytes)

Checks that two values hold the same bytes, in the same order.

<!-- skip -->
```typescript
function (bytes: Bytes) equals(value: Bytes): Boolean
```

```typescript
from vex import Boolean
from vex import Bytes

variable greeting: Bytes = Bytes(value = [104, 105])

// Boolean.True
variable same: Boolean = greeting.equals(value = "hi".to_bytes())
```

It always reads the bytes to the end, even when the first one differs. So the time it takes does not help anyone to guess a secret, like the signature of [to_hmac_sha256](#to_hmac_sha256-bytes).

[Back to Bytes](#bytes)

##### to_integers (Bytes)

Gives each byte as a number.

<!-- skip -->
```typescript
function (bytes: Bytes) to_integers(): List<Integer>
```

```typescript
from vex import Integer
from vex import List

// [104, 105]
variable numbers: List<Integer> = "hi".to_bytes().to_integers()
```

[Back to Bytes](#bytes)

##### to_hex (Bytes)

Writes each byte as two hexadecimal digits, in lowercase. [parse_hex](#parse_hex-string) reads them.

<!-- skip -->
```typescript
function (bytes: Bytes) to_hex(): String
```

```typescript
from vex import Bytes
from vex import String

variable data: Bytes = Bytes(value = [0, 16, 255])

// "0010ff"
variable hex: String = data.to_hex()
```

[Back to Bytes](#bytes)

##### to_base64 (Bytes)

Writes the bytes in base64, to put them where only a text goes, like a header, a JSON value or a URL. It takes 4 characters for 3 bytes, where [to_hex](#to_hex-bytes) takes 6. The [Base64Format](#base64format) says which form, and [parse_base64](#parse_base64-string) reads it. For a text, say how it becomes bytes first, with [to_bytes](#to_bytes-string).

<!-- skip -->
```typescript
function (bytes: Bytes) to_base64(format: Base64Format): String
```

```typescript
from vex import Base64Format
from vex import Bytes
from vex import String

variable data: Bytes = Bytes(value = [251, 255])

// "+/8="
variable standard: String = data.to_base64(format = Base64Format.Standard)

// "-_8"
variable url: String = data.to_base64(format = Base64Format.Url)
```

> [!WARNING]
> Base64 hides nothing: anyone can read it back. It does not protect a password.

[Back to Bytes](#bytes)

##### to_sha256 (Bytes)

Gives the SHA-256 of the bytes: 32 bytes that stand for them. The same bytes always give the same 32, and nobody knows how to find other bytes that do. So it tells whether a file changed, or gives a name to a content. For a text, say how it becomes bytes first, with [to_bytes](#to_bytes-string).

<!-- skip -->
```typescript
function (bytes: Bytes) to_sha256(): Bytes
```

```typescript
from vex import String

// "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
variable digest: String = "abc".to_bytes().to_sha256().to_hex()
```

> [!WARNING]
> Do not store passwords this way. SHA-256 is made to be fast, so whoever gets the 32 bytes can try billions of passwords. A function made for passwords is planned: see the [Roadmap](#roadmap).

[Back to Bytes](#bytes)

##### to_hmac_sha256 (Bytes)

Signs the bytes with a secret key: it gives 32 bytes that only someone who knows the key can make. So they prove who sent a message, and that nobody changed it. This is an HMAC, made with [SHA-256](#to_sha256-bytes).

<!-- skip -->
```typescript
function (bytes: Bytes) to_hmac_sha256(key: Bytes): Bytes
```

```typescript
from vex import Bytes
from vex import String

variable message: Bytes = "what do ya want for nothing?".to_bytes()

// "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"
variable signature: String = message.to_hmac_sha256(key = "Jefe".to_bytes()).to_hex()
```

To check a message, sign it again with the same key, and compare the two signatures. Many services sign their webhooks this way:

```typescript
from vex import Boolean
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import Secret
from vex import String

type Webhook {
  key: Secret<Bytes>
  body: Bytes
  signature: String
}

function (webhook: Webhook) is_genuine(): Result<Boolean, ConversionError> {
  variable received: Bytes = try webhook.signature.parse_hex()

  return Result.Ok(value = webhook.body.to_hmac_sha256(key = webhook.key.reveal()).equals(value = received))
}
```

> [!WARNING]
> Compare the signatures as `Bytes`, like above, and not as texts. [equals on a String](#equals-string) stops at the first difference. Someone who measures the time it takes can guess a signature, symbol after symbol.

[Back to Bytes](#bytes)

##### to_string (Bytes)

Reads the bytes as a text in UTF-8. It fails with a `ConversionError` when they are not valid UTF-8, or when one of them is 0, which no text holds.

<!-- skip -->
```typescript
function (bytes: Bytes) to_string(): Result<String, ConversionError>
```

```typescript
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import String

variable greeting: Bytes = Bytes(value = [104, 105])

// Result.Ok(value = "hi")
variable text: Result<String, ConversionError> = greeting.to_string()

// Result.Error(value = ConversionError), since 195 starts a symbol that is cut
variable broken: Result<String, ConversionError> = Bytes(value = [195]).to_string()
```

[Back to Bytes](#bytes)

[Back to API](#api)

#### IntegerFormat

An [enumerable](#enumerables) of the ways to write an Integer in [Bytes](#bytes), for [to_bytes](#to_bytes-integer) and [integer_at](#integer_at-bytes). A signed format holds numbers below 0 too.

| Format | Bytes | From | To |
|---|---|---|---|
| `IntegerFormat.Unsigned16` | 2 | 0 | 65,535 |
| `IntegerFormat.Signed16` | 2 | -32,768 | 32,767 |
| `IntegerFormat.Unsigned32` | 4 | 0 | 4,294,967,295 |
| `IntegerFormat.Signed32` | 4 | -2,147,483,648 | 2,147,483,647 |
| `IntegerFormat.Signed64` | 8 | the smallest Integer | the largest Integer |

There is no unsigned format on 8 bytes, since half of its numbers would not fit in an Integer.

[Back to API](#api)

#### ByteOrder

An [enumerable](#enumerables) of the orders in which the bytes of a number are written. The documentation of a protocol or of a file format says which one it uses. Vex never chooses one for you.

| Order | First byte | 258 on 2 bytes |
|---|---|---|
| `ByteOrder.BigEndian` | The one that counts most, as we write numbers. Most network protocols use it. | `1, 2` |
| `ByteOrder.LittleEndian` | The one that counts least. Many file formats use it, like ZIP and WAV. | `2, 1` |

[Back to API](#api)

#### Base64Format

An [enumerable](#enumerables) of the two forms of base64, for [to_base64](#to_base64-bytes) and [parse_base64](#parse_base64-string). Vex never chooses one for you: many texts are the same in both, so a wrong one can stay unseen for a long time.

| Form | Digits | At the end | Used by |
|---|---|---|---|
| `Base64Format.Standard` | Letters, numbers, `+` and `/` | `=`, until the length is a multiple of 4 | Emails, certificates and most headers |
| `Base64Format.Url` | Letters, numbers, `-` and `_` | Nothing: a text that ends with `=` is refused | URLs, and tokens like JWT |

[Back to API](#api)

#### List

A list never changes: `append` gives a new list. Functions like `filter` and `map` take a [function](#functions), which they call on each item, in order.

`map`, `filter`, `find`, `aggregate` and `each` also give the index of the item, counted from 0, to a function that has one more parameter. It always comes last, and a function that does not need it leaves it out.

```typescript
from vex import Integer
from vex import List
from vex import String

variable runners: List<String> = ["Ada", "Grace"]

// ["0: Ada", "1: Grace"]
variable lanes: List<String> = runners.map(with = function (runner: String, index: Integer): String {
  return "${index}: ${runner}"
})
```

Given an [async function](#async-functions), these five are async too, so they are awaited. Each call starts once the one before it ended: to run them together, see [Tasks](#tasks).

A list is written with its items, `["rust", "go"]`. An empty list is written with what it will hold, `List<String>()`, so its type is always in sight: `[]` does not compile. The same goes for an empty [Map](#map), `Map<String, Integer>()`, and an empty [Set](#set), `Set<String>()`.

- [length (List)](#length-list)
- [is_empty (List)](#is_empty-list)
- [get (List)](#get-list)
- [first (List)](#first-list)
- [last (List)](#last-list)
- [find (List)](#find-list)
- [append (List)](#append-list)
- [map (List)](#map-list)
- [filter (List)](#filter-list)
- [aggregate (List)](#aggregate-list)
- [each (List)](#each-list)
- [sum (List)](#sum-list)
- [join (List)](#join-list)
- [unique (List)](#unique-list)
- [to_map (List)](#to_map-list)
- [to_set (List)](#to_set-list)
- [equals (List)](#equals-list)

##### length (List)

Gives the number of items.

<!-- skip -->
```typescript
function (list: List<T>) length(): Integer
```

```typescript
from vex import Integer
from vex import List
from vex import String

variable guests: List<String> = ["Ada", "Grace", "Alan"]

// 3
variable count: Integer = guests.length()
```

This does not look at the items, so it does not count as reading a list of [Results](#errors-result).

[Back to List](#list)

##### is_empty (List)

Gives `Boolean.True` when the list has no items.

<!-- skip -->
```typescript
function (list: List<T>) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import List
from vex import String

variable cart: List<String> = List<String>()

// Boolean.True
variable nothing_to_pay: Boolean = cart.is_empty()
```

This does not look at the items, so it does not count as reading a list of [Results](#errors-result).

[Back to List](#list)

##### get (List)

Gives the item at a position, counting from `0`. Since there may be no item there, it gives a [Maybe](#maybe).

<!-- skip -->
```typescript
function (list: List<T>) get(index: Integer): Maybe<T>
```

```typescript
from vex import List
from vex import Maybe
from vex import String

variable podium: List<String> = ["Ada", "Grace", "Alan"]

// Maybe.Some(value = "Grace")
variable second: Maybe<String> = podium.get(index = 1)
```

[Back to List](#list)

##### first (List)

Gives the first item, if there is one.

<!-- skip -->
```typescript
function (list: List<T>) first(): Maybe<T>
```

```typescript
from vex import List
from vex import Maybe
from vex import String

variable queue: List<String> = ["Ada", "Grace"]

// Maybe.Some(value = "Ada")
variable next: Maybe<String> = queue.first()
```

[Back to List](#list)

##### last (List)

Gives the last item, if there is one.

<!-- skip -->
```typescript
function (list: List<T>) last(): Maybe<T>
```

```typescript
from vex import List
from vex import Maybe
from vex import String

variable queue: List<String> = ["Ada", "Grace"]

// Maybe.Some(value = "Grace")
variable latest: Maybe<String> = queue.last()
```

[Back to List](#list)

##### find (List)

Gives the first item for which the function gives `Boolean.True`, if there is one.

<!-- skip -->
```typescript
function (list: List<T>) find(with: function (item: T): Boolean): Maybe<T>
function (list: List<T>) find(with: function (item: T, index: Integer): Boolean): Maybe<T>
```

```typescript
from vex import Boolean
from vex import Integer
from vex import List
from vex import Maybe

variable scores: List<Integer> = [8, 14, 19]

// Maybe.Some(value = 14)
variable first_pass: Maybe<Integer> = scores.find(with = function (score: Integer): Boolean {
  return score.is_greater_than(value = 10)
})
```

[Back to List](#list)

##### append (List)

Gives a new list, with one more item at the end.

<!-- skip -->
```typescript
function (list: List<T>) append(value: T): List<T>
```

```typescript
from vex import List
from vex import String

variable guests: List<String> = ["Ada", "Grace"]

// ["Ada", "Grace", "Alan"]
variable more_guests: List<String> = guests.append(value = "Alan")
```

A list never changes for the code that reads it, but when nothing uses the list anymore, its memory becomes the new list's, and only the item is added. So building a list of any size one item at a time is quick, in a loop written with [again](#repeating) or in [aggregate](#aggregate-list). A list still used afterwards, or twice in the same expression, like in `scores.append(value = scores.length())`, is copied.

[Back to List](#list)

##### map (List)

Gives a new list, made of what the function gives for each item.

<!-- skip -->
```typescript
function (list: List<T>) map(with: function (item: T): U): List<U>
function (list: List<T>) map(with: function (item: T, index: Integer): U): List<U>
```

```typescript
from vex import Integer
from vex import List
from vex import String

variable names: List<String> = ["Ada", "Grace"]

// [3, 5]
variable lengths: List<Integer> = names.map(with = function (name: String): Integer {
  return name.length()
})
```

[Back to List](#list)

##### filter (List)

Gives a new list, with only the items for which the function gives `Boolean.True`.

<!-- skip -->
```typescript
function (list: List<T>) filter(with: function (item: T): Boolean): List<T>
function (list: List<T>) filter(with: function (item: T, index: Integer): Boolean): List<T>
```

```typescript
from vex import Boolean
from vex import Integer
from vex import List

variable scores: List<Integer> = [12, 18, 9]

// [12, 18]
variable passed: List<Integer> = scores.filter(with = function (score: Integer): Boolean {
  return score.is_greater_than(value = 10)
})
```

[Back to List](#list)

##### aggregate (List)

Combines the items into one value. It starts from `start`, then calls the function with each item and the total so far, to get the next total.

<!-- skip -->
```typescript
function (list: List<T>) aggregate(start: U, with: function (item: T, total: U): U): U
function (list: List<T>) aggregate(start: U, with: function (item: T, total: U, index: Integer): U): U
```

```typescript
from vex import Integer
from vex import List
from vex import Result
from vex import String

variable words: List<String> = ["a", "cup", "of", "tea"]

// 9
variable letters: Integer = words.aggregate(start = 0, with = function (word: String, total: Integer): Integer {
  return match total.plus(value = word.length()) {
    Result.Ok(sum: Integer) -> sum
    Result.Error -> total
  }
})
```

When the function returns a Result, `aggregate` stops at the first error, and gives it back.

[Back to List](#list)

##### each (List)

Does something for each item, like writing a line, and makes no value. It stops at the first error, and gives it back.

<!-- skip -->
```typescript
function (list: List<T>) each(with: function (item: T): Result<Nothing, E>): Result<Nothing, E>
function (list: List<T>) each(with: function (item: T, index: Integer): Result<Nothing, E>): Result<Nothing, E>
```

```typescript
from vex import List
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

variable guests: List<String> = ["Ada", "Grace"]

variable greeted: Result<Nothing, OutputError> = await guests.each(with = async function (guest: String): Result<Nothing, OutputError> {
  return await Output.log(message = "Hello ${guest}")
})
```

- The Result is read like any other, with `match` or `try`, so an error is never lost.
- The items after an error are left alone. To go on, handle the error inside the function, with a [match that stands alone](#match-that-stands-alone), and return `Result.Ok`.
- The function gives a `Result<Nothing, ...>`. Any other value would be lost, so it does not compile: [map](#map-list) makes a list of such values, and [aggregate](#aggregate-list) makes one value of them.
- An empty list gives `Result.Ok`.

[Back to List](#list)

##### sum (List)

Adds up a `List<Integer>`, a `List<Float>` or a `List<Decimal>`. The total can be too large, so it returns a Result.

<!-- skip -->
```typescript
function (list: List<Integer>) sum(): Result<Integer, OverflowError>
function (list: List<Float>) sum(): Result<Float, OverflowError>
function (list: List<Decimal>) sum(): Result<Decimal, OverflowError>
```

```typescript
from vex import Float
from vex import List
from vex import OverflowError
from vex import Result

variable prices: List<Float> = [2.5, 4.75]

// Result.Ok(value = 7.25)
variable total: Result<Float, OverflowError> = prices.sum()
```

[Back to List](#list)

##### join (List)

Joins a `List<String>` into one text, with the separator between each item.

<!-- skip -->
```typescript
function (list: List<String>) join(separator: String): String
```

```typescript
from vex import List
from vex import String

variable ingredients: List<String> = ["flour", "eggs", "milk"]

// "flour, eggs, milk"
variable text: String = ingredients.join(separator = ", ")
```

[Back to List](#list)

##### unique (List)

Gives the list without its repeats: each value once, where it first appears. The values are the ones a [Set](#set) can hold.

<!-- skip -->
```typescript
function (list: List<T>) unique(): List<T>
```

```typescript
from vex import List
from vex import String

// ["new", "sale"]
variable tags: List<String> = ["new", "sale", "new"].unique()
```

[Back to List](#list)

##### to_map (List)

Makes a [Map](#map) from a list of entries, in one go. It fails with a `DuplicateKeyError` when two entries have the same key: Vex does not choose which value to keep. Entries that are exactly the same can be dropped first with [unique](#unique-list).

<!-- skip -->
```typescript
function (list: List<Entry<K, V>>) to_map(): Result<Map<K, V>, DuplicateKeyError>
```

```typescript
from vex import Entry
from vex import Integer
from vex import List
from vex import Map
from vex import Result
from vex import String

variable names: List<String> = ["Ada", "Grace", "Ada"]

// ["Ada": 3, "Grace": 5]: without unique(), "Ada" would be there twice, and to_map() would fail
variable lengths: Map<String, Integer> = match names.unique().map(with = function (name: String): Entry<String, Integer> {
  return Entry(key = name, value = name.length())
}).to_map() {
  Result.Ok(map: Map<String, Integer>) -> map
  Result.Error -> Map<String, Integer>()
}
```

[Back to List](#list)

##### to_set (List)

Makes a [Set](#set) from the list, in order. It fails with a `DuplicateValueError` when a value is there twice: to drop the repeats on purpose, use [unique](#unique-list) first.

<!-- skip -->
```typescript
function (list: List<T>) to_set(): Result<Set<T>, DuplicateValueError>
```

```typescript
from vex import Result
from vex import Set
from vex import String

// "new" and "sale"
variable tags: Set<String> = match ["new", "sale", "new"].unique().to_set() {
  Result.Ok(set: Set<String>) -> set
  Result.Error -> Set<String>()
}
```

[Back to List](#list)

##### equals (List)

Gives `Boolean.True` when both lists hold the same items, in the same order.

<!-- skip -->
```typescript
function (list: List<T>) equals(value: List<T>): Boolean
```

```typescript
from vex import Boolean
from vex import Integer
from vex import List

variable drawn: List<Integer> = [4, 8, 15]
variable played: List<Integer> = [4, 8, 15]

// Boolean.True
variable won: Boolean = drawn.equals(value = played)
```

[Back to List](#list)

[Back to API](#api)

#### Map

A map gives a value for each key, like a price for each fruit. It is written between brackets, each key followed by its value:

```typescript
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]
```

- **Keys** are Integer, String, Symbol, Boolean, Decimal, or an [enumerable](#enumerables) whose variants hold no values. `Decimal(value = 2.5)` and `Decimal(value = 2.50)` are the same key.
- **No key twice**: between brackets, keys are values written there, like `"apple"` or `3`, and the compiler refuses a key given twice. Keys known only when the program runs go through [to_map](#to_map-list), which gives a Result.
- **Order**: the entries stay in the order they were added.
- **Keys from outside are safe**: in a compiled program, nobody can choose keys that make a map slow, like in the JSON a client sends. A key is found by a hash (SipHash) with a secret, drawn at random once in each run of the program. The order of the entries never depends on it.
- **A map never changes**: `with` and `without` give a new map. `without` copies the map. `with` copies it only when it is still used afterwards, like [append](#append-list) does for a list, so a large map can be built one key at a time.
- **An empty map** is written with what it will hold: `Map<String, Integer>()`.
- **An entry** is a key with its value, given by [entries](#entries-map): `entry.key` and `entry.value`. It is written `Entry(key = "apple", value = 1.20)`. When its value is a [Result](#errors-result) or a [Maybe](#absent-values-maybe), reading the key is not enough, unless [find](#find-list) or [filter](#filter-list) chose the entry: their function has read the value.

- [length (Map)](#length-map)
- [is_empty (Map)](#is_empty-map)
- [get (Map)](#get-map)
- [has (Map)](#has-map)
- [with (Map)](#with-map)
- [without (Map)](#without-map)
- [keys (Map)](#keys-map)
- [values (Map)](#values-map)
- [entries (Map)](#entries-map)
- [equals (Map)](#equals-map)

##### length (Map)

Gives how many entries it holds.

<!-- skip -->
```typescript
function (map: Map<K, V>) length(): Integer
```

```typescript
from vex import Decimal
from vex import Integer
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// 2
variable count: Integer = prices.length()
```

This does not look at the values, so it does not count as reading a map of [Results](#errors-result).

[Back to Map](#map)

##### is_empty (Map)

Gives `Boolean.True` when it holds no entry.

<!-- skip -->
```typescript
function (map: Map<K, V>) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// Boolean.False
variable empty: Boolean = prices.is_empty()
```

This does not look at the values, so it does not count as reading a map of [Results](#errors-result).

[Back to Map](#map)

##### get (Map)

Gives the value of a key, as a [Maybe](#maybe): `Maybe.None` when the map does not have the key.

<!-- skip -->
```typescript
function (map: Map<K, V>) get(key: K): Maybe<V>
```

```typescript
from vex import Decimal
from vex import Map
from vex import Maybe
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// Maybe.Some(value = Decimal(value = 1.20))
variable apple: Maybe<Decimal> = prices.get(key = "apple")

// Maybe.None
variable kiwi: Maybe<Decimal> = prices.get(key = "kiwi")
```

[Back to Map](#map)

##### has (Map)

Gives `Boolean.True` when the map has the key.

<!-- skip -->
```typescript
function (map: Map<K, V>) has(key: K): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// Boolean.True
variable sells_pears: Boolean = prices.has(key = "pear")
```

This does not look at the values, so it does not count as reading a map of [Results](#errors-result).

[Back to Map](#map)

##### with (Map)

Gives a new map where the key has this value. A new key goes at the end; a key it already has keeps its place.

<!-- skip -->
```typescript
function (map: Map<K, V>) with(key: K, value: V): Map<K, V>
```

```typescript
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// apple at 1.20, pear at 1.90, then kiwi at 0.50
variable updated: Map<String, Decimal> = prices
  .with(key = "pear", value = Decimal(value = 1.90))
  .with(key = "kiwi", value = Decimal(value = 0.50))
```

[Back to Map](#map)

##### without (Map)

Gives a new map without the key. A key it does not have changes nothing.

<!-- skip -->
```typescript
function (map: Map<K, V>) without(key: K): Map<K, V>
```

```typescript
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// pear at 2.10
variable no_apples: Map<String, Decimal> = prices.without(key = "apple")
```

[Back to Map](#map)

##### keys (Map)

Gives its keys, in order.

<!-- skip -->
```typescript
function (map: Map<K, V>) keys(): List<K>
```

```typescript
from vex import Decimal
from vex import List
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// ["apple", "pear"]
variable fruits: List<String> = prices.keys()
```

This does not look at the values, so it does not count as reading a map of [Results](#errors-result).

[Back to Map](#map)

##### values (Map)

Gives its values, in the order of their keys.

<!-- skip -->
```typescript
function (map: Map<K, V>) values(): List<V>
```

```typescript
from vex import Decimal
from vex import List
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// [1.20, 2.10]
variable amounts: List<Decimal> = prices.values()
```

[Back to Map](#map)

##### entries (Map)

Gives its entries, in order: each has a `key` and a `value`.

<!-- skip -->
```typescript
function (map: Map<K, V>) entries(): List<Entry<K, V>>
```

```typescript
from vex import Decimal
from vex import Entry
from vex import List
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// ["apple at 1.20", "pear at 2.10"]
variable lines: List<String> = prices.entries().map(with = function (entry: Entry<String, Decimal>): String {
  return "${entry.key} at ${entry.value}"
})
```

[Back to Map](#map)

##### equals (Map)

Gives `Boolean.True` when both maps have the same keys, each with an equal value. The order does not matter.

<!-- skip -->
```typescript
function (map: Map<K, V>) equals(value: Map<K, V>): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

variable same: Map<String, Decimal> = [
  "pear": Decimal(value = 2.1),
  "apple": Decimal(value = 1.2)
]

// Boolean.True
variable equal: Boolean = prices.equals(value = same)
```

[Back to Map](#map)

[Back to API](#api)

#### Entry

A key of a [Map](#map) with its value, like `Entry(key = "apple", value = 1.20)`. [entries](#entries-map) gives those of a map, and [to_map](#to_map-list) makes a map from a list of them.

[Back to API](#api)

#### Set

A set holds values without duplicates, like the tags of a product. It starts empty, with what it will hold, or is made from a list with [to_set](#to_set-list), which fails when a value is there twice:

```typescript
from vex import Result
from vex import Set
from vex import String

variable labels: Set<String> = Set<String>().with(value = "new")

// "new" and "sale": unique() drops the second "new", so to_set() cannot fail here
variable tags: Set<String> = match ["new", "sale", "new"].unique().to_set() {
  Result.Ok(set: Set<String>) -> set
  Result.Error -> Set<String>()
}
```

- **Values** are Integer, String, Symbol, Boolean, Decimal, or an [enumerable](#enumerables) whose variants hold no values, like the keys of a [Map](#map). `Decimal(value = 2.5)` and `Decimal(value = 2.50)` are the same value.
- **Order**: the values stay in the order they were added.
- **A set never changes**: `with`, `without`, `union`, `intersection` and `difference` give a new set.
- **An empty set** is written with what it will hold: `Set<String>()`.
- **A value given twice** is never dropped without you saying so: `to_set()` gives a `DuplicateValueError`, and [unique](#unique-list) drops the repeats when that is what you want. `with` a value already there and `union` give each value once, as a set always holds it.

- [length (Set)](#length-set)
- [is_empty (Set)](#is_empty-set)
- [has (Set)](#has-set)
- [with (Set)](#with-set)
- [without (Set)](#without-set)
- [union (Set)](#union-set)
- [intersection (Set)](#intersection-set)
- [difference (Set)](#difference-set)
- [values (Set)](#values-set)
- [equals (Set)](#equals-set)

##### length (Set)

Gives how many values it holds.

<!-- skip -->
```typescript
function (set: Set<T>) length(): Integer
```

```typescript
from vex import Integer
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// 2
variable count: Integer = tags.length()
```

[Back to Set](#set)

##### is_empty (Set)

Gives `Boolean.True` when it holds no value.

<!-- skip -->
```typescript
function (set: Set<T>) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// Boolean.False
variable untagged: Boolean = tags.is_empty()
```

[Back to Set](#set)

##### has (Set)

Gives `Boolean.True` when it holds the value.

<!-- skip -->
```typescript
function (set: Set<T>) has(value: T): Boolean
```

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// Boolean.True
variable on_sale: Boolean = tags.has(value = "sale")
```

[Back to Set](#set)

##### with (Set)

Gives a new set that also holds the value, at the end. A value it already holds changes nothing.

<!-- skip -->
```typescript
function (set: Set<T>) with(value: T): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new", "sale", "gift"
variable more: Set<String> = tags.with(value = "gift")
```

[Back to Set](#set)

##### without (Set)

Gives a new set without the value. A value it does not hold changes nothing.

<!-- skip -->
```typescript
function (set: Set<T>) without(value: T): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new"
variable fewer: Set<String> = tags.without(value = "sale")
```

[Back to Set](#set)

##### union (Set)

Gives a new set with the values of both: its own, then the new ones of the other.

<!-- skip -->
```typescript
function (set: Set<T>) union(value: Set<T>): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new", "sale", "promo"
variable all: Set<String> = tags.union(value = Set<String>().with(value = "sale").with(value = "promo"))
```

[Back to Set](#set)

##### intersection (Set)

Gives a new set with the values both hold, in its own order.

<!-- skip -->
```typescript
function (set: Set<T>) intersection(value: Set<T>): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "sale"
variable shared: Set<String> = tags.intersection(value = Set<String>().with(value = "sale").with(value = "promo"))
```

[Back to Set](#set)

##### difference (Set)

Gives a new set with its values that the other does not hold.

<!-- skip -->
```typescript
function (set: Set<T>) difference(value: Set<T>): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new"
variable only_here: Set<String> = tags.difference(value = Set<String>().with(value = "sale").with(value = "promo"))
```

[Back to Set](#set)

##### values (Set)

Gives its values, in order, as a [List](#list): to use `map`, `filter` and the other functions of a list.

<!-- skip -->
```typescript
function (set: Set<T>) values(): List<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new, sale"
variable shown: String = tags.values().join(separator = ", ")
```

[Back to Set](#set)

##### equals (Set)

Gives `Boolean.True` when both sets hold the same values. The order does not matter.

<!-- skip -->
```typescript
function (set: Set<T>) equals(value: Set<T>): Boolean
```

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// Boolean.True
variable same: Boolean = tags.equals(value = Set<String>().with(value = "sale").with(value = "new"))
```

[Back to Set](#set)

[Back to API](#api)

#### Maybe

A value that can be missing: `Maybe.Some` holds it, and `Maybe.None` says that there is none. A Maybe has no functions: you read it with [match](#conditions). See [Absent values](#absent-values-maybe).

[Back to API](#api)

#### Result

What comes of something that can fail: `Result.Ok` holds the value, and `Result.Error` says why there is none. A Result has no functions: you read it with [match](#conditions), or pass its error on with [try](#error-bubbling-try). See [Errors](#errors-result).

#### Error

The [contract](#contracts) of every error: a type that writes `implements Error` can be the error of a [Result](#result). See [Custom errors](#custom-errors).

- [message (Error)](#message-error)

##### message (Error)

Says what went wrong, in a sentence for whoever reads it.

<!-- skip -->
```typescript
message(): String
```

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

variable largest: Integer = 9223372036854775807

variable said: String = match largest.plus(value = 1) {
  Result.Ok -> "It fits."
  Result.Error(error: OverflowError) -> error.message()
}
```

[Back to Error](#error)

[Back to API](#api)

#### Secret

A Secret holds a value that must not leak, of any type: `Secret(value = password)`. Make one as soon as the value is there, so the rest of the program only sees the Secret.

```typescript
from vex import Secret
from vex import String

variable key: Secret<String> = Secret(value = "blue-falcon-42")
```

- **`reveal()` is the only way to read it.** A Secret has no field, no text and no [JSON](#json) form. A type with a Secret in a field has no JSON form either, to write it or to read it.
- **A failed test does not show it**: `Assert.equal` compares what two Secrets hold, and writes `Secret(value = ...)` in its message.
- **It goes where any value goes**: a field, a list, a task or a channel. It cannot be the key of a Map or a value of a Set.
- **Its memory is filled with zeros after its last use**, in a compiled program. Freed memory keeps its content for a while otherwise, and can end in the file that a crash leaves.

> [!WARNING]
> A Secret protects from accidents, and only the value it holds:
>
> - a secret written in the code is in the file of the program, and in your repository;
> - what the program makes from a revealed value is an ordinary value, like `"${name}:${password}"`. Put it in a Secret too: `Secret(value = "${name}:${password}")`;
> - so is what the secret was taken from, like the text of a whole file when the secret is one of its lines;
> - with [`vexc --run`](#run-a-program) and in the playground, the memory is not filled with zeros.

- [reveal (Secret)](#reveal-secret)
- [equals (Secret)](#equals-secret)

##### reveal (Secret)

Gives the value that the Secret holds.

<!-- skip -->
```typescript
function (secret: Secret<T>) reveal(): T
```

```typescript
from vex import Secret
from vex import String

variable key: Secret<String> = Secret(value = "blue-falcon-42")

// "blue-falcon-42"
variable revealed: String = key.reveal()
```

[Back to Secret](#secret)

##### equals (Secret)

Gives `Boolean.True` when both Secrets hold the same value, with no need to reveal them.

<!-- skip -->
```typescript
function (secret: Secret<T>) equals(value: Secret<T>): Boolean
```

```typescript
from vex import Boolean
from vex import Secret
from vex import String

variable key: Secret<String> = Secret(value = "blue-falcon-42")

// Boolean.False
variable accepted: Boolean = key.equals(value = Secret(value = "blue-falcon-43"))
```

It always reads both values to the end, even when they already differ. So the time it takes does not help anyone to guess the secret, symbol after symbol. This time can still tell the length of a text, how many items a list has, and which type of a [union](#unions) it is.

A Secret holding a `Map` or a `Set` cannot be compared: the time to look for a key would tell which ones are there.

[Back to Secret](#secret)

#### Random

Random values come from the system's secure source, the one used for passwords and keys: there is no seed to guess, and every value is as likely as the others. Each call gives a new value, so none is known while compiling.

```typescript
from vex import Integer
from vex import Random
from vex import Result

variable dice: Integer = match Random.integer(minimum = 1, maximum = 6) {
  Result.Ok(face: Integer) -> face
  Result.Error -> 1
}
```

- **A range holds both its ends**: from `1` to `6` gives each face of a die.
- **A range with no value is an error**, an `EmptyRangeError`: a backwards range is never swapped silently, and the bounds of a Decimal are never rounded. That is why `integer` and `decimal` give a Result.
- **No `await`**: drawing a value does not wait for the outside world.

- [integer (Random)](#integer-random)
- [decimal (Random)](#decimal-random)
- [boolean (Random)](#boolean-random)
- [bytes (Random)](#bytes-random)
- [pick (Random)](#pick-random)
- [shuffle (Random)](#shuffle-random)

##### integer (Random)

Gives an Integer from `minimum` to `maximum`, both included. It fails with an `EmptyRangeError` when `minimum` is above `maximum`.

<!-- skip -->
```typescript
function Random.integer(minimum: Integer, maximum: Integer): Result<Integer, EmptyRangeError>
```

```typescript
from vex import EmptyRangeError
from vex import Integer
from vex import Random
from vex import Result

// 1, 2, 3, 4, 5 or 6
variable dice: Result<Integer, EmptyRangeError> = Random.integer(minimum = 1, maximum = 6)
```

[Back to Random](#random)

##### decimal (Random)

Gives a Decimal with `scale` digits after the dot, from 0 to 18, from `minimum` to `maximum`, both included: with `scale = 2`, from `0` to `10` gives cents. The bounds are never rounded, so the value always lies between them: from `0.005` to `0.019` with `scale = 2` can only give `0.01`.

It fails with a `RandomDecimalError`: an `EmptyRangeError` when no value with that many digits lies between the bounds, like from `0.011` to `0.019` with `scale = 2`, or an `OverflowError` when `scale` is not from 0 to 18, or a value that large does not fit a Decimal with that many digits.

<!-- skip -->
```typescript
function Random.decimal(minimum: Decimal, maximum: Decimal, scale: Integer): Result<Decimal, RandomDecimalError>
```

```typescript
from vex import Decimal
from vex import Random
from vex import RandomDecimalError
from vex import Result

// 0.00, 0.01, ... or 10.00
variable price: Result<Decimal, RandomDecimalError> = Random.decimal(minimum = Decimal(value = 0), maximum = Decimal(value = 10), scale = 2)
```

[Back to Random](#random)

##### boolean (Random)

Gives `Boolean.True` or `Boolean.False`, each half of the time.

<!-- skip -->
```typescript
function Random.boolean(): Boolean
```

```typescript
from vex import Boolean
from vex import Random

// Boolean.True or Boolean.False
variable heads: Boolean = Random.boolean()
```

[Back to Random](#random)

##### bytes (Random)

Gives `length` random [bytes](#bytes), for tokens and keys. It fails with a `NegativeLengthError` when `length` is below 0. A `length` larger than the machine's memory stops the program with `vex: out of memory`: see [Where values live](#where-values-live).

<!-- skip -->
```typescript
function Random.bytes(length: Integer): Result<Bytes, NegativeLengthError>
```

```typescript
from vex import Bytes
from vex import Random
from vex import Result
from vex import String

// 64 hexadecimal digits, like "9f86d081884c7d65..."
variable token: String = match Random.bytes(length = 32) {
  Result.Ok(key: Bytes) -> key.to_hex()
  Result.Error -> ""
}
```

[Back to Random](#random)

##### pick (Random)

Gives one item of the list, each as likely, or `Maybe.None` when the list is empty, like [first](#first-list).

<!-- skip -->
```typescript
function Random.pick(list: List<T>): Maybe<T>
```

```typescript
from vex import Maybe
from vex import Random
from vex import String

// Maybe.Some(value = "Ada"), Maybe.Some(value = "Grace") or Maybe.Some(value = "Linus")
variable winner: Maybe<String> = Random.pick(list = ["Ada", "Grace", "Linus"])
```

[Back to Random](#random)

##### shuffle (Random)

Gives the same items in a random order, every order as likely.

<!-- skip -->
```typescript
function Random.shuffle(list: List<T>): List<T>
```

```typescript
from vex import List
from vex import Random
from vex import String

// ["Grace", "Linus", "Ada"], or any other order
variable order: List<String> = Random.shuffle(list = ["Ada", "Grace", "Linus"])
```

[Back to Random](#random)

#### Duration

A Duration is a length of time, like the pause between two tries: a number, `value`, of a [DurationUnit](#durationunit), `unit`. It is never negative, and holds up to about 292,000 years.

Like a type that [checks its values](#check-at-instantiation-new), a Duration written in the code is checked while compiling, so it gives the Duration directly: `Duration(value = -5, unit = DurationUnit.Seconds)` does not compile. One whose number or unit is known only while the program runs gives a [Result](#result), with a `DurationError`: a `NegativeDurationError` below 0, or an `OverflowError` for a length too long.

<!-- skip -->
```typescript
type Duration {
  value: Integer
  unit: DurationUnit
}
```

```typescript
from vex import Duration
from vex import DurationError
from vex import DurationUnit
from vex import Integer
from vex import Result

variable pause: Duration = Duration(value = 10, unit = DurationUnit.Seconds)

// Known only while the program runs: the result can be an error.
variable minutes: Integer = 5
variable timeout: Result<Duration, DurationError> = Duration(value = minutes, unit = DurationUnit.Minutes)

// 10
variable seconds: Integer = pause.value
```

- **Compared like numbers**: with [equals](#equals-duration), [is_less_than](#is_less_than-duration) and [is_greater_than](#is_greater_than-duration), whatever their units: `Duration(value = 1, unit = DurationUnit.Minutes)` equals `Duration(value = 60, unit = DurationUnit.Seconds)`.
- **Added and taken away**: with [plus](#plus-duration) and [minus](#minus-duration), in the smaller of the two units, so nothing is lost.
- **Inside `"${...}"`**: `1 min 30 s`, as [to_string](#to_string-duration) writes it.
- **No limit**: [Duration.forever()](#forever-duration) is the longest one.
- **No unit for days**: on the day the clocks change, a day has 23 or 25 hours. Days, weeks, months and years are a [Period](#period).

- [forever (Duration)](#forever-duration)
- [to_microseconds (Duration)](#to_microseconds-duration)
- [equals (Duration)](#equals-duration)
- [is_less_than (Duration)](#is_less_than-duration)
- [is_greater_than (Duration)](#is_greater_than-duration)
- [plus (Duration)](#plus-duration)
- [minus (Duration)](#minus-duration)
- [to_string (Duration)](#to_string-duration)

##### forever (Duration)

Gives the longest duration there is, about 292,000 years. As a limit, it means that there is none: a `within` that waits forever then shows in the code.

<!-- skip -->
```typescript
function Duration.forever(): Duration
```

```typescript
from vex import Channel
from vex import Duration
from vex import Integer
from vex import Result
from vex import String
from vex import TimeoutError

type Room {
  name: String
}

// Waits for people as long as the program runs.
async function (room: Room) next(inbox: Channel<Integer>): Result<Integer, TimeoutError> {
  return await inbox.receive(within = Duration.forever())
}
```

[Back to Duration](#duration)

##### to_microseconds (Duration)

Gives the number of microseconds, the smallest unit, so nothing is ever dropped.

<!-- skip -->
```typescript
function (duration: Duration) to_microseconds(): Integer
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer

// 90000000
variable microseconds: Integer = Duration(value = 90, unit = DurationUnit.Seconds).to_microseconds()
```

[Back to Duration](#duration)

##### equals (Duration)

Tells whether two durations are as long.

<!-- skip -->
```typescript
function (duration: Duration) equals(value: Duration): Boolean
```

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit

// Boolean.True
variable same: Boolean = Duration(value = 1, unit = DurationUnit.Hours).equals(value = Duration(value = 60, unit = DurationUnit.Minutes))
```

[Back to Duration](#duration)

##### is_less_than (Duration)

Tells whether the duration is shorter than `value`.

<!-- skip -->
```typescript
function (duration: Duration) is_less_than(value: Duration): Boolean
```

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit

// Boolean.True
variable quick: Boolean = Duration(value = 800, unit = DurationUnit.Milliseconds).is_less_than(value = Duration(value = 1, unit = DurationUnit.Seconds))
```

[Back to Duration](#duration)

##### is_greater_than (Duration)

Tells whether the duration is longer than `value`.

<!-- skip -->
```typescript
function (duration: Duration) is_greater_than(value: Duration): Boolean
```

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit

// Boolean.False
variable slow: Boolean = Duration(value = 2, unit = DurationUnit.Seconds).is_greater_than(value = Duration(value = 1, unit = DurationUnit.Minutes))
```

[Back to Duration](#duration)

##### plus (Duration)

Adds a duration. The result has the smaller of the two units, so nothing is lost. It fails with an `OverflowError` over 292,000 years.

<!-- skip -->
```typescript
function (duration: Duration) plus(value: Duration): Result<Duration, OverflowError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import OverflowError
from vex import Result

variable meeting: Duration = Duration(value = 1, unit = DurationUnit.Hours)

// Result.Ok(value = Duration(value = 90, unit = DurationUnit.Minutes))
variable longer: Result<Duration, OverflowError> = meeting.plus(value = Duration(value = 30, unit = DurationUnit.Minutes))
```

> [!TIP]
> To double a duration, add it to itself: `pause.plus(value = pause)`.

[Back to Duration](#duration)

##### minus (Duration)

Takes a duration away. The result has the smaller of the two units, so nothing is lost. A duration is never negative: it fails with a `NegativeDurationError` when `value` is longer.

<!-- skip -->
```typescript
function (duration: Duration) minus(value: Duration): Result<Duration, NegativeDurationError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import NegativeDurationError
from vex import Result

variable limit: Duration = Duration(value = 2, unit = DurationUnit.Seconds)

// Result.Ok(value = Duration(value = 1750, unit = DurationUnit.Milliseconds))
variable left: Result<Duration, NegativeDurationError> = limit.minus(value = Duration(value = 250, unit = DurationUnit.Milliseconds))
```

[Back to Duration](#duration)

##### to_string (Duration)

Gives the duration as people read it: `250 ms`, `1 min 30 s`, `2 h 0 min 5 s`. It goes from the largest unit there is to the smallest, and nothing is rounded. A duration of 0 is `0 s`. Inside `"${...}"`, it is called for you.

The text tells the length, and not how it was written: `Duration(value = 90, unit = DurationUnit.Seconds)` gives `1 min 30 s`. For a number of one unit, use [to_microseconds](#to_microseconds-duration).

<!-- skip -->
```typescript
function (duration: Duration) to_string(): String
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import String

// "1 s 500 ms"
variable text: String = Duration(value = 1500, unit = DurationUnit.Milliseconds).to_string()
```

[Back to Duration](#duration)

[Back to API](#api)

#### DurationUnit

An enumerable of the units of a [Duration](#duration): `DurationUnit.Microseconds`, `Milliseconds`, `Seconds`, `Minutes` and `Hours`.

[Back to API](#api)

#### Clock

Clock gives the program the time. [now](#now-clock) says what time it is. [stopwatch](#stopwatch-clock) measures how long something takes. [sleep](#sleep-clock) pauses the task that calls it for a [Duration](#duration), and the other tasks go on meanwhile, so the program never blocks.

```typescript
platform console

from vex import Boolean
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result

async function (seconds: Integer) countdown(): Result<Nothing, OutputError> {
  try await Output.log(message = "${seconds}")
  await Clock.sleep(duration = Duration(value = 1, unit = DurationUnit.Seconds))

  return match seconds.minus(value = 1) {
    Result.Ok(next: Integer) -> match next.is_greater_than(value = 0) {
      Boolean.True -> {
        return again await next.countdown()
      }
      Boolean.False -> await Output.log(message = "liftoff")
    }
    Result.Error -> Result.Ok
  }
}

return match await 3.countdown() {
  Result.Ok -> 0
  Result.Error -> 1
}
```

A task sleeping 500 milliseconds goes on after 500 milliseconds or a little more, never sooner, once the tasks running then have waited, or given the others [a turn](#tasks).

Clock's functions cannot fail, so none of them gives a Result or needs `try`.

> [!NOTE]
> A sleep of **0** waits for nothing, but still lets the other tasks go first.

> [!NOTE]
> In the playground, the page stays responsive while a program sleeps, and Stop ends it.

- [now (Clock)](#now-clock)
- [sleep (Clock)](#sleep-clock)
- [stopwatch (Clock)](#stopwatch-clock)

##### now (Clock)

Gives the [Instant](#instant) the clock of the computer shows, in microseconds. This clock can be corrected at any time, even backwards: two calls can give the same instant, or an earlier one. Like [Random](#random), it changes at each run, so a `new` checked while compiling cannot use it.

To measure how long something takes, use a [stopwatch](#stopwatch-clock) instead: it does not follow this clock, so a correction changes nothing.

<!-- skip -->
```typescript
function Clock.now(): Instant
```

```typescript
from vex import Clock
from vex import Instant
from vex import String

variable now: Instant = Clock.now()

// Like 2026-12-28T09:30:00.123456Z
variable text: String = now.to_string()
```

[Back to Clock](#clock)

##### sleep (Clock)

Waits for `duration`, while the other tasks go on.

<!-- skip -->
```typescript
async function Clock.sleep(duration: Duration): Nothing
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit

await Clock.sleep(duration = Duration(value = 250, unit = DurationUnit.Milliseconds))
```

[Back to Clock](#clock)

##### stopwatch (Clock)

Starts a [Stopwatch](#stopwatch), which tells how long ago it started. Like [now](#now-clock), it changes at each run, so a `new` checked while compiling cannot use it.

<!-- skip -->
```typescript
function Clock.stopwatch(): Stopwatch
```

```typescript
from vex import Clock
from vex import Stopwatch

variable stopwatch: Stopwatch = Clock.stopwatch()
```

[Back to Clock](#clock)

[Back to API](#api)

#### Stopwatch

A Stopwatch measures how long something takes. [Clock.stopwatch](#stopwatch-clock) makes one, already started, and [elapsed](#elapsed-stopwatch) reads it.

A Stopwatch never goes back, as it does not follow the clock of the computer, which can be corrected at any time, even backwards. So it is right where two calls to [Clock.now](#now-clock) can be wrong.

Each call to `stopwatch.elapsed()` gives the time since the stopwatch started.

> [!NOTE]
> A Stopwatch cannot be compared, has no text and no JSON form: its `elapsed()` has a text.

> [!WARNING]
> While the computer is **suspended**, a stopwatch goes on with macOS, and not with Linux.

- [elapsed (Stopwatch)](#elapsed-stopwatch)

##### elapsed (Stopwatch)

Gives the [Duration](#duration) since the stopwatch started, in microseconds.

<!-- skip -->
```typescript
function (stopwatch: Stopwatch) elapsed(): Duration
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Stopwatch

variable stopwatch: Stopwatch = Clock.stopwatch()

await Clock.sleep(duration = Duration(value = 20, unit = DurationUnit.Milliseconds))

// At least 20 milliseconds
variable took: Duration = stopwatch.elapsed()
```

[Back to Stopwatch](#stopwatch)

[Back to API](#api)

#### Instant

An Instant is a point in time, the same everywhere. [Clock.now](#now-clock) gives one, a text too with [to_instant](#to_instant-string), and so does a [DateTime](#datetime) with its timezone. It goes from 0001-01-02 to 9999-12-30, one day less than a [Date](#date) at each end, so what it shows is a date in every timezone. See [Dates and times](#dates-and-times).

- [to_date_time (Instant)](#to_date_time-instant)
- [plus (Instant)](#plus-instant)
- [minus (Instant)](#minus-instant)
- [duration_since (Instant)](#duration_since-instant)
- [is_before (Instant)](#is_before-instant)
- [is_after (Instant)](#is_after-instant)
- [equals (Instant)](#equals-instant)
- [to_string (Instant)](#to_string-instant)
- [to_instant (String)](#to_instant-string)

##### to_date_time (Instant)

Gives what a calendar and a clock show in a [Timezone](#timezone), at this instant.

<!-- skip -->
```typescript
function (instant: Instant) to_date_time(timezone: Timezone): DateTime
```

```typescript
from vex import Clock
from vex import DateTime
from vex import Timezone

// What clocks show in New York now
variable shown: DateTime = Clock.now().to_date_time(timezone = Timezone.AmericaNewYork)
```

[Back to Instant](#instant)

##### plus (Instant)

Gives the instant a [Duration](#duration) later. It fails with an `OverflowError` after the year 9999.

<!-- skip -->
```typescript
function (instant: Instant) plus(value: Duration): Result<Instant, OverflowError>
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Instant
from vex import OverflowError
from vex import Result

// In half an hour
variable session_end: Result<Instant, OverflowError> = Clock.now().plus(value = Duration(value = 30, unit = DurationUnit.Minutes))
```

[Back to Instant](#instant)

##### minus (Instant)

Gives the instant a [Duration](#duration) earlier. It fails with an `OverflowError` before the year 1.

<!-- skip -->
```typescript
function (instant: Instant) minus(value: Duration): Result<Instant, OverflowError>
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Instant
from vex import OverflowError
from vex import Result

// An hour ago
variable start: Result<Instant, OverflowError> = Clock.now().minus(value = Duration(value = 1, unit = DurationUnit.Hours))
```

[Back to Instant](#instant)

##### duration_since (Instant)

Gives the [Duration](#duration) from `value` to this instant, in microseconds. It fails with a `NegativeDurationError` when `value` is later. To measure how long something takes, use a [Stopwatch](#stopwatch), which a correction of the clock does not change.

<!-- skip -->
```typescript
function (instant: Instant) duration_since(value: Instant): Result<Duration, NegativeDurationError>
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Instant
from vex import NegativeDurationError
from vex import Result

variable start: Instant = Clock.now()

await Clock.sleep(duration = Duration(value = 20, unit = DurationUnit.Milliseconds))

// A little more than 20 milliseconds, unless the clock was corrected meanwhile
variable elapsed: Result<Duration, NegativeDurationError> = Clock.now().duration_since(value = start)
```

[Back to Instant](#instant)

##### is_before (Instant)

Tells whether the instant is earlier than `value`.

<!-- skip -->
```typescript
function (instant: Instant) is_before(value: Instant): Boolean
```

```typescript
from vex import Boolean
from vex import Clock
from vex import Instant

type Session {
  end: Instant
}

function (session: Session) is_open(): Boolean {
  return Clock.now().is_before(value = session.end)
}
```

[Back to Instant](#instant)

##### is_after (Instant)

Tells whether the instant is later than `value`.

<!-- skip -->
```typescript
function (instant: Instant) is_after(value: Instant): Boolean
```

```typescript
from vex import Boolean
from vex import Clock
from vex import Instant

type Session {
  end: Instant
}

function (session: Session) is_over(): Boolean {
  return Clock.now().is_after(value = session.end)
}
```

[Back to Instant](#instant)

##### equals (Instant)

Tells whether both are the same instant.

<!-- skip -->
```typescript
function (instant: Instant) equals(value: Instant): Boolean
```

```typescript
from vex import Boolean
from vex import Clock
from vex import Instant

variable now: Instant = Clock.now()

// Boolean.True
variable same: Boolean = now.equals(value = now)
```

[Back to Instant](#instant)

##### to_string (Instant)

Gives the ISO 8601 text, with a `Z`: it is the time of UTC. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (instant: Instant) to_string(): String
```

```typescript
from vex import Clock
from vex import String

// Like 2026-12-28T09:30:00.123456Z
variable text: String = Clock.now().to_string()
```

[Back to Instant](#instant)

##### to_instant (String)

Reads an ISO 8601 text that ends with `Z`, or says how far it is from UTC, like `+01:00`. With neither, it is a `ConversionError`: it could be anywhere.

<!-- skip -->
```typescript
function (text: String) to_instant(): Result<Instant, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Instant
from vex import Result
from vex import String

// Both are the same instant.
variable utc: Instant = "2026-12-28T09:30:00Z".to_instant()
variable paris: Instant = "2026-12-28T10:30:00+01:00".to_instant()

// Result.Error(value = ConversionError())
variable typed: String = "2026-12-28T09:30:00"
variable nowhere: Result<Instant, ConversionError> = typed.to_instant()
```

[Back to Instant](#instant)

[Back to API](#api)

#### DateTime

A DateTime is a [Date](#date) and a [Time](#time), with no timezone: what a calendar and a clock show in one place. It is not a point in time until [to_instant](#to_instant-datetime) says where.

<!-- skip -->
```typescript
type DateTime {
  date: Date
  time: Time
}
```

```typescript
from vex import Date
from vex import DateTime
from vex import Integer
from vex import Month
from vex import Time

variable appointment: DateTime = DateTime(
  date = Date(year = 2026, month = Month.December, day = 28),
  time = Time(hour = 9, minute = 30, second = 0)
)

// 9
variable hour: Integer = appointment.time.hour
```

It has no `is_before`: on the night when 2:30 comes twice, it could be wrong. Compare the instants.


- [to_instant (DateTime)](#to_instant-datetime)
- [to_string (DateTime)](#to_string-datetime)
- [to_date_time (String)](#to_date_time-string)

##### to_instant (DateTime)

Gives the [Instant](#instant) when clocks show this in a [Timezone](#timezone). It fails with a `LocalTimeError` when they never do, or do it twice: see [When the clocks change](#when-the-clocks-change).

<!-- skip -->
```typescript
function (date_time: DateTime) to_instant(timezone: Timezone): Result<Instant, LocalTimeError>
```

```typescript
from vex import Date
from vex import DateTime
from vex import Instant
from vex import LocalTimeError
from vex import Month
from vex import Result
from vex import Time
from vex import Timezone

variable noon: DateTime = DateTime(
  date = Date(year = 2026, month = Month.July, day = 14),
  time = Time(hour = 12, minute = 0, second = 0)
)

// 2026-07-14T10:00:00Z
variable in_paris: Result<Instant, LocalTimeError> = noon.to_instant(timezone = Timezone.EuropeParis)
```

[Back to DateTime](#datetime)

##### to_string (DateTime)

Gives the ISO 8601 text. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (date_time: DateTime) to_string(): String
```

```typescript
from vex import Clock
from vex import String
from vex import Timezone

// Like 2026-12-28T10:30:00.123456
variable text: String = Clock.now().to_date_time(timezone = Timezone.EuropeParis).to_string()
```

[Back to DateTime](#datetime)

##### to_date_time (String)

Reads an ISO 8601 text with no timezone. Any other text is a `ConversionError`, also one that ends with `Z`: it is an [Instant](#instant).

<!-- skip -->
```typescript
function (text: String) to_date_time(): Result<DateTime, ConversionError>
```

```typescript
from vex import ConversionError
from vex import DateTime
from vex import Result
from vex import String

variable appointment: DateTime = "2026-12-28T09:30:00".to_date_time()

// Result.Error(value = ConversionError())
variable typed: String = "2026-12-28 09:30"
variable other: Result<DateTime, ConversionError> = typed.to_date_time()
```

[Back to DateTime](#datetime)

[Back to API](#api)

#### Date

A Date is a day of the calendar, with no hour and no timezone. The year goes from 1 to 9999, the month is a [Month](#month), and the day is a number.

Like a type that [checks its values](#check-at-instantiation-new), a Date written in the code is checked while compiling, so it gives the Date directly: 30 February does not compile. One with a number known only while the program runs gives a [Result](#result), with an `InvalidDateError`.

<!-- skip -->
```typescript
type Date {
  year: Integer
  month: Month
  day: Integer
}
```

```typescript
from vex import Date
from vex import Integer
from vex import InvalidDateError
from vex import Month
from vex import Result

variable release: Date = Date(year = 2026, month = Month.December, day = 28)

// Known only while the program runs: the result can be an error.
variable year: Integer = 2027
variable leap_day: Result<Date, InvalidDateError> = Date(year = year, month = Month.February, day = 29)

// 28
variable day: Integer = release.day
```

Dates are compared with `equals`, [is_before](#is_before-date) and [is_after](#is_after-date).


- [weekday (Date)](#weekday-date)
- [plus (Date)](#plus-date)
- [minus (Date)](#minus-date)
- [is_before (Date)](#is_before-date)
- [is_after (Date)](#is_after-date)
- [to_string (Date)](#to_string-date)
- [to_date (String)](#to_date-string)

##### weekday (Date)

Gives the day of the week.

<!-- skip -->
```typescript
function (date: Date) weekday(): Weekday
```

```typescript
from vex import Date
from vex import Month
from vex import Weekday

// Weekday.Monday
variable weekday: Weekday = Date(year = 2026, month = Month.December, day = 28).weekday()
```

[Back to Date](#date)

##### plus (Date)

Gives the date a [Period](#period) later. It fails with a `PeriodError`: a `MissingDayError` when the month has no such day, or an `OverflowError` after the year 9999. See [Days, months and years](#days-months-and-years).

<!-- skip -->
```typescript
function (date: Date) plus(value: Period): Result<Date, PeriodError>
```

```typescript
from vex import Date
from vex import Month
from vex import Period
from vex import PeriodError
from vex import PeriodUnit
from vex import Result

variable sent: Date = Date(year = 2026, month = Month.December, day = 28)

// 2027-01-11
variable due: Result<Date, PeriodError> = sent.plus(value = Period(value = 2, unit = PeriodUnit.Weeks))
```

[Back to Date](#date)

##### minus (Date)

Gives the date a [Period](#period) earlier. It fails like [plus](#plus-date), with an `OverflowError` before the year 1.

<!-- skip -->
```typescript
function (date: Date) minus(value: Period): Result<Date, PeriodError>
```

```typescript
from vex import Date
from vex import Month
from vex import Period
from vex import PeriodError
from vex import PeriodUnit
from vex import Result

variable due: Date = Date(year = 2027, month = Month.January, day = 1)

// 2026-12-31
variable day_before: Result<Date, PeriodError> = due.minus(value = Period(value = 1, unit = PeriodUnit.Days))
```

[Back to Date](#date)

##### is_before (Date)

Tells whether the date is earlier than `value`.

<!-- skip -->
```typescript
function (date: Date) is_before(value: Date): Boolean
```

```typescript
from vex import Boolean
from vex import Date
from vex import Month

variable release: Date = Date(year = 2026, month = Month.December, day = 28)

// Boolean.True
variable is_old: Boolean = release.is_before(value = Date(year = 2027, month = Month.January, day = 1))
```

[Back to Date](#date)

##### is_after (Date)

Tells whether the date is later than `value`.

<!-- skip -->
```typescript
function (date: Date) is_after(value: Date): Boolean
```

```typescript
from vex import Boolean
from vex import Date
from vex import Month

variable release: Date = Date(year = 2026, month = Month.December, day = 28)

// Boolean.False
variable is_recent: Boolean = release.is_after(value = Date(year = 2027, month = Month.January, day = 1))
```

[Back to Date](#date)

##### to_string (Date)

Gives the ISO 8601 text. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (date: Date) to_string(): String
```

```typescript
from vex import Date
from vex import Month
from vex import String

// 2026-12-28
variable text: String = Date(year = 2026, month = Month.December, day = 28).to_string()
```

[Back to Date](#date)

##### to_date (String)

Reads an ISO 8601 text: four digits for the year, two for the month and the day. Any other text is a `ConversionError`, and so is a date that does not exist.

<!-- skip -->
```typescript
function (text: String) to_date(): Result<Date, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Date
from vex import Result
from vex import String

variable birthday: Date = "1990-02-28".to_date()

// Result.Error(value = ConversionError())
variable typed: String = "1990-02-30"
variable missing: Result<Date, ConversionError> = typed.to_date()
```

[Back to Date](#date)

[Back to API](#api)

#### Time

A Time is what a clock shows, with no date and no timezone: an hour from 0 to 23, a minute and a second from 0 to 59, and a microsecond from 0 to 999,999. Leap seconds are not there, like in most systems: `23:59:60` is refused.

A Time written in the code is checked while compiling, like a [Date](#date). One with a number known only while the program runs gives a [Result](#result), with an `InvalidTimeError`.

<!-- skip -->
```typescript
type Time {
  hour: Integer
  minute: Integer
  second: Integer
  microsecond: Integer = 0
}
```

```typescript
from vex import Integer
from vex import Time

// Its microsecond is 0
variable opening: Time = Time(hour = 9, minute = 30, second = 0)

// 30
variable minute: Integer = opening.minute
```

Times are compared with `equals`, [is_before](#is_before-time) and [is_after](#is_after-time).


- [is_before (Time)](#is_before-time)
- [is_after (Time)](#is_after-time)
- [to_string (Time)](#to_string-time)
- [to_time (String)](#to_time-string)

##### is_before (Time)

Tells whether the time is earlier in the day than `value`.

<!-- skip -->
```typescript
function (time: Time) is_before(value: Time): Boolean
```

```typescript
from vex import Boolean
from vex import Time

variable opening: Time = Time(hour = 9, minute = 30, second = 0)

// Boolean.True
variable in_the_morning: Boolean = opening.is_before(value = Time(hour = 12, minute = 0, second = 0))
```

[Back to Time](#time)

##### is_after (Time)

Tells whether the time is later in the day than `value`.

<!-- skip -->
```typescript
function (time: Time) is_after(value: Time): Boolean
```

```typescript
from vex import Boolean
from vex import Time

variable closing: Time = Time(hour = 19, minute = 0, second = 0)

// Boolean.True
variable in_the_afternoon: Boolean = closing.is_after(value = Time(hour = 12, minute = 0, second = 0))
```

[Back to Time](#time)

##### to_string (Time)

Gives the ISO 8601 text, with microseconds only when there are some. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (time: Time) to_string(): String
```

```typescript
from vex import String
from vex import Time

// 09:30:00
variable text: String = Time(hour = 9, minute = 30, second = 0).to_string()
```

[Back to Time](#time)

##### to_time (String)

Reads an ISO 8601 text, with its seconds, and one to six digits after them or none. Any other text is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_time(): Result<Time, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Result
from vex import String
from vex import Time

variable opening: Time = "09:30:00".to_time()

// 09:30:00.250000
variable precise: Time = "09:30:00.25".to_time()

// Result.Error(value = ConversionError())
variable typed: String = "9:30"
variable closing: Result<Time, ConversionError> = typed.to_time()
```

[Back to Time](#time)

[Back to API](#api)

#### Period

A Period is a number of days, weeks, months or years, to move a [Date](#date) with [plus](#plus-date) and [minus](#minus-date). It is never negative: `Period(value = -1, unit = PeriodUnit.Days)` does not compile. One with a number known only while the program runs gives a [Result](#result), with a `NegativePeriodError`.

<!-- skip -->
```typescript
type Period {
  value: Integer
  unit: PeriodUnit
}
```

```typescript
from vex import Integer
from vex import NegativePeriodError
from vex import Period
from vex import PeriodUnit
from vex import Result

variable trial: Period = Period(value = 14, unit = PeriodUnit.Days)

// Known only while the program runs: the result can be an error.
variable months: Integer = 3
variable engagement: Result<Period, NegativePeriodError> = Period(value = months, unit = PeriodUnit.Months)
```

Two periods are equal when they have the same number and the same unit: 7 days do not equal 1 week, and a month has no number of days to compare.


[Back to API](#api)

#### PeriodUnit

An enumerable of the units of a [Period](#period): `PeriodUnit.Days`, `Weeks`, `Months` and `Years`.

[Back to API](#api)

#### Month

An enumerable of the months, from `Month.January` to `Month.December`, so a wrong one does not compile.

- [to_number (Month)](#to_number-month)
- [to_month (Integer)](#to_month-integer)

##### to_number (Month)

Gives the number of the month, from 1 to 12.

<!-- skip -->
```typescript
function (month: Month) to_number(): Integer
```

```typescript
from vex import Integer
from vex import Month

// 12
variable number: Integer = Month.December.to_number()
```

[Back to Month](#month)

##### to_month (Integer)

Gives the month of a number, or a `ConversionError` when it is not from 1 to 12.

<!-- skip -->
```typescript
function (number: Integer) to_month(): Result<Month, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Integer
from vex import Month
from vex import Result

variable typed: Integer = 12

// Result.Ok(value = Month.December)
variable month: Result<Month, ConversionError> = typed.to_month()
```

[Back to Month](#month)

[Back to API](#api)

#### Weekday

An enumerable of the days of the week, from `Weekday.Monday` to `Weekday.Sunday`. A [Date](#date) gives its own with [weekday](#weekday-date).

[Back to API](#api)

#### Timezone

An enumerable of the places of the [IANA database](https://www.iana.org/time-zones), which says what their clocks did since the 19th century, and the rules they follow now. A variant is the name of the place without `/`, `_` and `-`: `Europe/Paris` is `Timezone.EuropeParis`, and `America/New_York` is `Timezone.AmericaNewYork`.

- **`Timezone.Utc` is the only one that is not a place.** Names like `Etc/GMT+1`, `EST` and `Japan` are left out.
- **The rules can change**, when a country decides so. They come with `vexc`, from version 2026f of the database: a newer `vexc` brings the new ones, once the program is compiled again.

- [name (Timezone)](#name-timezone)
- [to_timezone (String)](#to_timezone-string)

##### name (Timezone)

Gives the name in the IANA database, to show it or to give it to another program.

<!-- skip -->
```typescript
function (timezone: Timezone) name(): String
```

```typescript
from vex import String
from vex import Timezone

// America/New_York
variable name: String = Timezone.AmericaNewYork.name()
```

[Back to Timezone](#timezone)

##### to_timezone (String)

Reads a name of the IANA database, written exactly the same way. Any other text is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_timezone(): Result<Timezone, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Result
from vex import String
from vex import Timezone

variable name: String = "Europe/Paris"

// Result.Ok(value = Timezone.EuropeParis)
variable timezone: Result<Timezone, ConversionError> = name.to_timezone()
```

[Back to Timezone](#timezone)

[Back to API](#api)

#### Task

A function that runs while the program goes on, started with `spawn`. `await` gives what the function gave: see [Tasks](#tasks).

- [all (Task)](#all-task)

##### all (Task)

Waits for every task of a list, and gives what each one gave, in the order of the list.

<!-- skip -->
```typescript
async function (tasks: List<Task<T>>) all(): List<T>
```

[Back to Task](#task)

[Back to API](#api)

#### Channel

A Channel is the receiving end of a channel, which carries values from task to task: see [Channels](#channels). `Channel<T>(capacity = ...)` makes one, holding up to that many values not received yet, a number written in the code, at least 1. It is only the type of a variable, or of a parameter of a function with a name.

```typescript
from vex import Channel
from vex import String

variable inbox: Channel<String> = Channel<String>(capacity = 16)
```

- [receive (Channel)](#receive-channel)
- [sender (Channel)](#sender-channel)

##### receive (Channel)

Waits for the oldest value sent, up to `within`, and takes it out of the channel. Fails with a `TimeoutError` once no value came within that time, and leaves the channel as it was: see [Timeouts](#timeouts).

<!-- skip -->
```typescript
async function (channel: Channel<T>) receive(within: Duration = Duration(value = 30, unit = DurationUnit.Seconds)): Result<T, TimeoutError>
```

```typescript
from vex import Channel
from vex import Duration
from vex import DurationUnit
from vex import Nothing
from vex import Result
from vex import Sender
from vex import String
from vex import TimeoutError

variable inbox: Channel<String> = Channel<String>(capacity = 16)
variable to_inbox: Sender<String> = inbox.sender()
variable sent: Result<Nothing, TimeoutError> = await to_inbox.send(value = "hello", within = Duration(value = 1, unit = DurationUnit.Seconds))

// Result.Ok(value = "hello")
variable first: Result<String, TimeoutError> = await inbox.receive(within = Duration(value = 1, unit = DurationUnit.Seconds))

// A second later: a TimeoutError, "Nothing was received within 1000 milliseconds."
variable second: Result<String, TimeoutError> = await inbox.receive(within = Duration(value = 1, unit = DurationUnit.Seconds))
```

[Back to Channel](#channel)

##### sender (Channel)

Gives a [Sender](#sender) of the channel, to give the tasks that send to it.

<!-- skip -->
```typescript
function (channel: Channel<T>) sender(): Sender<T>
```

```typescript
from vex import Channel
from vex import Sender
from vex import String

variable inbox: Channel<String> = Channel<String>(capacity = 16)
variable to_inbox: Sender<String> = inbox.sender()
```

[Back to Channel](#channel)

[Back to API](#api)

#### Sender

A Sender sends values to a channel, from [sender (Channel)](#sender-channel). It is a value like any other: it goes in a field, a list or a message, and in anonymous functions. See [Channels](#channels).

- [send (Sender)](#send-sender)

##### send (Sender)

Puts a value in the channel, after the ones sent before. When the channel is full, it waits until a value was received, up to `within`. Fails with a `TimeoutError` once the channel stayed full that long: the value is then freed, not sent, and the channel stays as it was. See [Timeouts](#timeouts).

<!-- skip -->
```typescript
async function (sender: Sender<T>) send(value: T, within: Duration = Duration(value = 30, unit = DurationUnit.Seconds)): Result<Nothing, TimeoutError>
```

```typescript
from vex import Channel
from vex import Duration
from vex import DurationUnit
from vex import Nothing
from vex import Result
from vex import Sender
from vex import String
from vex import TimeoutError

variable inbox: Channel<String> = Channel<String>(capacity = 16)
variable to_inbox: Sender<String> = inbox.sender()

// Result.Ok: the channel had room
variable sent: Result<Nothing, TimeoutError> = await to_inbox.send(value = "hello", within = Duration(value = 1, unit = DurationUnit.Seconds))
```

[Back to Sender](#sender)

[Back to API](#api)

#### Path

A Path says where a file or a folder is, like `src/main.vex`. [File](#file) and [Directory](#directory) take a Path, never a String, so a path is checked once, when it is made.

A path written in the code is checked while compiling, like `Bytes(value = [...])`, so it cannot fail: it is not empty, and none of its parts is empty, so it has no `//` and does not end with `/` (except `/` alone, the root).

```typescript
from vex import Path

variable ignored: Path = Path(value = "src/.gitignore")
```

A path known only while the program runs is made with [to_path](#to_path-string) on a String, [to_path](#to_path-list) on a list of parts, or [Path.from_parts](#from_parts-path), which give a Result. Whether a file or a folder is there is not checked then: only when a [File](#file) or a [Directory](#directory) uses the path.

A relative path, like `notes.txt`, starts from the folder the program runs from (its working directory). `.` and `..` are parts like the others: they are given to the system as they are.

A Path goes inside `"${...}"`.

- [from_parts (Path)](#from_parts-path)
- [to_path (String)](#to_path-string)
- [to_path (List)](#to_path-list)
- [join (Path)](#join-path)
- [equals (Path)](#equals-path)
- [to_string (Path)](#to_string-path)

##### from_parts (Path)

Makes a path from its parts, called on the type itself. It fails with an `InvalidPathError` when there is no part, or when a part is empty or holds a `/`.

<!-- skip -->
```typescript
function Path.from_parts(parts: List<String>): Result<Path, InvalidPathError>
```

```typescript
from vex import InvalidPathError
from vex import Path
from vex import Result

// Result.Ok(value = Path(value = "tests/examples/booleans.expected"))
variable expected: Result<Path, InvalidPathError> = Path.from_parts(parts = ["tests", "examples", "booleans.expected"])
```

[Back to Path](#path)

##### to_path (String)

Makes a path from a text. It fails with an `InvalidPathError` when the text is empty, has an empty part, like `a//b`, or ends with `/`.

<!-- skip -->
```typescript
function (text: String) to_path(): Result<Path, InvalidPathError>
```

```typescript
from vex import InvalidPathError
from vex import Path
from vex import Result
from vex import String

variable name: String = "invoices"

// Result.Ok(value = Path(value = "invoices/2026.csv"))
variable invoices: Result<Path, InvalidPathError> = "${name}/2026.csv".to_path()

// Result.Error(value = InvalidPathError())
variable doubled: Result<Path, InvalidPathError> = "${name}//2026.csv".to_path()
```

[Back to Path](#path)

##### to_path (List)

Makes a path from a list of parts, like [Path.from_parts](#from_parts-path). Only a `List<String>` has it.

<!-- skip -->
```typescript
function (parts: List<String>) to_path(): Result<Path, InvalidPathError>
```

```typescript
from vex import InvalidPathError
from vex import Path
from vex import Result

// Result.Ok(value = Path(value = "tests/examples/booleans.expected"))
variable expected: Result<Path, InvalidPathError> = ["tests", "examples", "booleans.expected"].to_path()
```

[Back to Path](#path)

##### join (Path)

Gives the path with one more part at its end. It fails with an `InvalidPathError` when the part is empty or holds a `/`: to add several parts, join each one.

<!-- skip -->
```typescript
function (path: Path) join(part: String): Result<Path, InvalidPathError>
```

```typescript
from vex import InvalidPathError
from vex import Path
from vex import Result

variable folder: Path = Path(value = "invoices")

// Result.Ok(value = Path(value = "invoices/2026.csv"))
variable invoice: Result<Path, InvalidPathError> = folder.join(part = "2026.csv")
```

[Back to Path](#path)

##### equals (Path)

Checks that two paths are written the same. It does not look at the disk: `a/../b` and `b` are different paths.

<!-- skip -->
```typescript
function (path: Path) equals(value: Path): Boolean
```

```typescript
from vex import Boolean
from vex import Path

// Boolean.True
variable same: Boolean = Path(value = "src/main.vex").equals(value = Path(value = "src/main.vex"))
```

[Back to Path](#path)

##### to_string (Path)

Gives the path as a text.

<!-- skip -->
```typescript
function (path: Path) to_string(): String
```

```typescript
from vex import Path
from vex import String

// "src/main.vex"
variable text: String = Path(value = "src/main.vex").to_string()
```

[Back to Path](#path)

#### File

A File names a file by its [Path](#path): `File(path = Path(value = "notes.txt"))`. Making one reads nothing, so it never fails: each function says what it does with the file, when it is called.

Each function reading or changing the disk is async: it is called with `await`, like [Output.log](#log-output). Each one that can fail gives a Result whose error is a union of only what can happen to it, like `FileContentError` for [content](#content-file), so a match lists every case and no more. See [File and folder errors](#file-and-folder-errors).

```typescript
platform console

from vex import File
from vex import FileContentError
from vex import Output
from vex import Path
from vex import Result
from vex import String

variable notes: File = File(path = Path(value = "notes.txt"))

variable text: String = match await notes.content() {
  Result.Ok(content: String) -> content
  Result.Error(error: FileContentError) -> error.message()
}

return match await Output.log(message = text) {
  Result.Ok -> 0
  Result.Error -> 1
}
```

Writing has three functions, and none does what another does: [create](#create-file) makes a new file, [overwrite](#overwrite-file) replaces the text of one that exists, and [append](#append-file) adds to the end of one that exists. Each has one for [Bytes](#bytes), which writes them as they are: [create_from_bytes](#create_from_bytes-file), [overwrite_from_bytes](#overwrite_from_bytes-file) and [append_bytes](#append_bytes-file). [copy](#copy-file) and [move](#move-file) never replace a file either.

- [path (File)](#path-file)
- [content (File)](#content-file)
- [bytes (File)](#bytes-file)
- [create (File)](#create-file)
- [create_from_bytes (File)](#create_from_bytes-file)
- [overwrite (File)](#overwrite-file)
- [overwrite_from_bytes (File)](#overwrite_from_bytes-file)
- [append (File)](#append-file)
- [append_bytes (File)](#append_bytes-file)
- [exists (File)](#exists-file)
- [copy (File)](#copy-file)
- [move (File)](#move-file)
- [size (File)](#size-file)
- [delete (File)](#delete-file)
- [lines (File)](#lines-file)
- [writer (File)](#writer-file)

##### path (File)

Gives the path of the file.

<!-- skip -->
```typescript
function (file: File) path(): Path
```

```typescript
from vex import File
from vex import Path

// Path(value = "notes.txt")
variable path: Path = File(path = Path(value = "notes.txt")).path()
```

[Back to File](#file)

##### content (File)

Reads the whole file as a text. It fails with a `NotUtf8TextError` when the file is not a UTF-8 text, or holds a byte 0: read it with [bytes](#bytes-file) instead.

<!-- skip -->
```typescript
async function (file: File) content(): Result<String, FileContentError>
```

`FileContentError` is `FileNotFoundError`, `NotAFileError`, `NotUtf8TextError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileContentError
from vex import Path
from vex import Result
from vex import String

variable notes: Result<String, FileContentError> = await File(path = Path(value = "notes.txt")).content()
```

[Back to File](#file)

##### bytes (File)

Reads the whole file as [Bytes](#bytes), whatever it holds.

<!-- skip -->
```typescript
async function (file: File) bytes(): Result<Bytes, FileReadError>
```

`FileReadError` is `FileNotFoundError`, `NotAFileError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import Bytes
from vex import File
from vex import FileReadError
from vex import Path
from vex import Result

variable logo: Result<Bytes, FileReadError> = await File(path = Path(value = "logo.png")).bytes()
```

[Back to File](#file)

##### create (File)

Makes a new file holding the text. It fails with a `FileAlreadyExistsError` when a file is already there, and never replaces it: use [overwrite](#overwrite-file) for that. The folder that holds it must exist: see [create (Directory)](#create-directory). A file that could not be written whole, like on a full disk, is removed, so `create` can be called again.

<!-- skip -->
```typescript
async function (file: File) create(content: String): Result<Nothing, FileCreateError>
```

`FileCreateError` is `FileAlreadyExistsError`, `NotAFileError` (a folder is there), `ParentDirectoryNotFoundError`, `AccessDeniedError`, `DiskFullError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileCreateError
from vex import Nothing
from vex import Path
from vex import Result

variable created: Result<Nothing, FileCreateError> = await File(path = Path(value = "notes.txt")).create(content = "Buy bread.")
```

[Back to File](#file)

##### create_from_bytes (File)

Makes a new file holding the [Bytes](#bytes), whatever they are: an image, or a file that a server received. It follows the rules of [create](#create-file), and fails with the same errors: it never replaces a file.

<!-- skip -->
```typescript
async function (file: File) create_from_bytes(bytes: Bytes): Result<Nothing, FileCreateError>
```

```typescript
from vex import File
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import Path
from vex import Result

type Profile {
  photo: Path
}

// Saves the photo that an HttpServer received.
async function (profile: Profile) save(request: HttpRequest): HttpResponse {
  variable photo: File = File(path = profile.photo)

  return match await photo.create_from_bytes(bytes = request.body()) {
    Result.Ok -> HttpResponse.text(status = HttpStatus.Created, content = "Saved.")
    Result.Error -> HttpResponse.text(status = HttpStatus.InternalServerError, content = "Not saved.")
  }
}
```

[Back to File](#file)

##### overwrite (File)

Replaces the text of a file that exists. It fails with a `FileNotFoundError` when there is no file: use [create](#create-file) for that. When it fails, the file still holds its old text.

The text goes to a new file next to the old one, which then takes its name. So the file holds either text, whole, even when the program is stopped in the middle:

- The disk needs room for both texts at once.
- The new file has the permissions and the owner of the old one. Through a link, the file it leads to is replaced, not the link.
- Another program that has the file open goes on with the old text, until it opens the file again.
- A program killed in the middle can leave a file with a name like `.vex-1234-0.tmp` in the folder. It can be deleted.

Sometimes the file must stay the same one, or a new one cannot be made: when a [FileWriter](#filewriter) of the program is open on it, when it has several names (hard links) or access rules beyond its permissions (ACL), or when the program may not add files to the folder, or give them the same owner. The text is then written over the old one, which is put back if that fails, and a program killed in the middle leaves a part of the text. `vexc --run` cannot see access rules: the new file loses them.

<!-- skip -->
```typescript
async function (file: File) overwrite(content: String): Result<Nothing, FileWriteError>
```

`FileWriteError` is `FileNotFoundError`, `NotAFileError`, `AccessDeniedError`, `DiskFullError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileWriteError
from vex import Nothing
from vex import Path
from vex import Result

variable saved: Result<Nothing, FileWriteError> = await File(path = Path(value = "notes.txt")).overwrite(content = "Buy milk.")
```

[Back to File](#file)

##### overwrite_from_bytes (File)

Replaces what a file that exists holds by the [Bytes](#bytes). It follows the rules of [overwrite](#overwrite-file), and fails with the same errors: when it fails, the file still holds what it had.

<!-- skip -->
```typescript
async function (file: File) overwrite_from_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
```

```typescript
from vex import Bytes
from vex import File
from vex import FileWriteError
from vex import Nothing
from vex import Path
from vex import Result

variable saved: Result<Nothing, FileWriteError> = await File(path = Path(value = "data.bin")).overwrite_from_bytes(bytes = Bytes(value = [255, 0, 128]))
```

[Back to File](#file)

##### append (File)

Adds the text at the end of a file that exists. It fails with a `FileNotFoundError` when there is no file: [create](#create-file) it first. All of the text is added or none of it: when only a part fits on the disk, that part is taken back, unless another program added something after it.

<!-- skip -->
```typescript
async function (file: File) append(content: String): Result<Nothing, FileWriteError>
```

```typescript
from vex import File
from vex import FileWriteError
from vex import Nothing
from vex import Path
from vex import Result

variable logged: Result<Nothing, FileWriteError> = await File(path = Path(value = "app.log")).append(content = "Started.")
```

[Back to File](#file)

##### append_bytes (File)

Adds the [Bytes](#bytes) at the end of a file that exists. It follows the rules of [append](#append-file), and fails with the same errors: all of them are added, or none.

<!-- skip -->
```typescript
async function (file: File) append_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
```

```typescript
from vex import Bytes
from vex import File
from vex import FileWriteError
from vex import Nothing
from vex import Path
from vex import Result

variable added: Result<Nothing, FileWriteError> = await File(path = Path(value = "data.bin")).append_bytes(bytes = Bytes(value = [255, 0, 128]))
```

[Back to File](#file)

##### exists (File)

Checks that a file is there now. A folder is not a file: `exists` gives `Boolean.False` for it. It never fails: a path the program may not look at gives `Boolean.False` too.

<!-- skip -->
```typescript
async function (file: File) exists(): Boolean
```

The file can change between this check and the next call, since another program can delete or create it meanwhile. To read a file, read it and match `FileNotFoundError`, rather than checking first: that is always right.

```typescript
from vex import Boolean
from vex import File
from vex import Path

variable configured: Boolean = await File(path = Path(value = "config.json")).exists()
```

[Back to File](#file)

##### copy (File)

Copies the file to a new one. It fails with a `FileAlreadyExistsError` when the destination exists, and never replaces it. The copy has the permissions of the file, so a script can still be executed. A copy that fails halfway is removed.

<!-- skip -->
```typescript
async function (file: File) copy(to: File): Result<Nothing, FileCopyError>
```

`FileCopyError` is `FileNotFoundError`, `NotAFileError`, `FileAlreadyExistsError`, `ParentDirectoryNotFoundError`, `AccessDeniedError`, `DiskFullError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileCopyError
from vex import Nothing
from vex import Path
from vex import Result

variable backup: Result<Nothing, FileCopyError> = await File(path = Path(value = "notes.txt")).copy(to = File(path = Path(value = "notes.backup.txt")))
```

[Back to File](#file)

##### move (File)

Moves or renames the file. It fails with a `FileAlreadyExistsError` when the destination exists, and never replaces it. To another disk, the file is copied, then deleted, which the program does not see.

<!-- skip -->
```typescript
async function (file: File) move(to: File): Result<Nothing, FileMoveError>
```

`FileMoveError` holds the same errors as `FileCopyError`.

```typescript
from vex import File
from vex import FileMoveError
from vex import Nothing
from vex import Path
from vex import Result

variable archived: Result<Nothing, FileMoveError> = await File(path = Path(value = "notes.txt")).move(to = File(path = Path(value = "archive/notes.txt")))
```

[Back to File](#file)

##### size (File)

Gives the size of the file, as a [FileSize](#filesize).

<!-- skip -->
```typescript
async function (file: File) size(): Result<FileSize, FileReadError>
```

```typescript
from vex import File
from vex import FileReadError
from vex import FileSize
from vex import Path
from vex import Result

variable size: Result<FileSize, FileReadError> = await File(path = Path(value = "video.mp4")).size()
```

[Back to File](#file)

##### delete (File)

Deletes the file. A folder is not deleted with it: see [delete (Directory)](#delete-directory).

<!-- skip -->
```typescript
async function (file: File) delete(): Result<Nothing, FileDeleteError>
```

`FileDeleteError` is `FileNotFoundError`, `NotAFileError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileDeleteError
from vex import Nothing
from vex import Path
from vex import Result

variable deleted: Result<Nothing, FileDeleteError> = await File(path = Path(value = "notes.txt")).delete()
```

[Back to File](#file)

##### lines (File)

Gives a [LineReader](#linereader) at the start of the file, to read it a line at a time, in constant memory. It reads nothing yet, so it never fails: each [next](#next-linereader) does.

<!-- skip -->
```typescript
function (file: File) lines(): LineReader
```

```typescript
from vex import File
from vex import LineReader
from vex import Path

variable reader: LineReader = File(path = Path(value = "access.log")).lines()
```

[Back to File](#file)

##### writer (File)

Opens a file that exists to add lines or [Bytes](#bytes) at its end, one after the other: see [FileWriter](#filewriter). It fails with a `FileNotFoundError` when there is no file: [create](#create-file) it first. The file stays open until the writer's last use, then it is closed. When the program [overwrites](#overwrite-file) the file meanwhile, the next lines come after the new text.

<!-- skip -->
```typescript
async function (file: File) writer(): Result<FileWriter, FileOpenError>
```

`FileOpenError` is `FileNotFoundError`, `NotAFileError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileOpenError
from vex import FileWriter
from vex import Path
from vex import Result

variable log: Result<FileWriter, FileOpenError> = await File(path = Path(value = "app.log")).writer()
```

[Back to File](#file)

#### Directory

A Directory names a folder by its [Path](#path): `Directory(path = Path(value = "invoices"))`. Like a [File](#file), making one never fails, and each function reading or changing the disk is called with `await`.

- [path (Directory)](#path-directory)
- [files (Directory)](#files-directory)
- [exists (Directory)](#exists-directory)
- [create (Directory)](#create-directory)
- [delete (Directory)](#delete-directory)

##### path (Directory)

Gives the path of the folder.

<!-- skip -->
```typescript
function (directory: Directory) path(): Path
```

[Back to Directory](#directory)

##### files (Directory)

Gives the files of the folder, sorted by path, not its folders. With `recursive = Boolean.True`, the files of the folders inside it come too, at any depth. Each file's path starts with the folder's: the files of `invoices` are like `invoices/2026.csv`.

What happens with links (`ln -s`):

- The folder itself can be a link to a folder: its files are given.
- A link to a file is a file of the folder.
- A link to a folder is left out, and `recursive = Boolean.True` does not enter it: a link to a folder that holds it would never end.
- A link that leads nowhere is given like a file. [exists](#exists-file) gives `Boolean.False` for it.

<!-- skip -->
```typescript
async function (directory: Directory) files(recursive: Boolean): Result<List<File>, DirectoryReadError>
```

`DirectoryReadError` is `DirectoryNotFoundError`, `NotADirectoryError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import Boolean
from vex import Directory
from vex import DirectoryReadError
from vex import File
from vex import List
from vex import Path
from vex import Result

variable invoices: Result<List<File>, DirectoryReadError> = await Directory(path = Path(value = "invoices")).files(recursive = Boolean.False)
```

[Back to Directory](#directory)

##### exists (Directory)

Checks that a folder is there now. A file is not a folder. Like [exists (File)](#exists-file), it never fails, and the folder can change right after.

<!-- skip -->
```typescript
async function (directory: Directory) exists(): Boolean
```

[Back to Directory](#directory)

##### create (Directory)

Makes the folder. It fails with a `DirectoryAlreadyExistsError` when it is already there. The folders that hold it are made too only with `parents = Boolean.True`; with `Boolean.False`, a missing one is a `ParentDirectoryNotFoundError`.

<!-- skip -->
```typescript
async function (directory: Directory) create(parents: Boolean): Result<Nothing, DirectoryCreateError>
```

`DirectoryCreateError` is `DirectoryAlreadyExistsError`, `NotADirectoryError` (a file is there, or holds the place of a folder above it), `ParentDirectoryNotFoundError`, `AccessDeniedError`, `DiskFullError` or `UnknownFileSystemError`.

```typescript
from vex import Boolean
from vex import Directory
from vex import DirectoryCreateError
from vex import Nothing
from vex import Path
from vex import Result

variable created: Result<Nothing, DirectoryCreateError> = await Directory(path = Path(value = "invoices/2026")).create(parents = Boolean.True)
```

[Back to Directory](#directory)

##### delete (Directory)

Deletes the folder, only when it is empty: otherwise it fails with a `DirectoryNotEmptyError`.

<!-- skip -->
```typescript
async function (directory: Directory) delete(): Result<Nothing, DirectoryDeleteError>
```

`DirectoryDeleteError` is `DirectoryNotFoundError`, `NotADirectoryError`, `DirectoryNotEmptyError`, `AccessDeniedError` or `UnknownFileSystemError`.

[Back to Directory](#directory)

#### FileSize

A number of bytes, like the size of a file or the largest body an [HttpServer](#httpserver) accepts: a number, `value`, of a [FileSizeUnit](#filesizeunit), `unit`. It is never negative. [size (File)](#size-file) gives one in `FileSizeUnit.Bytes`.

<!-- skip -->
```typescript
type FileSize {
  value: Integer
  unit: FileSizeUnit
}
```

Like a [Duration](#duration), a FileSize written in the code is checked while compiling. One whose number or unit is known only while the program runs gives a [Result](#result), with a `FileSizeError`: a `NegativeFileSizeError` below 0, or an `OverflowError` over 9223372036854775807 bytes.

```typescript
from vex import FileSize
from vex import FileSizeError
from vex import FileSizeUnit
from vex import Integer
from vex import Result

variable largest: FileSize = FileSize(value = 2, unit = FileSizeUnit.MegaBytes)

// Known only while the program runs: the result can be an error.
variable megabytes: Integer = 5
variable quota: Result<FileSize, FileSizeError> = FileSize(value = megabytes, unit = FileSizeUnit.MegaBytes)
```

- [byte_count (FileSize)](#byte_count-filesize)
- [to_string (FileSize)](#to_string-filesize)

##### byte_count (FileSize)

Gives the exact number of bytes, whatever the unit: 2000000 for 2 megabytes.

<!-- skip -->
```typescript
function (size: FileSize) byte_count(): Integer
```

[Back to FileSize](#filesize)

##### to_string (FileSize)

Gives the size as people read it, by powers of 1000, like macOS does: `512 bytes`, `1 KB` (1000 bytes), `1.5 MB`, up to `EB`. It is rounded to one digit after the dot, half up, and a size that rounds to 1000 of a unit is written with the next one: `1 MB` rather than `1000 KB`. Inside `"${...}"`, it is called for you. For the exact size, use [byte_count](#byte_count-filesize).

<!-- skip -->
```typescript
function (size: FileSize) to_string(): String
```

```typescript
from vex import File
from vex import FileSize
from vex import Path
from vex import Result
from vex import String

// "1.2 MB" for 1234567 bytes
variable shown: String = match await File(path = Path(value = "video.mp4")).size() {
  Result.Ok(size: FileSize) -> size.to_string()
  Result.Error -> "unknown size"
}
```

[Back to FileSize](#filesize)

#### FileSizeUnit

An enumerable of the units of a [FileSize](#filesize), by powers of 1000: `FileSizeUnit.Bytes`, `KiloBytes` (1000 bytes), `MegaBytes` (1000 kilobytes), `GigaBytes` and `TeraBytes`.

[Back to API](#api)

#### LineReader

A LineReader reads a file a line at a time, from [lines (File)](#lines-file), so a file of any size is read in constant memory. It says where its next line starts, and never changes: [next](#next-linereader) gives the line, with a new LineReader for the lines after it. A file is read to its end with a function that calls itself with `again`, as a loop (see [Repeating](#repeating)):

```typescript
platform console

from vex import File
from vex import FileContentError
from vex import Integer
from vex import Line
from vex import LineReader
from vex import Maybe
from vex import Output
from vex import OverflowError
from vex import Path
from vex import Result

union CountError {
  FileContentError
  OverflowError
}

type Counting {
  reader: LineReader
}

async function (counting: Counting) count(total: Integer): Result<Integer, CountError> {
  return match try await counting.reader.next() {
    Maybe.Some(value: Line) -> {
      variable next: Integer = try total.plus(value = 1)

      return again await Counting(reader = value.next()).count(total = next)
    }
    Maybe.None -> Result.Ok(value = total)
  }
}

return match await Counting(reader = File(path = Path(value = "access.log")).lines()).count(total = 0) {
  Result.Ok(total: Integer) -> match await Output.log(message = "${total} lines") {
    Result.Ok -> 0
    Result.Error -> 1
  }
  Result.Error -> 1
}
```

Only `\n` ends a line, and it is not part of the line's text. A `\r` before it, as in files written on Windows, stays in the text. A last line without a `\n` is a line too, and an empty file has no lines.

- [next (LineReader)](#next-linereader)

##### next (LineReader)

Reads the next line: `Maybe.Some` with the [Line](#line), or `Maybe.None` at the end of the file. It fails with a `NotUtf8TextError` when the line is not a UTF-8 text. The file is read 64 KB at a time, so it is not opened again for each line, and it never stays open between two calls. What your program writes, moves or deletes meanwhile is seen at once, and so are the lines any program adds at the end. A line that another program rewrites in place may still be read as it was, when it is in the 64 KB already read.

<!-- skip -->
```typescript
async function (reader: LineReader) next(): Result<Maybe<Line>, FileContentError>
```

[Back to LineReader](#linereader)

#### Line

A line of a file, from [next (LineReader)](#next-linereader). Like every built-in name, `Line` cannot name a type of yours.

- [text (Line)](#text-line)
- [next (Line)](#next-line)

##### text (Line)

Gives the text of the line, without its `\n`.

<!-- skip -->
```typescript
function (line: Line) text(): String
```

[Back to Line](#line)

##### next (Line)

Gives the [LineReader](#linereader) of the lines after this one.

<!-- skip -->
```typescript
function (line: Line) next(): LineReader
```

[Back to Line](#line)

#### FileWriter

A FileWriter adds lines, or [Bytes](#bytes), at the end of a file, from [writer (File)](#writer-file). It keeps the file open while it is used, and closes it after its last use: nothing to close by hand.

- [append_line (FileWriter)](#append_line-filewriter)
- [append_bytes (FileWriter)](#append_bytes-filewriter)

##### append_line (FileWriter)

Adds the text and a `\n` at the end of the file. All of the line is added or none of it, like with [append](#append-file): on a full disk, a line that failed leaves nothing, and the next ones can still be added.

<!-- skip -->
```typescript
async function (writer: FileWriter) append_line(line: String): Result<Nothing, FileWriteError>
```

```typescript
platform console

from vex import File
from vex import FileOpenError
from vex import FileWriteError
from vex import FileWriter
from vex import Nothing
from vex import Path
from vex import Result
from vex import String

union LogError {
  FileOpenError
  FileWriteError
}

async function (name: String) log(): Result<Nothing, LogError> {
  variable writer: FileWriter = try await File(path = Path(value = "app.log")).writer()

  try await writer.append_line(line = "Started.")

  return await writer.append_line(line = "Ready.")
}

return match await "app".log() {
  Result.Ok -> 0
  Result.Error -> 1
}
```

[Back to FileWriter](#filewriter)

##### append_bytes (FileWriter)

Adds the [Bytes](#bytes) at the end of the file as they are, with no `\n` after them. All of them are added or none, like with [append_line](#append_line-filewriter).

<!-- skip -->
```typescript
async function (writer: FileWriter) append_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
```

```typescript
from vex import Bytes
from vex import File
from vex import FileOpenError
from vex import FileWriteError
from vex import FileWriter
from vex import Nothing
from vex import Path
from vex import Result
from vex import String

union RecordError {
  FileOpenError
  FileWriteError
}

// Adds what each sensor measured.
async function (name: String) record(): Result<Nothing, RecordError> {
  variable writer: FileWriter = try await File(path = Path(value = "measures.bin")).writer()

  try await writer.append_bytes(bytes = Bytes(value = [0, 18]))

  return await writer.append_bytes(bytes = Bytes(value = [255, 7]))
}
```

[Back to FileWriter](#filewriter)

[Back to API](#api)

#### Output

Output prints to the console. Writing waits for the outside world, so it is called with `await`.

- [log (Output)](#log-output)

##### log (Output)

Writes the text, then a line break. It fails with an [OutputError](#outputerror), like when the program reading the output stopped early.

<!-- skip -->
```typescript
async function Output.log(message: String): Result<Nothing, OutputError>
```

```typescript
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result

variable printed: Result<Nothing, OutputError> = await Output.log(message = "Hello world")
```

[Back to Output](#output)

[Back to API](#api)

#### Input

Input reads the console's input a line at a time: what the user types, a line each time they press Enter, or what is piped into the program, like `cat names.txt | ./main`. Reading waits for the line, so it is called with `await`.

```typescript
platform console

from vex import Input
from vex import InputError
from vex import Maybe
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

union GreetError {
  InputError
  OutputError
}

async function (question: String) ask(): Result<Nothing, GreetError> {
  try await Output.log(message = question)

  variable name: String = match try await Input.line() {
    Maybe.Some(value: String) -> value
    Maybe.None -> "stranger"
  }

  return await Output.log(message = "Hello ${name}")
}

return match await "What is your name?".ask() {
  Result.Ok -> 0
  Result.Error -> 1
}
```

- **A line has no `\n`**: only `\n` ends a line, and it is not part of the text. A `\r` before it, as typed on Windows, stays in the text, like in [LineReader](#linereader). A last line without a `\n` is a line too.
- **The end of the input is `Maybe.None`**, not an error: the user pressed Ctrl-D (Ctrl-Z then Enter on Windows), or everything piped in was read. Reading again after the end gives `Maybe.None` again.
- **The question is written first**, with [Output.log](#log-output): reading writes nothing.
- **In the playground**, each line is typed in the field that shows under the program's output while it waits, and Enter gives it. End input ends the input.

To read every line, call [Input.line](#line-input) in a function that calls itself with `again`, or go through an [InputReader](#inputreader) from [Input.lines](#lines-input), like the lines of a file.

- [line (Input)](#line-input)
- [lines (Input)](#lines-input)

##### line (Input)

Reads the next line of the input: `Maybe.Some` with its text, or `Maybe.None` once the input ended. It fails with an [InputError](#inputerror).

<!-- skip -->
```typescript
async function Input.line(): Result<Maybe<String>, InputError>
```

[Back to Input](#input)

##### lines (Input)

Gives an [InputReader](#inputreader) of the lines not read yet. It reads nothing yet, so it never fails: each [next](#next-inputreader) does.

<!-- skip -->
```typescript
function Input.lines(): InputReader
```

```typescript
from vex import Input
from vex import InputReader

variable reader: InputReader = Input.lines()
```

[Back to Input](#input)

#### InputReader

An InputReader reads the console's input a line at a time, from [Input.lines](#lines-input), and looks like a [LineReader](#linereader): [next](#next-inputreader) gives the line, with a new InputReader for the lines after it. The input can be read only once, so a reader reads its line at its first `next()` and keeps it: calling `next()` again on the same reader gives the same line, and an InputReader never changes. Each reader no longer used is freed, so a loop over any number of lines runs in constant memory.

```typescript
platform console

from vex import Input
from vex import InputError
from vex import InputLine
from vex import InputReader
from vex import Integer
from vex import Maybe
from vex import Output
from vex import OverflowError
from vex import Result

union CountError {
  InputError
  OverflowError
}

type Counting {
  reader: InputReader
}

async function (counting: Counting) count(total: Integer): Result<Integer, CountError> {
  return match try await counting.reader.next() {
    Maybe.Some(value: InputLine) -> {
      variable next: Integer = try total.plus(value = 1)

      return again await Counting(reader = value.next()).count(total = next)
    }
    Maybe.None -> Result.Ok(value = total)
  }
}

return match await Counting(reader = Input.lines()).count(total = 0) {
  Result.Ok(total: Integer) -> match await Output.log(message = "${total} lines") {
    Result.Ok -> 0
    Result.Error -> 1
  }
  Result.Error -> 1
}
```

[Input.line](#line-input) and readers read from the same input: a reader not read yet reads the next line not read by anything else.

- [next (InputReader)](#next-inputreader)

##### next (InputReader)

Reads the next line: `Maybe.Some` with the [InputLine](#inputline), or `Maybe.None` once the input ended. It fails with an [InputError](#inputerror). On the same reader, it gives the same answer each time.

<!-- skip -->
```typescript
async function (reader: InputReader) next(): Result<Maybe<InputLine>, InputError>
```

[Back to InputReader](#inputreader)

#### InputLine

A line of the console's input, from [next (InputReader)](#next-inputreader).

- [text (InputLine)](#text-inputline)
- [next (InputLine)](#next-inputline)

##### text (InputLine)

Gives the text of the line, without its `\n`.

<!-- skip -->
```typescript
function (line: InputLine) text(): String
```

[Back to InputLine](#inputline)

##### next (InputLine)

Gives the [InputReader](#inputreader) of the lines after this one.

<!-- skip -->
```typescript
function (line: InputLine) next(): InputReader
```

[Back to InputLine](#inputline)

[Back to API](#api)

#### HttpServer

An HttpServer holds a server's settings: see [HTTP server](#http-server). `HttpServer(port = ..., origins = ...)` makes one, and listens on every address of the machine once [served](#serve-httpserver). The other settings have a [default value](#default-values). `max_body_size` is a [FileSize](#filesize), and the two limits of time are [Durations](#duration). A port written in the code is checked when compiling, from 1 to 65535. `max_connections` is a number written in the code, at least 1: a server that holds that many [makes new ones wait](#http-server). `origins` lists the sites whose pages can send something to the server, each one a [Url](#url), and `open_to_every_site` the paths that every site can use, each one a [UrlPath](#urlpath) written in the code: see [Requests from other sites](#requests-from-other-sites).

<!-- skip -->
```typescript
type HttpServer {
  port: Port
  origins: List<Url>
  open_to_every_site: List<UrlPath> = List<UrlPath>()
  max_connections: Integer = 1000
  max_body_size: FileSize = FileSize(value = 1, unit = FileSizeUnit.MegaBytes)
  header_timeout: Duration = Duration(value = 30, unit = DurationUnit.Seconds)
  stop_timeout: Duration = Duration(value = 30, unit = DurationUnit.Seconds)
}
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpServer
from vex import Port

variable server: HttpServer = HttpServer(port = Port(value = 8080), origins = ["http://localhost:8080".to_url()], max_connections = 1000, max_body_size = FileSize(value = 1, unit = FileSizeUnit.MegaBytes), header_timeout = Duration(value = 10, unit = DurationUnit.Seconds), stop_timeout = Duration(value = 5, unit = DurationUnit.Seconds))
```

- [serve (HttpServer)](#serve-httpserver)

##### serve (HttpServer)

Listens on the port, then answers each request with `handler`, a task per connection, until `until` stops it: [Stop.on_signal()](#on_signal-stop) or a [Stop()](#stop). Once stopped, it lets the requests in progress finish for up to `stop_timeout`, and cancels the rest. Gives `Result.Ok` once stopped by a `Stop()`, or a `ServeError` when it cannot start: see [HTTP errors](#http-errors).

<!-- skip -->
```typescript
async function (server: HttpServer) serve(until: Stop, handler: async function (request: HttpRequest): HttpResponse): Result<Nothing, ServeError>
```

```typescript
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpServer
from vex import HttpStatus
from vex import Nothing
from vex import Port
from vex import Result
from vex import ServeError
from vex import Stop

variable server: HttpServer = HttpServer(port = Port(value = 8080), origins = ["http://localhost:8080".to_url()])

variable served: Result<Nothing, ServeError> = await server.serve(until = Stop.on_signal(), handler = async function (request: HttpRequest): HttpResponse {
  return HttpResponse.text(status = HttpStatus.Ok, content = "hello")
})
```

[Back to HttpServer](#httpserver)

[Back to API](#api)

#### HttpRequest

An HttpRequest is a request a server got, given to its handler, or one to [send](#send-httprequest), made with `HttpRequest(method =, url =, body =)`. The URL is a [Url](#url) that starts with `http://` or `https://`, and `path()` and `query()` read it. A fourth argument, `tls`, says which certificates it trusts with `https://`. It may be left out, and is then `Tls.system()`: see [TLS](#tls).

```typescript
from vex import HttpMethod
from vex import HttpRequest

variable request: HttpRequest = HttpRequest(method = HttpMethod.Post, url = "http://localhost:8080/books?page=2".to_url(), body = "Dune".to_bytes())
```

- [method (HttpRequest)](#method-httprequest)
- [path (HttpRequest)](#path-httprequest)
- [query (HttpRequest)](#query-httprequest)
- [headers (HttpRequest)](#headers-httprequest)
- [body (HttpRequest)](#body-httprequest)
- [text (HttpRequest)](#text-httprequest)
- [json (HttpRequest)](#json-httprequest)
- [form (HttpRequest)](#form-httprequest)
- [with_header (HttpRequest)](#with_header-httprequest)
- [with_redirects (HttpRequest)](#with_redirects-httprequest)
- [send (HttpRequest)](#send-httprequest)

##### method (HttpRequest)

Gives the request's [HttpMethod](#httpmethod).

<!-- skip -->
```typescript
function (request: HttpRequest) method(): HttpMethod
```

[Back to HttpRequest](#httprequest)

##### path (HttpRequest)

Gives the path, without the query, as a [UrlPath](#urlpath): `/books/42?page=2` gives the segments `books` and `42`. They are plain texts, so `/caf%C3%A9` gives `café`.

<!-- skip -->
```typescript
function (request: HttpRequest) path(): UrlPath
```

The first segments say which page it is, and the next one can be an id:

```typescript
from vex import Boolean
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import Maybe
from vex import String
from vex import UrlPath

type Library {
  name: String
}

function (library: Library) nothing(): HttpResponse {
  return HttpResponse.text(status = HttpStatus.NotFound, content = "${library.name} has nothing here.")
}

// /books/42 is the book 42, and /books/AC%2FDC the book AC/DC.
function (library: Library) answer(request: HttpRequest): HttpResponse {
  variable path: UrlPath = request.path()

  return match path.segments().get(index = 1) {
    Maybe.Some(id: String) -> match path.equals(value = UrlPath(segments = ["books", id])) {
      Boolean.True -> HttpResponse.text(status = HttpStatus.Ok, content = "The book ${id}.")
      Boolean.False -> library.nothing()
    }
    Maybe.None -> library.nothing()
  }
}
```

The whole path is compared, so `/books/42/reviews` is not the book `42`.

[Back to HttpRequest](#httprequest)

##### query (HttpRequest)

Gives the query's keys and values, decoded, with `+` as a space. A key given twice is answered with a 400 by the server, before the handler, so each key has one value. For a request that your program makes, a name that comes twice gives an empty map here: [query (Url)](#query-url) tells it as an error.

<!-- skip -->
```typescript
function (request: HttpRequest) query(): Map<String, String>
```

```typescript
from vex import Bytes
from vex import HttpMethod
from vex import HttpRequest
from vex import Maybe
from vex import String

variable request: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "http://localhost:8080/books?page=2".to_url(), body = Bytes(value = []))

// "2"
variable page: String = match request.query().get(key = "page") {
  Maybe.Some(value: String) -> value
  Maybe.None -> "1"
}
```

[Back to HttpRequest](#httprequest)

##### headers (HttpRequest)

Gives the headers, their names in lowercase.

<!-- skip -->
```typescript
function (request: HttpRequest) headers(): Map<String, String>
```

[Back to HttpRequest](#httprequest)

##### body (HttpRequest)

Gives the body, as [Bytes](#bytes), decoded already when it came in chunks.

<!-- skip -->
```typescript
function (request: HttpRequest) body(): Bytes
```

[Back to HttpRequest](#httprequest)

##### text (HttpRequest)

Gives the body as a text, or a `NotUtf8TextError` when it is not UTF-8 or holds a byte 0.

<!-- skip -->
```typescript
function (request: HttpRequest) text(): Result<String, NotUtf8TextError>
```

[Back to HttpRequest](#httprequest)

##### json (HttpRequest)

Reads the body as JSON into the type written after the function's name, like [parse_json](#parse_json-string) reads a text: see [JSON](#json). It fails with a [JsonBodyError](#jsonerror).

The body is only read when its content type says it is JSON: `application/json`, `text/json`, or any type ending with `+json`, like `application/scim+json`. Its case does not matter, nor its parameters, like `; charset=utf-8`. Any other, or none, is a `JsonContentTypeError`, which a server can answer with `HttpStatus.UnsupportedMediaType`. This is also a protection: a page of another site can make its visitor's browser send your server a text with their cookies, but not say it is JSON without your server agreeing first.

<!-- skip -->
```typescript
function (request: HttpRequest) json<T>(): Result<T, JsonBodyError>
```

```typescript
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import Integer
from vex import JsonBodyError
from vex import Result
from vex import String

type Book {
  title: String
  year: Integer
}

type Library {
  name: String
}

// Answers with the book it was sent, or says what is wrong with it.
function (library: Library) add(request: HttpRequest): HttpResponse {
  return match request.json<Book>() {
    Result.Ok(book: Book) -> HttpResponse.json(status = HttpStatus.Created, content = book)
    Result.Error(error: JsonBodyError) -> HttpResponse.text(status = HttpStatus.BadRequest, content = error.message())
  }
}
```

[Back to HttpRequest](#httprequest)

##### form (HttpRequest)

Reads the body as a form into the type written after the function's name, with the files it sends: see [Forms](#forms). It fails with a [FormError](#form-errors).

The body is only read when its content type is `multipart/form-data`, or `application/x-www-form-urlencoded` for a form without files. Any other, or none, is a `FormContentTypeError`.

<!-- skip -->
```typescript
function (request: HttpRequest) form<T>(): Result<T, FormError>
```

```typescript
from vex import FormError
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import Integer
from vex import Maybe
from vex import Result
from vex import String

type Book {
  title: String
  year: Maybe<Integer>
}

type Library {
  name: String
}

// Answers with the book it was sent, or says what is wrong with it.
function (library: Library) add(request: HttpRequest): HttpResponse {
  return match request.form<Book>() {
    Result.Ok(book: Book) -> HttpResponse.json(status = HttpStatus.Created, content = book)
    Result.Error(error: FormError) -> HttpResponse.text(status = HttpStatus.BadRequest, content = error.message())
  }
}
```

[Back to HttpRequest](#httprequest)

##### with_header (HttpRequest)

Gives the request with one header more, or with a new value for that header. `name` is an [HttpHeader](#httpheader), so a misspelled name does not compile. Fails with an `InvalidHeaderError` when the value holds a line break or another control character.

A request has no content type of its own: to send JSON, give it one, with `HttpHeader.ContentType` and `"application/json"`.

<!-- skip -->
```typescript
function (request: HttpRequest) with_header(name: HttpHeader, value: String): Result<HttpRequest, InvalidHeaderError>
```

```typescript
from vex import Bytes
from vex import HttpHeader
from vex import HttpMethod
from vex import HttpRequest
from vex import InvalidHeaderError
from vex import Result

variable request: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "http://localhost:8080/books".to_url(), body = Bytes(value = []))

// Result.Ok, with the header accept: application/json.
variable asking: Result<HttpRequest, InvalidHeaderError> = request.with_header(name = HttpHeader.Accept, value = "application/json")
```

[Back to HttpRequest](#httprequest)

##### with_redirects (HttpRequest)

Gives the request, which now follows the redirects of the server when it is [sent](#send-httprequest): at most `maximum`, one after the other. Without it, a redirect is the response, with a status like `HttpStatus.Found`, and its header `location` says where it leads.

`maximum` is a number written in the code, from 1.

<!-- skip -->
```typescript
function (request: HttpRequest) with_redirects(maximum: Integer): HttpRequest
```

```typescript
from vex import Bytes
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpError
from vex import HttpMethod
from vex import HttpRequest
from vex import HttpResponse
from vex import Result

variable request: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "http://example.com/books".to_url(), body = Bytes(value = []))

// The response of the last server, or a RedirectError after more than 5 redirects.
variable answer: Result<HttpResponse, HttpError> = await request.with_redirects(maximum = 5).send(
  within = Duration(value = 5, unit = DurationUnit.Seconds),
  max_body_size = FileSize(value = 1, unit = FileSizeUnit.MegaBytes)
)
```

What is sent next depends on the status:

| Status | What is sent |
|---|---|
| 301, 302 | The same request, when it is a `GET` or a `HEAD`. |
| 303 | A `GET`, without the body, nor the headers that describe it, like `content-type`. A `HEAD` stays a `HEAD`. |
| 307, 308 | The same request, with its body. |

`within` covers the whole way, and the certificates trusted stay the same.

Following never changes in silence what you wrote, nor sends it where you did not ask. When it would, `send` gives a `RedirectError`, whose message says why:

- **a 301 or a 302 for another method**, like a `POST`: some clients send it again, others make it a `GET`;
- **from `https://` to `http://`**;
- **to another server, with a header `authorization` or `cookie`**: they are for the first one only. Another server is another host, another port, or `https://` instead of `http://`;
- **a redirect that does not say where it leads**, or leads to something that is not the URL of a web page.

[Back to HttpRequest](#httprequest)

##### send (HttpRequest)

Sends the request, and gives the response once it came whole, up to `within`, with a body of at most `max_body_size`. Fails with an `HttpError`: see [HTTP errors](#http-errors).

<!-- skip -->
```typescript
async function (request: HttpRequest) send(within: Duration, max_body_size: FileSize): Result<HttpResponse, HttpError>
```

```typescript
from vex import Bytes
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpError
from vex import HttpMethod
from vex import HttpRequest
from vex import HttpResponse
from vex import Result

// A ConnectionRefusedError, when nothing listens on port 8080.
variable answer: Result<HttpResponse, HttpError> = await HttpRequest(method = HttpMethod.Get, url = "http://localhost:8080/books".to_url(), body = Bytes(value = [])).send(
  within = Duration(value = 5, unit = DurationUnit.Seconds),
  max_body_size = FileSize(value = 1, unit = FileSizeUnit.MegaBytes)
)
```

[Back to HttpRequest](#httprequest)

[Back to API](#api)

#### HttpResponse

An HttpResponse is what a handler gives, or what [send](#send-httprequest) got.

- [text (HttpResponse, static)](#text-httpresponse-static)
- [html (HttpResponse, static)](#html-httpresponse-static)
- [json (HttpResponse, static)](#json-httpresponse-static)
- [bytes (HttpResponse, static)](#bytes-httpresponse-static)
- [websocket (HttpResponse, static)](#websocket-httpresponse-static)
- [status (HttpResponse)](#status-httpresponse)
- [headers (HttpResponse)](#headers-httpresponse)
- [body (HttpResponse)](#body-httpresponse)
- [text (HttpResponse)](#text-httpresponse)
- [json (HttpResponse)](#json-httpresponse)
- [with_header (HttpResponse)](#with_header-httpresponse)

##### text (HttpResponse, static)

Makes a response with a text, of the content type `text/plain; charset=utf-8`.

<!-- skip -->
```typescript
function HttpResponse.text(status: HttpStatus, content: String): HttpResponse
```

```typescript
from vex import HttpResponse
from vex import HttpStatus

variable response: HttpResponse = HttpResponse.text(status = HttpStatus.NotFound, content = "No book has this number.")
```

[Back to HttpResponse](#httpresponse)

##### html (HttpResponse, static)

Makes a response with a page, of the content type `text/html; charset=utf-8`. The text is sent as it is: nothing in it is escaped, so a value that a visitor wrote, put in the page, can add tags and scripts of its own.

<!-- skip -->
```typescript
function HttpResponse.html(status: HttpStatus, content: String): HttpResponse
```

```typescript
from vex import HttpResponse
from vex import HttpStatus

variable response: HttpResponse = HttpResponse.html(status = HttpStatus.Ok, content = "<h1>Welcome</h1>")
```

[Back to HttpResponse](#httpresponse)

##### json (HttpResponse, static)

Makes a response with a value written as JSON, like [to_json](#to_json) does, of the content type `application/json`. A value that JSON cannot hold does not compile.

<!-- skip -->
```typescript
function HttpResponse.json(status: HttpStatus, content: T): HttpResponse
```

```typescript
from vex import HttpResponse
from vex import HttpStatus
from vex import Integer
from vex import String

type Book {
  title: String
  pages: Integer
}

// {"title":"Dune","pages":412}
variable response: HttpResponse = HttpResponse.json(status = HttpStatus.Ok, content = Book(title = "Dune", pages = 412))
```

[Back to HttpResponse](#httpresponse)

##### bytes (HttpResponse, static)

Makes a response with bytes, of the content type given: a type and a subtype, like `image/png`, then any parameters after a `;`. One written in the code is checked when compiling; one known only while running that is not valid makes the server answer a 500 instead.

<!-- skip -->
```typescript
function HttpResponse.bytes(status: HttpStatus, content: Bytes, content_type: String): HttpResponse
```

```typescript
from vex import Bytes
from vex import HttpResponse
from vex import HttpStatus

variable response: HttpResponse = HttpResponse.bytes(status = HttpStatus.Ok, content = Bytes(value = [137, 80, 78, 71]), content_type = "image/png")
```

[Back to HttpResponse](#httpresponse)

##### websocket (HttpResponse, static)

Makes a response that opens a [WebSocket](#websockets), once the request asked for one. `handler` gets the [socket](#websocket), and ends with the [WebSocketClose](#websocketclose) to send. `max_message_size` is the [size](#filesize) of the largest message received, and a side silent for `ping_every` is asked whether it is still there. A `max_message_size` of 0 or a `ping_every` of 0 written in the code does not compile. The sites whose pages can connect are the `origins` of the [HttpServer](#httpserver).

Its [status](#status-httpresponse) is `HttpStatus.UpgradeRequired`, what a request that asks for no WebSocket gets. A header given with [with_header](#with_header-httpresponse), like `set-cookie`, is sent when the WebSocket opens.

<!-- skip -->
```typescript
function HttpResponse.websocket(max_message_size: FileSize, ping_every: Duration, handler: async function (socket: WebSocket): WebSocketClose): HttpResponse
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpResponse
from vex import Nothing
from vex import Result
from vex import WebSocket
from vex import WebSocketClose

// Says hello, then closes, even when the hello could not be sent.
variable response: HttpResponse = HttpResponse.websocket(max_message_size = FileSize(value = 1, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds), handler = async function (socket: WebSocket): WebSocketClose {
  match await socket.send(text = "hello", within = Duration(value = 5, unit = DurationUnit.Seconds)) {
    Result.Ok -> Nothing
    Result.Error -> Nothing
  }

  return WebSocketClose(code = 1000, reason = "bye")
})
```

[Back to HttpResponse](#httpresponse)

##### status (HttpResponse)

Gives the response's [HttpStatus](#httpstatus).

<!-- skip -->
```typescript
function (response: HttpResponse) status(): HttpStatus
```

[Back to HttpResponse](#httpresponse)

##### headers (HttpResponse)

Gives the headers, their names in lowercase. A response a handler made holds the headers it was given, and the content type; one that [send](#send-httprequest) got holds every header the server wrote.

<!-- skip -->
```typescript
function (response: HttpResponse) headers(): Map<String, String>
```

[Back to HttpResponse](#httpresponse)

##### body (HttpResponse)

Gives the body, as [Bytes](#bytes).

<!-- skip -->
```typescript
function (response: HttpResponse) body(): Bytes
```

[Back to HttpResponse](#httpresponse)

##### text (HttpResponse)

Gives the body as a text, or a `NotUtf8TextError` when it is not UTF-8 or holds a byte 0.

<!-- skip -->
```typescript
function (response: HttpResponse) text(): Result<String, NotUtf8TextError>
```

[Back to HttpResponse](#httpresponse)

##### json (HttpResponse)

Reads the body as JSON into the type written after the function's name, like [json (HttpRequest)](#json-httprequest), and only when its content type says it is JSON. For a service that sends JSON under another content type, read the [text](#text-httpresponse), then use [parse_json](#parse_json-string). The status is not looked at: a 404 whose body is JSON is read too, so check [status](#status-httpresponse) first when it matters.

<!-- skip -->
```typescript
function (response: HttpResponse) json<T>(): Result<T, JsonBodyError>
```

```typescript
from vex import HttpResponse
from vex import HttpStatus
from vex import Integer
from vex import JsonBodyError
from vex import List
from vex import Result

variable response: HttpResponse = HttpResponse.json(status = HttpStatus.Ok, content = [1, 2, 3])

// Result.Ok(value = [1, 2, 3])
variable numbers: Result<List<Integer>, JsonBodyError> = response.json<List<Integer>>()
```

[Back to HttpResponse](#httpresponse)

##### with_header (HttpResponse)

Gives the response with one header more, or with a new value for that header, like `HttpHeader.ContentType`. Fails with an `InvalidHeaderError` like [with_header (HttpRequest)](#with_header-httprequest).

<!-- skip -->
```typescript
function (response: HttpResponse) with_header(name: HttpHeader, value: String): Result<HttpResponse, InvalidHeaderError>
```

```typescript
from vex import HttpHeader
from vex import HttpResponse
from vex import HttpStatus
from vex import InvalidHeaderError
from vex import Result

variable response: HttpResponse = HttpResponse.text(status = HttpStatus.Ok, content = "hello")

// Result.Ok, with the header cache-control: no-store.
variable fresh: Result<HttpResponse, InvalidHeaderError> = response.with_header(name = HttpHeader.CacheControl, value = "no-store")
```

[Back to HttpResponse](#httpresponse)

[Back to API](#api)

#### HttpMethod

An enumerable of the methods: `HttpMethod.Get`, `Head`, `Post`, `Put`, `Patch`, `Delete` and `Options`. The server answers another method with a 501.

[Back to API](#api)

#### HttpStatus

An enumerable of the status codes that end a request, all those of the [official list](https://www.iana.org/assignments/http-status-codes/http-status-codes.xhtml): `Ok` (200), `Created` (201), `Accepted` (202), `NonAuthoritativeInformation` (203), `NoContent` (204), `ResetContent` (205), `PartialContent` (206), `MultiStatus` (207), `AlreadyReported` (208), `ImUsed` (226), `MultipleChoices` (300), `MovedPermanently` (301), `Found` (302), `SeeOther` (303), `NotModified` (304), `UseProxy` (305), `TemporaryRedirect` (307), `PermanentRedirect` (308), `BadRequest` (400), `Unauthorized` (401), `PaymentRequired` (402), `Forbidden` (403), `NotFound` (404), `MethodNotAllowed` (405), `NotAcceptable` (406), `ProxyAuthenticationRequired` (407), `RequestTimeout` (408), `Conflict` (409), `Gone` (410), `LengthRequired` (411), `PreconditionFailed` (412), `ContentTooLarge` (413), `UriTooLong` (414), `UnsupportedMediaType` (415), `RangeNotSatisfiable` (416), `ExpectationFailed` (417), `ImATeapot` (418), `MisdirectedRequest` (421), `UnprocessableContent` (422), `Locked` (423), `FailedDependency` (424), `TooEarly` (425), `UpgradeRequired` (426), `PreconditionRequired` (428), `TooManyRequests` (429), `RequestHeaderFieldsTooLarge` (431), `UnavailableForLegalReasons` (451), `InternalServerError` (500), `NotImplemented` (501), `BadGateway` (502), `ServiceUnavailable` (503), `GatewayTimeout` (504), `HttpVersionNotSupported` (505), `VariantAlsoNegotiates` (506), `InsufficientStorage` (507), `LoopDetected` (508), `NotExtended` (510) and `NetworkAuthenticationRequired` (511).

A server can answer with a code that is not in this list, like 299 or 520. A response that [send](#send-httprequest) got with such a code has the first status of its class, as [the HTTP standard](https://www.rfc-editor.org/rfc/rfc9110#section-15) asks: `Ok` (200) for 200 to 299, `MultipleChoices` (300) for 300 to 399, `BadRequest` (400) for 400 to 499, and `InternalServerError` (500) for 500 to 599. Its [code](#code-httpstatus) is then the one of this status, not the one the server wrote.

- [code (HttpStatus)](#code-httpstatus)

##### code (HttpStatus)

Gives the status's number.

<!-- skip -->
```typescript
function (status: HttpStatus) code(): Integer
```

```typescript
from vex import HttpStatus
from vex import Integer

// 404
variable code: Integer = HttpStatus.NotFound.code()
```

[Back to HttpStatus](#httpstatus)

[Back to API](#api)

#### HttpHeader

An enumerable of the headers a program can give with [with_header](#with_header-httprequest): `Accept` (`accept`), `AcceptLanguage` (`accept-language`), `AccessControlAllowCredentials` (`access-control-allow-credentials`), `AccessControlAllowHeaders` (`access-control-allow-headers`), `AccessControlAllowMethods` (`access-control-allow-methods`), `AccessControlAllowOrigin` (`access-control-allow-origin`), `AccessControlExposeHeaders` (`access-control-expose-headers`), `AccessControlMaxAge` (`access-control-max-age`), `Allow` (`allow`), `Authorization` (`authorization`), `CacheControl` (`cache-control`), `ContentDisposition` (`content-disposition`), `ContentEncoding` (`content-encoding`), `ContentLanguage` (`content-language`), `ContentSecurityPolicy` (`content-security-policy`), `ContentType` (`content-type`), `Cookie` (`cookie`), `ETag` (`etag`), `Expires` (`expires`), `IfMatch` (`if-match`), `IfModifiedSince` (`if-modified-since`), `IfNoneMatch` (`if-none-match`), `LastModified` (`last-modified`), `Link` (`link`), `Location` (`location`), `Origin` (`origin`), `Referer` (`referer`), `ReferrerPolicy` (`referrer-policy`), `RetryAfter` (`retry-after`), `SetCookie` (`set-cookie`), `StrictTransportSecurity` (`strict-transport-security`), `UserAgent` (`user-agent`), `Vary` (`vary`), `WwwAuthenticate` (`www-authenticate`), `XContentTypeOptions` (`x-content-type-options`) and `XFrameOptions` (`x-frame-options`).

Those that the server or the client writes itself, like `content-length` and `connection`, are not there. Headers with another name come later.

[Back to API](#api)

#### FormFile

A file sent by a [form](#forms):

- `sent_name`: its name, as the client wrote it. Browsers write a `"` in it as `%22`, and nothing tells it from a real `%22`, so it stays;
- `sent_type`: the type the client says it has, like `image/png`, or `Maybe.None` when it says none;
- `content`: its [Bytes](#raw-bytes).

The name and the type can lie: do not use the name as a path, nor trust the type.

A program can make one, to test a function that takes it:

```typescript
from vex import FormFile
from vex import Maybe

variable photo: FormFile = FormFile(sent_name = "photo.png", sent_type = Maybe.Some(value = "image/png"), content = "not a real photo".to_bytes())
```

[Back to API](#api)

#### WebSocket

A WebSocket is an open connection carrying messages both ways, given to the handler of [HttpResponse.websocket](#websocket-httpresponse-static) on a server, or of [open](#open-websocketrequest) on a client: see [WebSockets](#websockets). It can be given to functions and to spawned tasks, and used by several at once.

- [receive (WebSocket)](#receive-websocket)
- [send (WebSocket)](#send-websocket)
- [send_bytes (WebSocket)](#send_bytes-websocket)
- [close (WebSocket)](#close-websocket)

##### receive (WebSocket)

Waits for the next message, up to `within`. Fails with a [WebSocketError](#websocket-errors): a `TimeoutError` once no message came within that time, which leaves the socket usable, or the error saying why the socket is closed.

<!-- skip -->
```typescript
async function (socket: WebSocket) receive(within: Duration = Duration(value = 1, unit = DurationUnit.Hours)): Result<WebSocketMessage, WebSocketError>
```

[Back to WebSocket](#websocket)

##### send (WebSocket)

Sends a text, and waits until the system took it, up to `within`. Messages of several tasks are sent one after the other, never mixed. Fails with a [WebSocketError](#websocket-errors): a `TimeoutError` once the time is over, which cuts the connection, or the error saying why the socket is closed. `Result.Ok` does not say that the other side read the message.

<!-- skip -->
```typescript
async function (socket: WebSocket) send(text: String, within: Duration): Result<Nothing, WebSocketError>
```

[Back to WebSocket](#websocket)

##### send_bytes (WebSocket)

Sends [Bytes](#bytes), like [send](#send-websocket) does a text.

<!-- skip -->
```typescript
async function (socket: WebSocket) send_bytes(bytes: Bytes, within: Duration): Result<Nothing, WebSocketError>
```

[Back to WebSocket](#websocket)

##### close (WebSocket)

Closes the socket, with a code and a reason like those of a [WebSocketClose](#websocketclose), without waiting for the other side to answer. A message not received yet is dropped, and every task waiting on the socket gets a `WebSocketClosedError`. Closing a closed socket does nothing. The other side has 5 seconds to answer, then the connection ends anyway.

<!-- skip -->
```typescript
async function (socket: WebSocket) close(code: Integer, reason: String): Nothing
```

[Back to WebSocket](#websocket)

[Back to API](#api)

#### WebSocketMessage

What [receive](#receive-websocket) gives: a [union](#unions) of `WebSocketText`, with a field `text`, a [String](#string), and `WebSocketBytes`, with a field `bytes`, [Bytes](#bytes). All three are imported from `vex`. A text holding a byte 0, which no String holds, closes the socket like one that is not UTF-8.

```typescript
from vex import Integer
from vex import WebSocketBytes
from vex import WebSocketMessage
from vex import WebSocketText

variable message: WebSocketMessage = WebSocketText(text = "hello")

// 5
variable size: Integer = match message {
  WebSocketText -> message.text.to_bytes().length()
  WebSocketBytes -> message.bytes.length()
}
```

[Back to API](#api)

#### WebSocketText

A text that came through a [WebSocket](#websocket), in its field `text`. It is one of the two types of [WebSocketMessage](#websocketmessage).

[Back to API](#api)

#### WebSocketBytes

Raw data that came through a [WebSocket](#websocket), in its field `bytes`. It is one of the two types of [WebSocketMessage](#websocketmessage).

[Back to API](#api)

#### WebSocketClose

What the handler of a [WebSocket](#websockets) returns: `WebSocketClose(code =, reason =)`, the code and the reason sent to the other side. The code is written in the code of the program, and checked when compiling:

- 1000 for a normal end, 1001 when leaving, 1008 for a rule of yours that was broken, 1011 for an error of the program;
- 1002, 1003, 1007, 1009, 1010, 1012, 1013 and 1014, with the meaning the protocol gives them;
- 3000 to 3999 for libraries, and 4000 to 4999 for your own.

The reason is a short text for the other side, up to 123 bytes. A longer one written in the code does not compile; one known only while running is cut, between two symbols.

```typescript
from vex import WebSocketClose

variable full: WebSocketClose = WebSocketClose(code = 4001, reason = "The room is full.")
```

[Back to API](#api)

#### WebSocketRequest

Where a client opens a [WebSocket](#websockets), a [Url](#url) that starts with `ws://` or `wss://`, and the settings of that socket: `max_message_size`, a [FileSize](#filesize), for the messages it receives, and `ping_every`, how long the server may stay silent before it is asked whether it is still there. Both are checked when compiling, once written in the code. A fourth field, `tls`, says which certificates it trusts with `wss://`. It may be left out, and is then `Tls.system()`: see [TLS](#tls).

```typescript
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import WebSocketRequest

variable request: WebSocketRequest = WebSocketRequest(url = "ws://localhost:8080/chat".to_url(), max_message_size = FileSize(value = 64, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds))
```

- [open (WebSocketRequest)](#open-websocketrequest)

##### open (WebSocketRequest)

Connects to the server, up to `within`, then runs `handler` with the open socket, and gives what it returned, of any type `T`, once the socket is closed. A socket still open then is closed with the code 1000, and the server has 5 seconds to answer. Fails with a `WebSocketConnectError` when no socket was opened: see [WebSocket errors](#websocket-errors).

<!-- skip -->
```typescript
async function (request: WebSocketRequest) open(within: Duration, handler: async function (socket: WebSocket): T): Result<T, WebSocketConnectError>
```

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import Result
from vex import WebSocket
from vex import WebSocketConnectError
from vex import WebSocketRequest

variable request: WebSocketRequest = WebSocketRequest(url = "ws://localhost:8080/chat".to_url(), max_message_size = FileSize(value = 64, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds))

// Whether the text was sent, or a ConnectionRefusedError when nothing listens on port 8080.
variable sent: Result<Boolean, WebSocketConnectError> = await request.open(within = Duration(value = 5, unit = DurationUnit.Seconds), handler = async function (socket: WebSocket): Boolean {
  return match await socket.send(text = "hello", within = Duration(value = 5, unit = DurationUnit.Seconds)) {
    Result.Ok -> Boolean.True
    Result.Error -> Boolean.False
  }
})
```

[Back to WebSocketRequest](#websocketrequest)

[Back to API](#api)

#### WebSocketRoom

The [WebSockets](#websockets) that hear each other: see [Rooms](#rooms). `WebSocketRoom(capacity =)` makes an empty one. The capacity is how many texts can wait in the room for the sockets that read slowly, all of them together: a number written in the code, at least 1. A room goes anywhere, like in a field, in an anonymous function or to a spawned task: it is always the same room.

```typescript
from vex import WebSocketRoom

variable room: WebSocketRoom = WebSocketRoom(capacity = 64)
```

- [join (WebSocketRoom)](#join-websocketroom)
- [broadcast (WebSocketRoom)](#broadcast-websocketroom)

##### join (WebSocketRoom)

Puts the socket in the room until it closes, and gives each text it sends to `on_message`. When that gives a [WebSocketClose](#websocketclose), the socket leaves the room, and `join` gives it, for the handler to return. Fails with a [WebSocketError](#websocket-errors) saying why the socket closed, like when the person left. The parameter of `on_message` is always named `text`.

<!-- skip -->
```typescript
async function (room: WebSocketRoom) join(socket: WebSocket, on_message: async function (text: String): Maybe<WebSocketClose>): Result<WebSocketClose, WebSocketError>
```

[Back to WebSocketRoom](#websocketroom)

##### broadcast (WebSocketRoom)

Sends a text to every socket in the room, but those of `except`: `List<WebSocket>()` leaves out nobody. It waits for no one, and does nothing in an empty room. A socket that cannot take the text yet gets it later. When `capacity` texts wait already, the sockets still waiting for the oldest one are cut first.

<!-- skip -->
```typescript
async function (room: WebSocketRoom) broadcast(text: String, except: List<WebSocket>): Nothing
```

[Back to WebSocketRoom](#websocketroom)

[Back to API](#api)

#### Stop

A Stop says when an [HTTP server](#http-server) stops. `Stop()` makes one that a program fires with [now](#now-stop), like a test does.

```typescript
from vex import Stop

variable stop: Stop = Stop()
```

- [on_signal (Stop)](#on_signal-stop)
- [now (Stop)](#now-stop)

##### on_signal (Stop)

Gives a Stop fired by Ctrl-C, SIGTERM or SIGHUP. Once its servers stopped, the program stops by that signal: see [Tasks](#tasks).

<!-- skip -->
```typescript
function Stop.on_signal(): Stop
```

[Back to Stop](#stop)

##### now (Stop)

Fires the Stop: each server it stops stops accepting, and lets the requests in progress finish for up to its `stop_timeout`, then its `serve` gives `Result.Ok`. `now` itself does not wait: await the `serve` for that.

<!-- skip -->
```typescript
async function (stop: Stop) now(): Nothing
```

[Back to Stop](#stop)

[Back to API](#api)

#### Tls

Which certificates a program trusts, to open a safe connection: see [TLS](#tls). A `Tls` goes anywhere, like in a field or to a spawned task, and any number of connections can share it.

- [system (Tls)](#system-tls)
- [trusting (Tls)](#trusting-tls)

> [!NOTE]
> A Tls cannot be compared, and has no text and no JSON form.

##### system (Tls)

Trusts the certificates that the computer trusts, where OpenSSL finds them. They are read once, at the first connection.

<!-- skip -->
```typescript
function Tls.system(): Tls
```

```typescript
from vex import Tls

variable tls: Tls = Tls.system()
```

- **On Linux**, the package `ca-certificates` gives them. Many small containers do not have it.
- **On a Mac**, they come with the OpenSSL of Homebrew.
- The variables `SSL_CERT_FILE` and `SSL_CERT_DIR` say where to find others, as for every program that uses OpenSSL.

[Back to Tls](#tls-1)

##### trusting (Tls)

Trusts only the certificates of a text, and not those of the computer. The text is in the PEM form, the usual one, with one certificate or more. Fails with an `InvalidCertificateError` when the text has no certificate, when one of them is damaged, or when it holds something else, like a private key.

<!-- skip -->
```typescript
function Tls.trusting(certificates: String): Result<Tls, InvalidCertificateError>
```

```typescript
from vex import InvalidCertificateError
from vex import Result
from vex import Tls

// Result.Error: "There is no certificate in the text: one starts with -----BEGIN CERTIFICATE-----."
variable tls: Result<Tls, InvalidCertificateError> = Tls.trusting(certificates = "db.example.com")
```

- **Each certificate is trusted for itself**, whoever signed it: that of an authority, for every server it signs, or that of one server.
- **What is written between the certificates is left out**: files often have comments there.

[Back to Tls](#tls-1)

[Back to API](#api)

#### Port

Where a program listens or connects on a computer: a number from 1 to 65535. An [HttpServer](#httpserver), a [Tcp](#tcp-1) and a [PostgreSqlConnection](#postgresqlconnection) take one.

<!-- skip -->
```typescript
type Port {
  value: Integer
}
```

Like a type that [checks its values](#check-at-instantiation-new), a Port written in the code is checked while compiling, so it gives the Port directly: `Port(value = 70000)` does not compile. One with a number known only while running gives a Result, with an `InvalidPortError` when it is not a port:

```typescript
from vex import ConversionError
from vex import Integer
from vex import InvalidPortError
from vex import Port
from vex import Result
from vex import String

union PortTextError {
  ConversionError
  InvalidPortError
}

variable web: Port = Port(value = 443)

function (text: String) read_port(): Result<Port, PortTextError> {
  variable number: Integer = try text.to_integer()

  return Port(value = number)
}
```

- **An Integer is never converted**: `port = 8080` does not compile, and the message says to write `port = Port(value = 8080)`.
- **Port 0 is refused.** For the computer, it means "any free port", and the program would not know which one it got.
- **It says nothing about what listens there**, nor whether your program may use it: see `PortInUseError` and `PortPermissionError` in [HTTP errors](#http-errors).
- **In JSON, it is a number.** In a database, it is not the type of a column: read an `Integer`, then make the `Port`.

- [to_string (Port)](#to_string-port)

##### to_string (Port)

Gives the number as a text. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (port: Port) to_string(): String
```

```typescript
from vex import Port
from vex import String

variable port: Port = Port(value = 8080)

// http://localhost:8080
variable address: String = "http://localhost:${port}"
```

[Back to Port](#port)

[Back to API](#api)

#### Url

Where a request goes, where to connect, or the site of a page: see [URLs](#urls). An [HttpRequest](#httprequest), a [WebSocketRequest](#websocketrequest), the `origins` of an [HttpServer](#httpserver), a [Tcp](#tcp-1) and a [PostgreSqlConnection](#postgresqlconnection) take one.

It is made from its parts, or read from a whole text with [to_url](#to_url-string). These are arguments, not fields: a Url keeps its text, and the functions below read it.

<!-- skip -->
```typescript
type Url {
  scheme: UrlScheme
  base: String
  domain: Maybe<Domain> = Maybe.None
  port: Maybe<Port> = Maybe.None
  path: UrlPath = UrlPath.root()
  query: Map<String, String> = Map<String, String>()
}
```

```typescript
from vex import Domain
from vex import InvalidUrlError
from vex import Maybe
from vex import Result
from vex import String
from vex import Url
from vex import UrlPath
from vex import UrlScheme

// https://example.com/books?page=2
variable books: Url = Url(
  scheme = UrlScheme.Https,
  base = "example",
  domain = Maybe.Some(value = Domain.Com),
  path = UrlPath(segments = ["books"]),
  query = ["page": "2"]
)

// The same, from its text
variable same: Url = "https://example.com/books?page=2".to_url()

// Known only when the program runs: a Result.
function (host: String) site(): Result<Url, InvalidUrlError> {
  return Url(scheme = UrlScheme.Https, base = host)
}
```

- **It gives the Url directly when everything is written in the code**, and a Result otherwise, like a type that [checks its values](#check-at-instantiation-new).
- **`base` is only a host**: a scheme, a port, a path or a `@` inside is an `InvalidUrlError`, so it never changes the rest of the URL. An IPv6 address is written without its brackets, like `::1`.
- **`domain`, `port`, `path` and `query` can be left out.** The URL then says nothing of them, but a `tcp://` always has a port.
- **The path is a [UrlPath](#urlpath)**, and the query is written like by [with_query](#with_query-url).

- [scheme (Url)](#scheme-url)
- [host (Url)](#host-url)
- [port (Url)](#port-url)
- [path (Url)](#path-url)
- [query (Url)](#query-url)
- [with_port (Url)](#with_port-url)
- [with_path (Url)](#with_path-url)
- [with_query (Url)](#with_query-url)
- [to_string (Url)](#to_string-url)

##### scheme (Url)

Gives how the URL starts, a [UrlScheme](#urlscheme).

<!-- skip -->
```typescript
function (url: Url) scheme(): UrlScheme
```

```typescript
from vex import UrlScheme

// UrlScheme.Https
variable scheme: UrlScheme = "https://example.com/books".to_url().scheme()
```

[Back to Url](#url)

##### host (Url)

Gives the name or the address of the server, as it is written, with its base and its domain together. An IPv6 address comes without its brackets.

<!-- skip -->
```typescript
function (url: Url) host(): String
```

```typescript
from vex import String

// "example.com"
variable host: String = "https://example.com:8443/books".to_url().host()

// "::1"
variable address: String = "http://[::1]:8080".to_url().host()
```

[Back to Url](#url)

##### port (Url)

Gives the [Port](#port) of the URL. When it says none, it is the one that every client uses then: 80 for `http://` and `ws://`, 443 for `https://` and `wss://`.

<!-- skip -->
```typescript
function (url: Url) port(): Port
```

```typescript
from vex import Port

// 443
variable port: Port = "https://example.com/books".to_url().port()
```

[Back to Url](#url)

##### path (Url)

Gives the path, as a [UrlPath](#urlpath). A URL with no path gives `/`.

A path is always written the same way there, so `/a:b` and `/a%3Ab` are equal. The text of the URL does not change.

<!-- skip -->
```typescript
function (url: Url) path(): UrlPath
```

```typescript
from vex import List
from vex import String
from vex import UrlPath

// /books/Dune%20Messiah
variable path: UrlPath = "https://example.com/books/Dune%20Messiah?page=2".to_url().path()

// ["books", "Dune Messiah"]
variable segments: List<String> = path.segments()
```

[Back to Url](#url)

##### query (Url)

Gives the parameters after the `?`, with what `%` stands for. A `+` is a space there. A parameter without a `=` has an empty text. Fails with a `DuplicateKeyError` when a name comes twice, since a [Map](#map) holds it once.

<!-- skip -->
```typescript
function (url: Url) query(): Result<Map<String, String>, DuplicateKeyError>
```

```typescript
from vex import DuplicateKeyError
from vex import Map
from vex import Result
from vex import String

// Result.Ok, with ["title": "Dune Messiah", "page": "2"]
variable query: Result<Map<String, String>, DuplicateKeyError> = "https://example.com/books?title=Dune%20Messiah&page=2".to_url().query()
```

[Back to Url](#url)

##### with_port (Url)

Gives the same URL with this [Port](#port), always written, also when it is 80 or 443.

<!-- skip -->
```typescript
function (url: Url) with_port(port: Port): Url
```

```typescript
from vex import Port
from vex import Url

// https://example.com:8443/books
variable books: Url = "https://example.com/books".to_url().with_port(port = Port(value = 8443))
```

[Back to Url](#url)

##### with_path (Url)

Gives the same URL with another path, which replaces the first one. It takes a [UrlPath](#urlpath), so a value stays one segment. [UrlPath.root()](#root-urlpath-static) writes no path.

<!-- skip -->
```typescript
function (url: Url) with_path(path: UrlPath): Url
```

```typescript
from vex import String
from vex import Url
from vex import UrlPath

variable title: String = "AC/DC"

// https://example.com/books/AC%2FDC
variable book: Url = "https://example.com".to_url().with_path(path = UrlPath(segments = ["books", title]))

// https://example.com
variable home: Url = book.with_path(path = UrlPath.root())
```

[Back to Url](#url)

##### with_query (Url)

Gives the same URL with other parameters, which replace the first ones. The names and the values are written with `%`, so a `&` or a `=` stays inside its value. An empty map leaves no parameter.

<!-- skip -->
```typescript
function (url: Url) with_query(values: Map<String, String>): Url
```

```typescript
from vex import Url

// https://example.com/books?title=Dune%20Messiah&page=2
variable search: Url = "https://example.com/books".to_url().with_query(values = ["title": "Dune Messiah", "page": "2"])
```

[Back to Url](#url)

##### to_string (Url)

Gives the text of the URL, as it was written. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (url: Url) to_string(): String
```

```typescript
from vex import String
from vex import Url

variable books: Url = "https://example.com/books".to_url()

// Read https://example.com/books
variable line: String = "Read ${books}"
```

[Back to Url](#url)

[Back to API](#api)

#### UrlPath

The path of a URL, like `/books/new`: what comes after the host, and before the `?`. It is made from its segments, which are what is between two `/`. A segment always stays one: its spaces, its accents and its `/` are written with `%`.

<!-- skip -->
```typescript
type UrlPath {
  segments: List<String>
}
```

So a link made with a value leads where the code says, whatever the value is:

```typescript
from vex import String
from vex import UrlPath

function (title: String) link(): String {
  variable path: UrlPath = UrlPath(segments = ["books", title])

  return "<a href='${path}'>Read it</a>"
}

// <a href='/books/AC%2FDC'>Read it</a>
variable link: String = "AC/DC".link()
```

- **Making one never fails**, so there is no [Result](#results) to handle. The path `/` is [UrlPath.root()](#root-urlpath-static).
- **A mistake written in the code does not compile**, and the message says what to write:
  - `["books/new"]`, since a segment has no `/`: write `["books", "new"]`;
  - `["books", "", "new"]`, which has nothing between two `/`;
  - `["books", ".."]`, which would not lead to the folder above;
  - `["caf%C3%A9"]`, which would be written twice: write `["café"]`.
- **The same text in a variable compiles**, and is written with `%`. This is how to write a name that has a `/`, like `AC/DC`.
- **An empty text at the end of the list** gives a path that ends with `/`: `["books", ""]` is `/books/`, which is not the same path as `/books`. So look at an id that comes from a user: when it is empty, `["books", id]` gives `/books/`.
- **`..` can still lead to the folder above.** In a value, it is written `%2E%2E`, but many servers read that as `..` too.
- **Two paths are equal when their segments are.** `/a%2Fb` has one segment and `/a/b` has two, so they are not equal.
- **It is not a [Path](#path)**, which is for files.
- **It has no form in JSON, and is not the type of a column** in a database: write its `to_string()`.
- **It is used wherever a path goes**: [request.path()](#path-httprequest) and [url.path()](#path-url) give one, and [with_path](#with_path-url) and the [open_to_every_site](#requests-from-other-sites) of a server take one.

- [root (UrlPath, static)](#root-urlpath-static)
- [segments (UrlPath)](#segments-urlpath)
- [starts_with (UrlPath)](#starts_with-urlpath)
- [to_string (UrlPath)](#to_string-urlpath)

##### root (UrlPath, static)

Gives the path `/`, which has no segment. An empty list written in the code does not compile, since nobody sees `/` in it. A list that is empty while running gives this path too.

<!-- skip -->
```typescript
function UrlPath.root(): UrlPath
```

```typescript
from vex import UrlPath

// /
variable home: UrlPath = UrlPath.root()
```

[Back to UrlPath](#urlpath)

##### segments (UrlPath)

Gives what is between the `/`, as plain texts: a space is a space, and no longer `%20`. The path `/` gives an empty list, and a path that ends with `/` gives an empty text at the end.

<!-- skip -->
```typescript
function (path: UrlPath) segments(): List<String>
```

```typescript
from vex import List
from vex import String
from vex import UrlPath

variable title: String = "AC/DC"
variable path: UrlPath = UrlPath(segments = ["books", title])

// ["books", "AC/DC"]
variable segments: List<String> = path.segments()
```

[Back to UrlPath](#urlpath)

##### starts_with (UrlPath)

Gives `Boolean.True` when the first segments are those of the other path. It compares whole segments: `/books/42` starts with `/books`, but `/bookshop` does not. Every path starts with `/`.

<!-- skip -->
```typescript
function (path: UrlPath) starts_with(value: UrlPath): Boolean
```

```typescript
from vex import Boolean
from vex import UrlPath

variable books: UrlPath = UrlPath(segments = ["books"])

// Boolean.True
variable is_below: Boolean = UrlPath(segments = ["books", "42"]).starts_with(value = books)

// Boolean.False
variable is_shop: Boolean = UrlPath(segments = ["bookshop"]).starts_with(value = books)
```

[Back to UrlPath](#urlpath)

##### to_string (UrlPath)

Gives the path as it is in a URL, with what is written with `%`. It has no space, no line break and no quote, so it goes in a link, in a header or in a log as it is. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (path: UrlPath) to_string(): String
```

```typescript
from vex import String
from vex import UrlPath

// "/books/Dune%20Messiah"
variable text: String = UrlPath(segments = ["books", "Dune Messiah"]).to_string()
```

[Back to UrlPath](#urlpath)

[Back to API](#api)

#### UrlScheme

How a [Url](#url) starts.

<!-- skip -->
```typescript
enumerable UrlScheme {
  Http
  Https
  Ws
  Wss
  Tcp
  PostgreSql
}
```

| Variant | Starts with | Taken by | Port left out |
|---|---|---|---|
| `Http` | `http://` | [HttpRequest](#httprequest), and `origins` | 80 |
| `Https` | `https://` | [HttpRequest](#httprequest), and `origins` | 443 |
| `Ws` | `ws://` | [WebSocketRequest](#websocketrequest) | 80 |
| `Wss` | `wss://` | [WebSocketRequest](#websocketrequest) | 443 |
| `Tcp` | `tcp://` | [Tcp](#tcp-1) | an error |
| `PostgreSql` | `postgresql://` | [PostgreSqlConnection](#postgresqlconnection) | 5432 |

`tcp://` and `postgresql://` do not say whether TLS is used: [secure](#secure-tcpconnection) and the field `tls` do.

```typescript
from vex import Boolean
from vex import UrlScheme

// Whether the scheme alone says that nobody on the way can read what is sent.
function (scheme: UrlScheme) is_safe(): Boolean {
  return match scheme {
    UrlScheme.Https
    UrlScheme.Wss -> Boolean.True
    UrlScheme.Http
    UrlScheme.Ws
    UrlScheme.Tcp
    UrlScheme.PostgreSql -> Boolean.False
  }
}

// Boolean.True
variable safe: Boolean = "https://example.com".to_url().scheme().is_safe()
```

[Back to API](#api)

#### Domain

What a host ends with, like `Domain.Com` for `example.com`. An enumerable with the 1,435 domains of the [list of IANA](https://data.iana.org/TLD/tlds-alpha-by-domain.txt). A variant is the domain with a capital and without `-`: `fr` is `Domain.Fr`, and `xn--fiqs8s` is `Domain.Xnfiqs8s`.

```typescript
from vex import Domain
from vex import Maybe
from vex import Url
from vex import UrlScheme

// https://example.co.uk
variable shop: Url = Url(scheme = UrlScheme.Https, base = "example.co", domain = Maybe.Some(value = Domain.Uk))
```

- **The list comes with `vexc`**, from 31 December 2026. A newer `vexc` brings the new domains, and keeps those that IANA removes.
- **[to_url](#to_url-string) takes any domain**, so a new one can be used before `vexc` knows it.

[Back to API](#api)

#### Tcp

A place to connect to, from its [Url](#url): `Tcp(url = "tcp://localhost:6379".to_url())`. The host is a name or an address, and the port is always there. It only says where: nothing is opened before [connect](#connect-tcp). See [Tcp](#tcp).

- [connect (Tcp)](#connect-tcp)

##### connect (Tcp)

Opens a connection. When the host has several addresses, they are tried one after the other. Fails with a [TcpConnectError](#tcp-errors).

<!-- skip -->
```typescript
async function (tcp: Tcp) connect(within: Duration): Result<TcpConnection, TcpConnectError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Result
from vex import Tcp
from vex import TcpConnectError
from vex import TcpConnection

variable opened: Result<TcpConnection, TcpConnectError> = await Tcp(url = "tcp://localhost:6379".to_url()).connect(within = Duration(value = 5, unit = DurationUnit.Seconds))
```

[Back to Tcp](#tcp-1)

[Back to API](#api)

#### TcpConnection

An open connection, given by [connect](#connect-tcp). It can go anywhere, like in a field or to a spawned task, and closes after its last use. See [Tcp](#tcp).

- [send (TcpConnection)](#send-tcpconnection)
- [receive (TcpConnection)](#receive-tcpconnection)
- [receive_exactly (TcpConnection)](#receive_exactly-tcpconnection)
- [receive_until (TcpConnection)](#receive_until-tcpconnection)
- [secure (TcpConnection)](#secure-tcpconnection)

> [!NOTE]
> A TcpConnection cannot be compared, and has no text and no JSON form.

##### send (TcpConnection)

Sends the bytes, and ends once the system took them all: the other side may not have read them yet. When several tasks send, each one waits for its turn. Fails with a [TcpError](#tcp-errors). Past `within`, the connection is cut.

<!-- skip -->
```typescript
async function (connection: TcpConnection) send(bytes: Bytes, within: Duration): Result<Nothing, TcpError>
```

[Back to TcpConnection](#tcpconnection)

##### receive (TcpConnection)

Gives what came, as soon as something did: at least one byte, and at most 64 KB. Gives `Maybe.None` once the other side ended the connection. Fails with a [TcpError](#tcp-errors).

<!-- skip -->
```typescript
async function (connection: TcpConnection) receive(within: Duration): Result<Maybe<Bytes>, TcpError>
```

This reads everything until the end:

```typescript
from vex import Bytes
from vex import Duration
from vex import DurationUnit
from vex import Maybe
from vex import Result
from vex import TcpConnection
from vex import TcpError

type Reader {
  connection: TcpConnection
}

async function (reader: Reader) all(before: Bytes): Result<Bytes, TcpError> {
  variable came: Maybe<Bytes> = try await reader.connection.receive(within = Duration(value = 5, unit = DurationUnit.Seconds))

  return match came {
    Maybe.Some(bytes: Bytes) -> {
      return again await reader.all(before = before.append(value = bytes))
    }
    Maybe.None -> Result.Ok(value = before)
  }
}
```

[Back to TcpConnection](#tcpconnection)

##### receive_exactly (TcpConnection)

Waits for `length` bytes, and gives them. What comes after them stays for the next call. Fails with a [TcpError](#tcp-errors), and what came stays for the next call too.

<!-- skip -->
```typescript
async function (connection: TcpConnection) receive_exactly(length: Integer, within: Duration): Result<Bytes, TcpError>
```

[Back to TcpConnection](#tcpconnection)

##### receive_until (TcpConnection)

Waits for a byte, from 0 to 255, and gives everything up to it, this byte included. `10` ends a line, for example. What comes after it stays for the next call. Fails with a [TcpError](#tcp-errors), and what came stays for the next call too. When the byte is not in the first `max_size` bytes, it is a `ResponseTooLargeError`, so a server cannot fill the memory.

<!-- skip -->
```typescript
async function (connection: TcpConnection) receive_until(byte: Integer, within: Duration, max_size: FileSize): Result<Bytes, TcpError>
```

[Back to TcpConnection](#tcpconnection)

##### secure (TcpConnection)

Starts [TLS](#tls), and gives the connection to use from there. The certificate must be for the host of the [Tcp](#tcp-1). Fails with a [TlsError](#tls-errors).

<!-- skip -->
```typescript
async function (connection: TcpConnection) secure(tls: Tls, within: Duration): Result<TcpConnection, TlsError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Result
from vex import Tcp
from vex import TcpConnectError
from vex import TcpConnection
from vex import Tls
from vex import TlsError

union OpenError {
  TcpConnectError
  TlsError
}

type Mail {
  server: Tcp
}

async function (mail: Mail) open(): Result<TcpConnection, OpenError> {
  variable limit: Duration = Duration(value = 5, unit = DurationUnit.Seconds)
  variable plain: TcpConnection = try await mail.server.connect(within = limit)

  return Result.Ok(value = try await plain.secure(tls = Tls.system(), within = limit))
}
```

- **The first connection cannot be used any more**: each call on it gives an error.
- **When TLS does not start, the connection is closed**, so nothing goes on in plain text by mistake.
- **Bytes that came before TLS and were not received are refused**: anybody on the way could have added them.
- **While another task sends or receives**, it gives a `ConnectionBusyError`, and the connection stays as it was.

[Back to TcpConnection](#tcpconnection)

[Back to API](#api)

#### JSON

A JSON text is read into your own types, and a value is written back as JSON, with nothing in between: `text.parse_json<Book>()` reads, `book.to_json()` writes. The body of an HTTP request or response is read the same way, with [`request.json<Book>()`](#json-httprequest) and [`response.json<Book>()`](#json-httpresponse). The compiler writes the reading and the writing of each type itself, from its fields, so a type that JSON cannot hold does not compile, and reading never guesses.

```typescript
from vex import Decimal
from vex import Integer
from vex import JsonError
from vex import List
from vex import Maybe
from vex import Result
from vex import String

type Author {
  first_name: String json "firstName"
  born: Maybe<Integer>
}

type Book {
  title: String
  price: Decimal
  authors: List<Author>
}

variable text: String = """
  {"title": "Dune", "price": 9.99, "authors": [{"firstName": "Frank", "born": 1920}]}
  """

variable title: String = match text.parse_json<Book>() {
  Result.Ok(book: Book) -> book.title
  Result.Error(error: JsonError) -> error.message()
}
```

Each type has one JSON form, the same for reading and writing:

| Type | In JSON | Example |
|---|---|---|
| `String` | A text. | `"Dune"` |
| `Integer` | A number without a fraction or an exponent, from -9223372036854775808 to 9223372036854775807. | `1965` |
| [Port](#port) | A number from 1 to 65535. | `8080` |
| [Url](#url) | Its text. | `"https://example.com/books"` |
| `Float` | Any number. It is written with the fewest digits that read back as the same Float, always with a dot or an exponent. | `4.5`, `2.0`, `1e+300` |
| `Decimal` | Any number, read from its digits as written, so nothing is rounded: `9.90` keeps its two digits after the dot, and `1.5e2` is `150`. At most 18 digits after the dot. | `9.90` |
| `Boolean` | `true` or `false`. | `true` |
| [Date](#date), [Time](#time), [DateTime](#datetime), [Instant](#instant) | Their ISO 8601 text. | `"2026-12-28"` |
| An [enumerable](#enumerables) | The name of its variant, as a text. | `"Published"` |
| `List<T>` | A list. | `["sf", "classic"]` |
| `Maybe<T>` | `null` for `Maybe.None`, otherwise its value. | `null` |
| `Map<String, T>` | An object, its keys in the map's order. | `{"2025": 120}` |
| A [type](#custom-types) | An object of its fields, in the order they are declared. | `{"title": "Dune"}` |

What reading and writing do, so nothing is hidden:

- **A field's key is its name**: `title` is `"title"`. To use another key, write it after the field's type: `first_name: String json "firstName"`. It is the key for both reading and writing, and two fields never share one. A type that has no JSON form, like one with a function in a field, takes none: nothing would use it.
- **A missing field** is an error, a `JsonMissingFieldError`, unless the field is a `Maybe`: then a missing field and `null` both give `Maybe.None`.
- **A key with no field is left out**: it is read, so it must be JSON, then ignored. A service that adds a field to what it sends does not break the program.
- **A key is once per object**: an object read into a type or a `Map` with the same key twice gives a `JsonDuplicateKeyError`, instead of keeping one of the two values. The objects of keys left out are not checked.
- **Texts**: every escape of JSON is read, `\u00e9` and the surrogate pairs of `\ud83d\ude00` too. `\u0000` is refused, since a Vex text never holds the byte 0. Writing escapes `"`, `\` and the control characters, and writes every other character as it is.
- **512 levels at most**: values nested deeper are a `JsonSyntaxError`, so no text can exhaust the program's stack.
- **Written without spaces**: `to_json()` writes no spaces and no line breaks.

Unions of types have no JSON form yet, and neither do `Map`s whose keys are not texts, a `Maybe` holding a `Maybe`, `Bytes`, `Symbol`, `Duration`, `FileSize`, `Period`, files, functions and errors. A [Secret](#secret) has none on purpose: JSON would show what it hides. A type parameter has none either: JSON needs the type itself, so generic code cannot read or write its `T`. The compiler says which field is the reason, like:

<!-- skip -->
```
Shelf has no JSON form: the field "image" of Cover is a Bytes.
```

- [parse_json (String)](#parse_json-string)
- [to_json](#to_json)

##### parse_json (String)

Reads the text as JSON into the type written after the function's name. It fails with a [JsonError](#jsonerror), which says where: `$` is the whole text, `.title` a key, `[2]` the place of an item in its list, like `$.authors[2].born`.

<!-- skip -->
```typescript
function (text: String) parse_json<T>(): Result<T, JsonError>
```

```typescript
from vex import Integer
from vex import JsonError
from vex import List
from vex import Result
from vex import String

variable text: String = "[1, 2, 3.5]"

// "The number 3.5 at $[2] is not an Integer: it has a fraction or an exponent."
variable message: String = match text.parse_json<List<Integer>>() {
  Result.Ok -> "read"
  Result.Error(error: JsonError) -> error.message()
}
```

[Back to JSON](#json)

##### to_json

Writes the value as JSON. Every type with a JSON form has it, built in.

<!-- skip -->
```typescript
function (value: T) to_json(): String
```

```typescript
from vex import Decimal
from vex import List
from vex import String

type Product {
  name: String
  unit_price: Decimal json "unitPrice"
  tags: List<String>
}

variable tea: Product = Product(name = "Tea", unit_price = Decimal(value = 4.50), tags = ["green"])

// {"name":"Tea","unitPrice":4.50,"tags":["green"]}
variable text: String = tea.to_json()
```

[Back to JSON](#json)

[Back to API](#api)

[Back to Documentation](#documentation)

[Back to summary](#summary)

#### SqlTable

A table of a database, whose columns are the fields of a type: `SqlTable<Book>`. See [SQL queries](#sql-queries).

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")
```

`books.pages` is the [column](#sqlcolumn) of the field `pages`. A column holds a `String`, an `Integer`, a `Float`, a `Decimal`, a `Boolean`, `Bytes`, a `Date`, a `Time`, a `DateTime` or an `Instant`, or a `Maybe` of one of them when it can be missing.

- [where (SqlTable)](#where-sqltable)
- [order_by (SqlTable)](#order_by-sqltable)
- [select (SqlTable)](#select-sqltable)
- [insert (SqlTable)](#insert-sqltable)
- [delete_all (SqlTable)](#delete_all-sqltable)

##### where (SqlTable)

Keeps the rows that match the [condition](#sqlcondition).

<!-- skip -->
```typescript
function (table: SqlTable<Table>) where(condition: SqlCondition<Table>): SqlFilter<Table>
```

[Back to SqlTable](#sqltable)

##### order_by (SqlTable)

Puts the rows in the order of a column. Those where it is missing come last.

<!-- skip -->
```typescript
function (table: SqlTable<Table>) order_by(column: SqlColumn<Table, Field, Value>, direction: SqlDirection): SqlOrder<Table>
```

[Back to SqlTable](#sqltable)

##### select (SqlTable)

Ends the query: it reads the columns that are the fields of `Row`. `Row` is found from where the query goes, and each of its fields must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (table: SqlTable<Table>) select<Row>(): SqlQuery<Row>
```

It takes no column: `variable titles: SqlQuery<BookTitle> = books.select()` reads those of `BookTitle`.

[Back to SqlTable](#sqltable)

##### insert (SqlTable)

Adds a row. Its fields are the columns written: each one must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (table: SqlTable<Table>) insert<Row>(row: Row): SqlChange<Table>
```

A field that is a `Maybe.None` writes a `null`. A column that is not in the row gets what the database gives it.

[Back to SqlTable](#sqltable)

##### delete_all (SqlTable)

Deletes every row. To delete some of them, start with a `where`: see [delete](#delete-sqlfilter).

<!-- skip -->
```typescript
function (table: SqlTable<Table>) delete_all(): SqlChange<Table>
```

[Back to SqlTable](#sqltable)

#### SqlColumn

A column of a [table](#sqltable), like `books.pages`. Its functions give [conditions](#sqlcondition), and not a `Boolean`: the database compares the rows, not your program.

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlColumn
from vex import SqlCondition
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

variable title: SqlColumn<Book, String, String> = books.title

// "title" = $1
variable dune: SqlCondition<Book> = title.is(value = "Dune")

// "subtitle" is distinct from $1
variable ready: SqlCondition<Book> = books.subtitle.is_not(value = Maybe.Some(value = "Draft"))

// "pages" between $1 and $2
variable medium: SqlCondition<Book> = books.pages.is_between(minimum = 100, maximum = 300)
```

In `SqlColumn<Table, Field, Value>`, `Field` is the type of the field, and `Value` is what the column is compared with. They are the same, except when the column can be missing: `books.subtitle` is a `SqlColumn<Book, Maybe<String>, String>`.

- [is (SqlColumn)](#is-sqlcolumn)
- [is_not (SqlColumn)](#is_not-sqlcolumn)
- [is_less_than (SqlColumn)](#is_less_than-sqlcolumn)
- [is_greater_than (SqlColumn)](#is_greater_than-sqlcolumn)
- [is_between (SqlColumn)](#is_between-sqlcolumn)
- [contains (SqlColumn)](#contains-sqlcolumn)
- [starts_with (SqlColumn)](#starts_with-sqlcolumn)

##### is (SqlColumn)

Finds the rows with this value.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is(value: Field): SqlCondition<Table>
```

With `Maybe.None`, it finds those where the column is missing: `"subtitle" is null`.

[Back to SqlColumn](#sqlcolumn)

##### is_not (SqlColumn)

Finds the rows with another value, and those where the column is missing.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is_not(value: Field): SqlCondition<Table>
```

With `Maybe.None`, it finds those where the column is there: `"subtitle" is not null`.

[Back to SqlColumn](#sqlcolumn)

##### is_less_than (SqlColumn)

Finds the rows with a smaller value. A row where the column is missing is not found.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is_less_than(value: Value): SqlCondition<Table>
```

[Back to SqlColumn](#sqlcolumn)

##### is_greater_than (SqlColumn)

Finds the rows with a larger value. A row where the column is missing is not found.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is_greater_than(value: Value): SqlCondition<Table>
```

[Back to SqlColumn](#sqlcolumn)

##### is_between (SqlColumn)

Finds the rows with a value between two others, both included. A row where the column is missing is not found.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is_between(minimum: Value, maximum: Value): SqlCondition<Table>
```

[Back to SqlColumn](#sqlcolumn)

##### contains (SqlColumn)

Finds the rows whose text has this one inside. Only for a column that holds a `String`.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) contains(value: String): SqlCondition<Table>
```

It writes a `like`, where `%` and `_` usually stand for any text and any character. Here, those of the value are plain characters, so `contains(value = "100%")` finds `100%`.

`Dune` is not found when it looks for `dune`: uppercase and lowercase letters are different, in PostgreSQL and in SQLite.

[Back to SqlColumn](#sqlcolumn)

##### starts_with (SqlColumn)

Finds the rows whose text starts with this one. The rest is like [contains](#contains-sqlcolumn).

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) starts_with(value: String): SqlCondition<Table>
```

[Back to SqlColumn](#sqlcolumn)

#### SqlCondition

Which rows of a table a query reads or changes. A [column](#sqlcolumn) gives one.

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlCondition
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

// ("pages" < $1 or "title" = $2)
variable kept: SqlCondition<Book> = books.pages.is_less_than(value = 200).or(value = books.title.is(value = "Dune"))
```

A `SqlCondition<Book>` is only for a `SqlTable<Book>`: with another table, the program does not compile.

- [and (SqlCondition)](#and-sqlcondition)
- [or (SqlCondition)](#or-sqlcondition)

##### and (SqlCondition)

Finds the rows that match both conditions.

<!-- skip -->
```typescript
function (condition: SqlCondition<Table>) and(value: SqlCondition<Table>): SqlCondition<Table>
```

[Back to SqlCondition](#sqlcondition)

##### or (SqlCondition)

Finds the rows that match one of the conditions, or both.

<!-- skip -->
```typescript
function (condition: SqlCondition<Table>) or(value: SqlCondition<Table>): SqlCondition<Table>
```

Each `and` and `or` is written between parentheses, so they are read in the order of your code.

[Back to SqlCondition](#sqlcondition)

#### SqlFilter

The rows of a table that a `where` keeps. A [table](#sqltable) gives one.

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlChange
from vex import SqlFilter
from vex import SqlQuery
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

variable long_books: SqlFilter<Book> = books.where(condition = books.pages.is_greater_than(value = 500))

// select "title", "subtitle", "pages" from "books" where "pages" > $1
variable read: SqlQuery<Book> = long_books.select()

// delete from "books" where "pages" > $1
variable removed: SqlChange<Book> = long_books.delete()
```

- [where (SqlFilter)](#where-sqlfilter)
- [order_by (SqlFilter)](#order_by-sqlfilter)
- [select (SqlFilter)](#select-sqlfilter)
- [set (SqlFilter)](#set-sqlfilter)
- [delete (SqlFilter)](#delete-sqlfilter)

##### where (SqlFilter)

Keeps the rows that also match this condition.

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) where(condition: SqlCondition<Table>): SqlFilter<Table>
```

[Back to SqlFilter](#sqlfilter)

##### order_by (SqlFilter)

Puts the rows in the order of a column. Those where it is missing come last.

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) order_by(column: SqlColumn<Table, Field, Value>, direction: SqlDirection): SqlOrder<Table>
```

[Back to SqlFilter](#sqlfilter)

##### select (SqlFilter)

Ends the query: it reads the columns that are the fields of `Row`. `Row` is found from where the query goes, and each of its fields must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) select<Row>(): SqlQuery<Row>
```

[Back to SqlFilter](#sqlfilter)

##### set (SqlFilter)

Says what changes in these rows: see [SqlUpdate](#sqlupdate).

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) set(column: SqlColumn<Table, Field, Value>, value: Field): SqlUpdate<Table>
```

[Back to SqlFilter](#sqlfilter)

##### delete (SqlFilter)

Deletes these rows.

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) delete(): SqlChange<Table>
```

[Back to SqlFilter](#sqlfilter)

#### SqlOrder

Rows of a table, in an order. `order_by` gives one.

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlDirection
from vex import SqlQuery
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

// ... order by "pages" desc, "title" asc limit $1
variable ten_longest: SqlQuery<Book> = books
  .order_by(column = books.pages, direction = SqlDirection.Descending)
  .order_by(column = books.title, direction = SqlDirection.Ascending)
  .limit(value = 10)
  .select()
```

- [order_by (SqlOrder)](#order_by-sqlorder)
- [limit (SqlOrder)](#limit-sqlorder)
- [select (SqlOrder)](#select-sqlorder)

##### order_by (SqlOrder)

Puts in order the rows that the columns before leave equal.

<!-- skip -->
```typescript
function (order: SqlOrder<Table>) order_by(column: SqlColumn<Table, Field, Value>, direction: SqlDirection): SqlOrder<Table>
```

[Back to SqlOrder](#sqlorder)

##### limit (SqlOrder)

Keeps so many rows, from the first one.

<!-- skip -->
```typescript
function (order: SqlOrder<Table>) limit(value: Integer): SqlLimit<Table>
```

The value is not checked by your program: PostgreSQL refuses a negative one, and SQLite then gives every row.

[Back to SqlOrder](#sqlorder)

##### select (SqlOrder)

Ends the query: it reads the columns that are the fields of `Row`. `Row` is found from where the query goes, and each of its fields must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (order: SqlOrder<Table>) select<Row>(): SqlQuery<Row>
```

[Back to SqlOrder](#sqlorder)

#### SqlLimit

The first rows of a table, in an order: `limit` gives one, on a [SqlOrder](#sqlorder).

- [select (SqlLimit)](#select-sqllimit)

##### select (SqlLimit)

Ends the query: it reads the columns that are the fields of `Row`. `Row` is found from where the query goes, and each of its fields must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (limit: SqlLimit<Table>) select<Row>(): SqlQuery<Row>
```

[Back to SqlLimit](#sqllimit)

#### SqlUpdate

Rows of a table, and what changes in them. `set` gives one, on a [SqlFilter](#sqlfilter).

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlChange
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

// update "books" set "pages" = $1, "subtitle" = $2 where "title" = $3
variable corrected: SqlChange<Book> = books
  .where(condition = books.title.is(value = "Dune"))
  .set(column = books.pages, value = 604)
  .set(column = books.subtitle, value = Maybe.None)
  .update()
```

- [set (SqlUpdate)](#set-sqlupdate)
- [update (SqlUpdate)](#update-sqlupdate)

##### set (SqlUpdate)

Changes another column. `Maybe.None` writes a `null`.

<!-- skip -->
```typescript
function (update: SqlUpdate<Table>) set(column: SqlColumn<Table, Field, Value>, value: Field): SqlUpdate<Table>
```

[Back to SqlUpdate](#sqlupdate)

##### update (SqlUpdate)

Ends the change.

<!-- skip -->
```typescript
function (update: SqlUpdate<Table>) update(): SqlChange<Table>
```

[Back to SqlUpdate](#sqlupdate)

#### SqlQuery

A query that reads rows, whose columns are the fields of `Row`. A `select()` gives one, a `returning()` too, or [a text](#queries-written-as-a-text).

Two queries can be compared, so a test needs no database:

```typescript
from vex import Assert
from vex import AssertionError
from vex import Integer
from vex import List
from vex import Nothing
from vex import Result
from vex import SqlQuery
from vex import SqlTable
from vex import String
from vex import Test

type Book {
  title: String
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

variable tests: List<Test> = [
  Test(name = "long books", run = function (): Result<Nothing, AssertionError> {
    variable query: SqlQuery<Book> = books.where(condition = books.pages.is_greater_than(value = 500)).select()

    return Assert.equal(actual = query, expected = SqlQuery.from_text(
      sql = """
        select "title", "pages" from "books" where "pages" > $1
        """,
      values = [500]
    ))
  })
]

return await Test.run(tests = tests)
```

- [sql (SqlQuery)](#sql-sqlquery)
- [from_text (SqlQuery)](#from_text-sqlquery)

##### sql (SqlQuery)

Gives the text of the query, where `$1`, `$2` and the next ones stand for the values. The values are not in it, so it can go in a log.

<!-- skip -->
```typescript
function (query: SqlQuery<Row>) sql(): String
```

[Back to SqlQuery](#sqlquery)

##### from_text (SqlQuery)

Makes a query from a text written in the code, with its values. See [Queries written as a text](#queries-written-as-a-text).

<!-- skip -->
```typescript
function SqlQuery<Row>.from_text(sql: String, values: [...]): SqlQuery<Row>
```

The values are written between `[` and `]`, and can be of different types. With none, write `values = []`.

[Back to SqlQuery](#sqlquery)

#### SqlChange

A query that changes rows of a table. [insert](#insert-sqltable), [update](#update-sqlupdate), [delete](#delete-sqlfilter) and [delete_all](#delete_all-sqltable) give one, or a text. A text that changes no table of your program is a `SqlChange<Nothing>`:

```typescript
from vex import Nothing
from vex import SqlChange

variable indexed: SqlChange<Nothing> = SqlChange.from_text(sql = "create index on books (pages)", values = [])
```

- [sql (SqlChange)](#sql-sqlchange)
- [returning (SqlChange)](#returning-sqlchange)
- [from_text (SqlChange)](#from_text-sqlchange)

##### sql (SqlChange)

Gives the text of the change, like [the one of a query](#sql-sqlquery).

<!-- skip -->
```typescript
function (change: SqlChange<Table>) sql(): String
```

[Back to SqlChange](#sqlchange)

##### returning (SqlChange)

Reads the rows changed, once they are: the `id` that the database gave to a new row, for example. It finds the columns like [select](#select-sqltable).

<!-- skip -->
```typescript
function (change: SqlChange<Table>) returning<Row>(): SqlQuery<Row>
```

[Back to SqlChange](#sqlchange)

##### from_text (SqlChange)

Makes a change from a text written in the code, with its values. See [Queries written as a text](#queries-written-as-a-text).

<!-- skip -->
```typescript
function SqlChange<Table>.from_text(sql: String, values: [...]): SqlChange<Table>
```

[Back to SqlChange](#sqlchange)

#### SqlDirection

The two ways to put rows in order: `SqlDirection.Ascending`, from the smallest, and `SqlDirection.Descending`, from the largest. See [SqlOrder](#sqlorder).

[Back to API](#api)

#### SqlValue

A contract, for a type of yours that is a value of a query [written as a text](#queries-written-as-a-text):

<!-- skip -->
```typescript
contract SqlValue {
  to_sql(): String
}
```

`to_sql` gives the value as a text. PostgreSQL reads it with the type of the column, and SQLite takes it as a text.

```typescript
from vex import SqlQuery
from vex import SqlValue
from vex import String

type Isbn implements SqlValue {
  digits: String
}

function (isbn: Isbn) to_sql(): String {
  return isbn.digits
}

type BookTitle {
  title: String
}

variable found: SqlQuery<BookTitle> = SqlQuery.from_text(
  sql = "select title from books where isbn = $1",
  values = [Isbn(digits = "9780441013593")]
)
```

A type of yours cannot be the field of a table yet.

[Back to API](#api)

#### PostgreSqlConnection

A PostgreSQL database, and the connections to it that the tasks share. See [PostgreSQL](#postgresql).

<!-- skip -->
```typescript
type PostgreSqlConnection {
  url: Url
  database: String
  user: String
  password: Maybe<Secret<String>>
  tls: Maybe<Tls>
  max_connections: Integer
}
```

- [query (PostgreSqlConnection)](#query-postgresqlconnection)
- [execute (PostgreSqlConnection)](#execute-postgresqlconnection)
- [transaction (PostgreSqlConnection)](#transaction-postgresqlconnection)
- [commit_all (PostgreSqlConnection)](#commit_all-postgresqlconnection)

> [!NOTE]
> A PostgreSqlConnection cannot be compared, and has no text and no JSON form. Its fields cannot be read.

##### query (PostgreSqlConnection)

Runs a [query](#sqlquery), and gives its rows. The type of the rows is the one of the query.

<!-- skip -->
```typescript
async function (connection: PostgreSqlConnection) query<Row>(query: SqlQuery<Row>, within: Duration): Result<List<Row>, PostgreSqlQueryError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import List
from vex import Maybe
from vex import PostgreSqlConnection
from vex import PostgreSqlQueryError
from vex import Result
from vex import SqlQuery
from vex import String

type AuthorCount {
  author: String
  books: Integer
}

variable connection: PostgreSqlConnection = PostgreSqlConnection(
  url = "postgresql://localhost:5432".to_url(),
  database = "library",
  user = "librarian",
  password = Maybe.None,
  tls = Maybe.None,
  max_connections = 10
)
variable query: SqlQuery<AuthorCount> = SqlQuery.from_text(
  sql = "select author, count(*) as books from books group by author",
  values = []
)

variable authors: Result<List<AuthorCount>, PostgreSqlQueryError> = await connection.query(
  query = query,
  within = Duration(value = 5, unit = DurationUnit.Seconds)
)
```

[Back to PostgreSqlConnection](#postgresqlconnection)

##### execute (PostgreSqlConnection)

Makes a [change](#sqlchange), and gives how many rows were inserted, updated or deleted. This is `0` for a change that is not about rows, like `create table`.

<!-- skip -->
```typescript
async function (connection: PostgreSqlConnection) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, PostgreSqlExecuteError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import Maybe
from vex import Nothing
from vex import PostgreSqlConnection
from vex import PostgreSqlExecuteError
from vex import Result
from vex import SqlChange

variable connection: PostgreSqlConnection = PostgreSqlConnection(
  url = "postgresql://localhost:5432".to_url(),
  database = "library",
  user = "librarian",
  password = Maybe.None,
  tls = Maybe.None,
  max_connections = 10
)
variable change: SqlChange<Nothing> = SqlChange.from_text(sql = "create index on books (pages)", values = [])

// Result.Ok(value = 0)
variable changed: Result<Integer, PostgreSqlExecuteError> = await connection.execute(
  change = change,
  within = Duration(value = 30, unit = DurationUnit.Seconds)
)
```

[Back to PostgreSqlConnection](#postgresqlconnection)

##### transaction (PostgreSqlConnection)

Runs a [transaction](#transactions). The function given ends with a `SqlCommit` or a `SqlRollback`, and `transaction` gives it back. A function that gives neither does not compile.

<!-- skip -->
```typescript
async function (connection: PostgreSqlConnection) transaction<Committed, RolledBack>(within: Duration, with: async function (transaction: PostgreSqlTransaction): Result<SqlTransactionOutcome<Committed, RolledBack>, PostgreSqlTransactionError>): Result<SqlTransactionOutcome<Committed, RolledBack>, PostgreSqlTransactionError>
```

There is an example in [Transactions](#transactions).

[Back to PostgreSqlConnection](#postgresqlconnection)

##### commit_all (PostgreSqlConnection)

Runs a [transaction](#transactions) that commits when the function given ends with a `Result.Ok`, and gives its value. An error of the database undoes everything.

<!-- skip -->
```typescript
async function (connection: PostgreSqlConnection) commit_all<T>(within: Duration, with: async function (transaction: PostgreSqlTransaction): Result<T, PostgreSqlTransactionError>): Result<T, PostgreSqlTransactionError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import Maybe
from vex import Nothing
from vex import PostgreSqlConnection
from vex import PostgreSqlTransaction
from vex import PostgreSqlTransactionError
from vex import Result
from vex import SqlTable
from vex import String

type Author {
  name: String
}

type Book {
  title: String
  author: String
}

variable authors: SqlTable<Author> = SqlTable(name = "authors")
variable books: SqlTable<Book> = SqlTable(name = "books")
variable limit: Duration = Duration(value = 5, unit = DurationUnit.Seconds)
variable connection: PostgreSqlConnection = PostgreSqlConnection(
  url = "postgresql://localhost:5432".to_url(),
  database = "library",
  user = "librarian",
  password = Maybe.None,
  tls = Maybe.None,
  max_connections = 10
)

// Result.Ok, or an error, and then neither row is there.
variable added: Result<Nothing, PostgreSqlTransactionError> = await connection.commit_all(
  within = Duration(value = 10, unit = DurationUnit.Seconds),
  with = async function (transaction: PostgreSqlTransaction): Result<Nothing, PostgreSqlTransactionError> {
    variable author: Integer = try await transaction.execute(change = authors.insert(row = Author(name = "Frank Herbert")), within = limit)
    variable book: Integer = try await transaction.execute(change = books.insert(row = Book(title = "Dune", author = "Frank Herbert")), within = limit)

    return Result.Ok
  }
)
```

> [!WARNING]
> A refusal by your program is not an error of the database: a `Result.Ok` that means "this book is already lent" keeps what came before it. Use [transaction](#transaction-postgresqlconnection) when your program can refuse.

[Back to PostgreSqlConnection](#postgresqlconnection)

[Back to API](#api)

#### PostgreSqlTransaction

What the function given to [transaction](#transaction-postgresqlconnection) or [commit_all](#commit_all-postgresqlconnection) runs its queries on. See [Transactions](#transactions).

- [query (PostgreSqlTransaction)](#query-postgresqltransaction)
- [execute (PostgreSqlTransaction)](#execute-postgresqltransaction)

> [!NOTE]
> A PostgreSqlTransaction is only made by a PostgreSqlConnection. It cannot be compared, and has no text and no JSON form.

##### query (PostgreSqlTransaction)

Like [query](#query-postgresqlconnection) on the connection, inside the transaction. Any error ends the transaction.

<!-- skip -->
```typescript
async function (transaction: PostgreSqlTransaction) query<Row>(query: SqlQuery<Row>, within: Duration): Result<List<Row>, PostgreSqlTransactionError>
```

[Back to PostgreSqlTransaction](#postgresqltransaction)

##### execute (PostgreSqlTransaction)

Like [execute](#execute-postgresqlconnection) on the connection, inside the transaction. Any error ends the transaction.

<!-- skip -->
```typescript
async function (transaction: PostgreSqlTransaction) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, PostgreSqlTransactionError>
```

[Back to PostgreSqlTransaction](#postgresqltransaction)

[Back to API](#api)

#### Sqlite

A SQLite database, in a file or in memory. See [SQLite](#sqlite).

- [create (Sqlite)](#create-sqlite)
- [open (Sqlite)](#open-sqlite)
- [in_memory (Sqlite)](#in_memory-sqlite)
- [query (Sqlite)](#query-sqlite)
- [execute (Sqlite)](#execute-sqlite)
- [transaction (Sqlite)](#transaction-sqlite)
- [commit_all (Sqlite)](#commit_all-sqlite)

> [!NOTE]
> A Sqlite cannot be compared, and has no text and no JSON form. Its fields cannot be read.

##### create (Sqlite)

Makes a new file, with an empty database. It fails when the file exists.

<!-- skip -->
```typescript
async function Sqlite.create(path: Path): Result<Sqlite, SqliteOpenError>
```

[Back to Sqlite](#sqlite-1)

##### open (Sqlite)

Opens the database of a file. It fails when the file does not exist.

<!-- skip -->
```typescript
async function Sqlite.open(path: Path): Result<Sqlite, SqliteOpenError>
```

This opens a file, or makes it the first time:

```typescript
from vex import Boolean
from vex import File
from vex import Path
from vex import Result
from vex import Sqlite
from vex import SqliteOpenError

type Storage {
  path: Path
}

async function (storage: Storage) database(): Result<Sqlite, SqliteOpenError> {
  return match await File(path = storage.path).exists() {
    Boolean.True -> await Sqlite.open(path = storage.path)
    Boolean.False -> await Sqlite.create(path = storage.path)
  }
}
```

An empty file is an empty database.

[Back to Sqlite](#sqlite-1)

##### in_memory (Sqlite)

Gives a new database that writes nothing on the disk. Each call gives another one.

<!-- skip -->
```typescript
function Sqlite.in_memory(): Sqlite
```

It suits a [test](#testing): each one gets a database of its own.

```typescript
from vex import Assert
from vex import AssertionError
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import List
from vex import Nothing
from vex import Result
from vex import SqlChange
from vex import Sqlite
from vex import SqliteExecuteError
from vex import Test

type Shelf {
  database: Sqlite
}

async function (shelf: Shelf) prepare(): Result<Integer, SqliteExecuteError> {
  variable change: SqlChange<Nothing> = SqlChange.from_text(sql = "create table books (title text not null)", values = [])

  return await shelf.database.execute(change = change, within = Duration(value = 1, unit = DurationUnit.Seconds))
}

variable tests: List<Test> = [
  Test(name = "a new shelf", run = async function (): Result<Nothing, AssertionError> {
    return match await Shelf(database = Sqlite.in_memory()).prepare() {
      Result.Ok(changed: Integer) -> Assert.equal(actual = changed, expected = 0)
      Result.Error(error: SqliteExecuteError) -> Assert.fail(message = error.message())
    }
  })
]

return await Test.run(tests = tests)
```

[Back to Sqlite](#sqlite-1)

##### query (Sqlite)

Runs a [query](#sqlquery), and gives its rows. The type of the rows is the one of the query.

<!-- skip -->
```typescript
async function (database: Sqlite) query<Row>(query: SqlQuery<Row>, within: Duration): Result<List<Row>, SqliteQueryError>
```

[Back to Sqlite](#sqlite-1)

##### execute (Sqlite)

Makes a [change](#sqlchange), and gives how many rows were inserted, updated or deleted. This is `0` for a change that is not about rows, like `create table`.

<!-- skip -->
```typescript
async function (database: Sqlite) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, SqliteExecuteError>
```

A text holds one query: with several, it is an error, and none runs.

[Back to Sqlite](#sqlite-1)

##### transaction (Sqlite)

Runs a [transaction](#transactions-in-sqlite). The function given ends with a `SqlCommit` or a `SqlRollback`, and `transaction` gives it back.

<!-- skip -->
```typescript
async function (database: Sqlite) transaction<Committed, RolledBack>(within: Duration, with: async function (transaction: SqliteTransaction): Result<SqlTransactionOutcome<Committed, RolledBack>, SqliteTransactionError>): Result<SqlTransactionOutcome<Committed, RolledBack>, SqliteTransactionError>
```

There is an example in [Transactions](#transactions), which is written the same way for PostgreSQL.

[Back to Sqlite](#sqlite-1)

##### commit_all (Sqlite)

Runs a [transaction](#transactions-in-sqlite) that commits when the function given ends with a `Result.Ok`, and gives its value. An error of the database undoes everything.

<!-- skip -->
```typescript
async function (database: Sqlite) commit_all<T>(within: Duration, with: async function (transaction: SqliteTransaction): Result<T, SqliteTransactionError>): Result<T, SqliteTransactionError>
```

There is an example in [Transactions in SQLite](#transactions-in-sqlite).

[Back to Sqlite](#sqlite-1)

[Back to API](#api)

#### SqliteTransaction

What the function given to [transaction](#transaction-sqlite) or [commit_all](#commit_all-sqlite) runs its queries on. See [Transactions in SQLite](#transactions-in-sqlite).

- [query (SqliteTransaction)](#query-sqlitetransaction)
- [execute (SqliteTransaction)](#execute-sqlitetransaction)

> [!NOTE]
> A SqliteTransaction is only made by a Sqlite. It cannot be compared, and has no text and no JSON form.

##### query (SqliteTransaction)

Like [query](#query-sqlite) on the database, inside the transaction. Any error ends the transaction.

<!-- skip -->
```typescript
async function (transaction: SqliteTransaction) query<Row>(query: SqlQuery<Row>, within: Duration): Result<List<Row>, SqliteTransactionError>
```

[Back to SqliteTransaction](#sqlitetransaction)

##### execute (SqliteTransaction)

Like [execute](#execute-sqlite) on the database, inside the transaction. Any error ends the transaction.

<!-- skip -->
```typescript
async function (transaction: SqliteTransaction) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, SqliteTransactionError>
```

[Back to SqliteTransaction](#sqlitetransaction)

[Back to API](#api)

#### SqlTransactionOutcome

How a transaction ends, in [PostgreSQL](#transactions) and in [SQLite](#transactions-in-sqlite). Each type holds a value of yours. With nothing to say, write `SqlCommit()`, a `SqlCommit<Nothing>`.

<!-- skip -->
```typescript
union SqlTransactionOutcome<Committed, RolledBack> {
  SqlCommit<Committed>
  SqlRollback<RolledBack>
}

type SqlCommit<Committed> {
  value: Committed
}

type SqlRollback<RolledBack> {
  value: RolledBack
}
```

[Back to API](#api)

#### SqlCommit

The end of a transaction whose changes are kept, with a value of yours: see [SqlTransactionOutcome](#sqltransactionoutcome).

[Back to API](#api)

#### SqlRollback

The end of a transaction whose changes are all undone, with a value of yours: see [SqlTransactionOutcome](#sqltransactionoutcome).

[Back to API](#api)

#### Test

A test of a program: `Test(name = "keeps a valid longitude", run = function ...)`. The function gives an error when the test fails. See [Testing](#testing).

- [run (Test)](#run-test)

##### run (Test)

Runs a list of tests, prints what each one gave, and gives the exit code of the program: 0 when they all passed.

<!-- skip -->
```typescript
async function Test.run(tests: List<Test>): Integer
```

[Back to Test](#test)

[Back to API](#api)

#### Assert

Checks values inside a [test](#test). Each function gives an `AssertionError` when the check fails, to pass on with [try](#error-bubbling-try). See [Testing](#testing).

- [true (Assert)](#true-assert)
- [false (Assert)](#false-assert)
- [equal (Assert)](#equal-assert)
- [fail (Assert)](#fail-assert)

##### true (Assert)

Checks that a value is `Boolean.True`.

<!-- skip -->
```typescript
function Assert.true(value: Boolean): Result<Nothing, AssertionError>
```

[Back to Assert](#assert)

##### false (Assert)

Checks that a value is `Boolean.False`.

<!-- skip -->
```typescript
function Assert.false(value: Boolean): Result<Nothing, AssertionError>
```

[Back to Assert](#assert)

##### equal (Assert)

Checks that two values of the same type are [equal](#equality). Its error shows both.

<!-- skip -->
```typescript
function Assert.equal(actual: T, expected: T): Result<Nothing, AssertionError>
```

[Back to Assert](#assert)

##### fail (Assert)

Always fails, with a message of yours: for a line that the test must never reach.

<!-- skip -->
```typescript
function Assert.fail(message: String): Result<Nothing, AssertionError>
```

[Back to Assert](#assert)

[Back to API](#api)

## Follow us

- [Discord](https://discord.gg/Sudcxunwp): Community discussion with the team
- [X (Twitter)](https://x.com/vex_lang): To follow the latest updates

## Roadmap

Where Vex is going. Nothing here is frozen: items can move as the design evolves. Each one links to its [spec](spec/README.md), with the details and what is still to decide.

### 0.4

1. [ ] [A limit on reading the console](spec/0014-limit-on-console-input.md): `Input.line(within = ...)`
2. [ ] [A limit on awaiting a list of tasks](spec/0015-limit-on-awaiting-tasks.md): `await tasks.all(within = ...)`
3. [ ] [To fix: "1 error" with no error in the playground](spec/0065-playground-error-label.md), after running a program that is not formatted
4. [ ] [Sending mail](spec/0064-mail.md): through a mail server, with TLS

### Later

5. [ ] [`Command`](spec/0017-command.md): command line tools, with options, flags, commands inside commands, checks and `--help`
6. [ ] [HTTP bodies in pieces](spec/0019-http-streaming.md): a response of `HttpServer` sent in constant memory
7. [ ] [Type-safe regular expressions](spec/0020-regular-expressions.md)
8. [ ] [Finding files](spec/0021-finding-files.md): with these regular expressions
9. [ ] [The type of a file](spec/0022-mime.md): its `Mime`, from its first bytes
10. [ ] [Capabilities](spec/0023-capabilities.md): a program says which files and addresses it may use
11. [ ] [Constraints on type parameters](spec/0024-generic-constraints.md): what a `T` must allow
12. [ ] [Custom headers](spec/0025-custom-headers.md): like `X-Request-Id`
13. [ ] [Unused variables in gray](spec/0026-unused-variables.md): in the editor
14. [ ] [Headers on a WebSocket client](spec/0027-websocket-client-headers.md): `with_header` on a `WebSocketRequest`
15. [ ] [Indented JSON](spec/0028-indented-json.md)
16. [ ] [Unions in JSON](spec/0029-unions-in-json.md)
17. [ ] [Typed messages in `WebSocketRoom`](spec/0030-websocket-room-unions.md): with unions in JSON
18. [ ] [A `Json` value](spec/0031-json-value.md): for data whose shape is not known in advance
19. [ ] [Fakes in tests](spec/0032-fakes-in-tests.md): replacing files, the clock and the other built-ins for one test
20. [ ] [Generated tests](spec/0033-generated-tests.md): a rule, tried on many values made up by the compiler
21. [ ] [Named errors](spec/0035-named-errors.md): like `error: missing_match`
22. [ ] [`vexc --profile`](spec/0036-profiler.md): the time, the calls and the memory of each line, then of the whole run
23. [ ] [Running a program step by step](spec/0037-debugger.md): a debugger
24. [ ] [Deleting a folder and what it holds](spec/0038-deleting-folders.md): `Directory.delete(only_if_empty = Boolean.False)`
25. [ ] [Running some tests](spec/0039-filtering-tests.md): `vexc --run --filter`
26. [ ] [`vex`, ready to use on each system](spec/0040-one-binary-per-platform.md): one file to download
27. [ ] [The commands of `vex`](spec/0041-vex-commands.md): `run`, `build`, `test`, `todos`, `format` and `watch`
28. [ ] [`vex check breaking`](spec/0042-breaking-changes.md): finding what breaks the code that uses a new version
29. [ ] [Parallelism](spec/0043-parallelism.md): tasks spread over the cores
30. [ ] [Keeping the compiled runtime](spec/0044-runtime-cache.md): for faster builds
31. [ ] [Mutation tests](spec/0045-mutation-tests.md): finding the code whose tests check too little
32. [ ] [`vex check concurrency`](spec/0046-simulated-concurrency.md): tests that run the tasks in many orders
33. [ ] [`platform javascript`](spec/0047-platform-javascript.md): running in browsers
34. [ ] [`platform html`](spec/0048-platform-html.md): making static pages
35. [ ] [`vex self check` and `vex self update`](spec/0049-self-check-and-update.md)
36. [ ] [Packages](spec/0051-packages.md): the code of others in `vex_packages`, with `vex package install`, `remove`, `tree` and `why`
37. [ ] [Loops between functions](spec/0052-mutual-loops.md): two functions calling each other in constant memory
38. [ ] [Any comparable value as a key](spec/0053-own-types-as-keys.md): of a `Map`, or in a `Set`
39. [ ] [JSON Lines](spec/0055-json-lines.md)
40. [ ] [`file.aggregate_lines(...)`](spec/0056-aggregate-lines.md): a function run on each line of a file
41. [ ] [A linter](spec/0058-linter.md): improvements to code that is correct
42. [ ] [Less memory, and faster programs](spec/0061-less-memory-faster-programs.md): what was measured and is left to do
43. [ ] [`parse_json` in functions that call each other, on a Mac](spec/0062-parse-json-on-a-mac.md)
44. [ ] [`vexc --repl`, `vex repl` to test a code quickly](spec/0063-repl-code-tester.md)
45. [ ] [Storing passwords](spec/0066-storing-passwords.md): with a function that is slow on purpose, like Argon2id
46. [ ] [Encryption](spec/0067-encryption.md): hiding data with a key, and seeing whether it changed

[Back to summary](#summary)
