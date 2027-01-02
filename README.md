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
- [Zed](#zed)
- [Sublime Text](#sublime-text)
- [Autocomplete](#autocomplete)
- [Hover](#hover)
- [Going to a declaration](#going-to-a-declaration)
- [Other editors](#other-editors)

#### Visual Studio Code

The extension in [editors/vscode](editors/vscode) brings:

- highlighting;
- every error as you type, underlined in the code and listed in the Problems panel, even before saving. A click on its [name](#error-messages) opens the documentation about it;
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

#### Zed

The extension in [editors/zed](editors/zed) brings the same as the one of VS Code: highlighting, every error as you type, [autocomplete](#autocomplete), [hover](#hover), [going to a declaration](#going-to-a-declaration), the [default values](#default-values) that a call leaves out, and formatting.

It is not in Zed's own list of extensions yet, so build it with Docker Compose, from this folder:

```bash
docker compose run --rm zed
```

Then link its folder to the extensions of Zed. On macOS:

```bash
ln -sfn "$PWD/editors/zed" "$HOME/Library/Application Support/Zed/extensions/installed/vex"
```

On Linux:

```bash
ln -sfn "$PWD/editors/zed" "$HOME/.local/share/zed/extensions/installed/vex"
```

Open a `.vex` file: it is highlighted, and checked as you type. Zed runs the extension from that folder, so keep it there. To update it, pull the newer Vex, build it again, then start Zed again.

The extension starts the `vexc` of your `PATH`. The rest goes in the settings of Zed: run "zed: open settings file" from the command palette (`Cmd+Shift+P` on macOS, `Ctrl+Shift+P` elsewhere). These format each file when it is saved, and show the default values that calls leave out while you hold `Ctrl+Option` on macOS, or `Ctrl+Alt` elsewhere:

```json
{
  "languages": {
    "Vex": {
      "format_on_save": "on",
      "inlay_hints": { "toggle_on_modifiers_press": { "control": true, "alt": true } }
    }
  }
}
```

When `vexc` is not on your `PATH`, or runs with Docker, [say how to start it](editors/zed/README.md#where-vexc-is).

#### Sublime Text

The package in [editors/sublime-text/Vex](editors/sublime-text/Vex) is for Sublime Text 4. It brings highlighting, comments with `Cmd+/` or `Ctrl+/`, and indentation. With the [LSP](https://lsp.sublimetext.io) package, it also brings every error as you type, [autocomplete](#autocomplete), [hover](#hover), [going to a declaration](#going-to-a-declaration), the [default values](#default-values) that a call leaves out, and formatting each file when it is saved with `Cmd+S` or `Ctrl+S`.

First, install LSP, 2.11.0 or newer: open the command palette (`Cmd+Shift+P` on macOS, `Ctrl+Shift+P` elsewhere), run "Package Control: Install Package", then choose "LSP". When this command is missing, choose "Install Package Control..." in the Tools menu before.

Then link the package, from this folder. The link must be named `Vex`. If there is already a `Vex` folder there, delete it first. On macOS:

```bash
ln -sfn "$PWD/editors/sublime-text/Vex" "$HOME/Library/Application Support/Sublime Text/Packages/Vex"
```

On Linux:

```bash
ln -sfn "$PWD/editors/sublime-text/Vex" "$HOME/.config/sublime-text/Packages/Vex"
```

Start Sublime Text again, open the folder of your project with "File > Open Folder...", then a `.vex` file: it is highlighted, and checked as you type. Sublime Text runs the package from the folder of the repository, so keep it there. To update it, pull the newer Vex, then start Sublime Text again.

The package starts the `vexc` of your `PATH`. Otherwise, say how to start it, for all your projects: open a `.vex` file, choose "Settings - Syntax Specific" in the Preferences menu, and write the command on the right. It is a list, with each word apart. With Docker Compose, it is this one, with the path of your copy of the repository:

```json
{
  "command": [
    "docker", "compose", "-f", "/path/to/vex/docker-compose.yml",
    "run", "--rm", "-T", "-v", "$folder:$folder", "ocaml", "--lsp"
  ]
}
```

When `vexc` is installed, but not on your `PATH`, it is `["/path/to/vexc", "--lsp"]`. Save the file, then start Sublime Text again. This writes `Vex.sublime-settings`, in the `Packages/User` folder: in `Preferences.sublime-settings`, the command would be ignored. `$folder` stands for the first folder open in the window, so keep it as it is. After pulling a newer Vex, build the image again, then run "LSP: Restart Server" from the command palette.

These commands are in the command palette too:

- "LSP: Goto Definition" goes to a declaration. LSP gives it no key: `F12` is the search of Sublime Text itself, until you choose another one in "Preferences: LSP Key Bindings".
- "LSP: Toggle Inlay Hints" shows the default values that calls leave out, or hides them.
- "LSP: Troubleshoot Server" shows the command that is run, and what it answers, when no error is ever shown.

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

`Cmd+click` on a name, or `Ctrl+click` outside of macOS, opens the line that declares it, in any file of the project. So does `F12`, for the name at the cursor. In VS Code and in Zed, this is called "Go to Definition". In [Sublime Text](#sublime-text), run "LSP: Goto Definition". It works on types, functions, fields, variants, arguments and variables:

- **For a type that is made**, like `Longitude(degrees = 2.35)`: its `new`, when it has one. Anywhere else, the name of a type goes to the type.
- **For an argument**: the parameter of the function, or the field that it fills.
- **For a function called through a [contract](#contracts)**: the line of the contract, since the type is only known when the program runs.
- **For an import that has another name**, like `Server as McpServer`: the type itself.
- **For what is built in**: nowhere, since it has no file in your project. Its [hover](#hover) has a link to this documentation.

#### Other editors

`vexc --lsp` is a language server: it speaks the Language Server Protocol over its input and output, so any editor that speaks it gets the same errors, autocomplete, hover, declarations, default values and formatting. Setups for Neovim and Helix are planned: the [Tree-sitter](https://tree-sitter.github.io) grammar that colors code in Zed, in [editors/tree-sitter](editors/tree-sitter), is the kind they read too.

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
- [Standard library](STANDARD_LIBRARY.md)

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
- [Error messages](#error-messages)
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

A program needs OpenSSL 3 too when it sends an [HttpRequest](STANDARD_LIBRARY.md#send-httprequest), opens a [WebSocketRequest](STANDARD_LIBRARY.md#open-websocketrequest), connects a [Tcp](STANDARD_LIBRARY.md#connect-tcp), has a [PostgreSqlConnection](STANDARD_LIBRARY.md#postgresqlconnection) or reads certificates with [Tls.trusting](STANDARD_LIBRARY.md#trusting-tls). This is also true for `http://` and `ws://`, since a URL is only known when the program runs, and for a `Tcp` that stays in plain text. A program that is only a [server](#http-server) does not need it. `vexc` says so when the C compiler does not find it:

| | To compile | Where it runs |
| --- | --- | --- |
| Debian and Ubuntu | `libssl-dev` | `libssl3t64`, or `libssl3` before Debian 13 and Ubuntu 24.04 |
| Mac, with Homebrew | `openssl@3` | `openssl@3` |

On Linux, `ca-certificates` holds the certificates that `Tls.system()` trusts.

A program that opens a [Sqlite](STANDARD_LIBRARY.md#sqlite) needs SQLite 3.39 or newer, from 2022, in the same way. It does not need OpenSSL:

| | To compile | Where it runs |
| --- | --- | --- |
| Debian and Ubuntu | `libsqlite3-dev` | `libsqlite3-0` |
| Mac | Nothing: it comes with the C compiler. | Nothing: it comes with macOS. |

The SQLite of Ubuntu 22.04 is too old.

> [!NOTE]
> An `--os` option is planned, to compile a program for a given system, such as `--os linux`.

#### Error messages

When a program does not compile, `vexc` lists every error it finds, then how many there are. Each one says where it is, its name, what is wrong, and where this documentation explains it:

```text
main.vex:12:27
error: missing_arm
message: This match is not exhaustive, because Boolean.False is missing.
documentation: https://github.com/khalyomede/vex/blob/main/README.md#conditions

main.vex:16:20
error: unknown_function
message: Output has no function "lgo". Did you mean 'log'? It has Output.log(message = <String>).
documentation: https://github.com/khalyomede/vex/blob/main/STANDARD_LIBRARY.md#output

2 errors.
```

- **The name** is for a kind of mistake, so the errors that are corrected the same way share one. It does not change from one version of Vex to the next, even when the message does, so you can search for it. Here are [all the names](spec/0035-named-errors.md#the-names), and when each one comes.
- **The message** is about your code. A mistyped name comes with the closest one that exists. Code to write takes its own lines, after 4 spaces.
- **The link** leads to the section about what is built in, when the error is about it, like `Output` above. An error that no section explains, like a missing `)`, has no link.

Only `error:`, `message:` and `documentation:` start a line with a word and a colon: the sentences of a message have none.

In [VS Code](#visual-studio-code) and in the [playground](https://khalyomede.github.io/vex/playground/), the name is the link.

When some code cannot be read as Vex, like a call without its `)`, `vexc` lists every syntax error of the program and of the files it imports, 20 for each file at most. Types are checked once there are none left: a function that cannot be read would give wrong errors everywhere it is called.

When an import is missing, `vexc` lists it with the types that exist nowhere, in every file of the program. The other errors about types come once every import is there.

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
main.vex:5:1
error: not_formatted
message: This file is not formatted. Run vexc --format main.vex to rewrite it.
This line would read
    variable count: Integer = 3
documentation: https://github.com/khalyomede/vex/blob/main/README.md#formatting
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

Vex comes with these types. Like every type, they must be imported before you use them, with `from vex import ...`. The [standard library](STANDARD_LIBRARY.md) lists all their functions.

##### Booleans

A `Boolean` is either `Boolean.True` or `Boolean.False`. It is what a comparison gives, and what a [condition](#conditions) often reads. See its functions in [Boolean](STANDARD_LIBRARY.md#boolean).

```typescript
from vex import Boolean

variable conditions_accepted: Boolean = Boolean.True
variable is_refused: Boolean = conditions_accepted.not()
```

[Back to Types](#types)

##### Integers

An `Integer` is a whole number, from -2⁶³ to 2⁶³ - 1 (about 9 billion billion). A calculation whose result does not fit is an error, so arithmetic gives a [Result](#results). See its functions in [Integer](STANDARD_LIBRARY.md#integer).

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

A `Float` is a number with decimals, precise to about 15 digits. It is always written with a dot: `2.0`, not `2`. For money, use a [Decimal](#decimals), which is exact. See its functions in [Float](STANDARD_LIBRARY.md#float).

```typescript
from vex import Boolean
from vex import Float

variable grade: Float = 17.79
variable is_valid: Boolean = grade.is_between(minimum = 0.0, maximum = 20.0)
```

[Back to Types](#types)

##### Decimals

A `Decimal` is an exact number with decimals, for money: `0.1` plus `0.2` is exactly `0.3`. It keeps its digits as you write them, so `19.90` reads `19.90`. See its functions, and how to round, in [Decimal](STANDARD_LIBRARY.md#decimal).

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

A `String` is a piece of text, between double quotes. See its functions in [String](STANDARD_LIBRARY.md#string).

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

A backslash is a plain character: `"C:\notes"` is a path, and `"\n"` is a backslash and an `n`. For a single line break, use [String.line_break()](STANDARD_LIBRARY.md#line_break-string). [String.tab()](STANDARD_LIBRARY.md#tab-string) and [String.carriage_return()](STANDARD_LIBRARY.md#carriage_return-string) work the same way:

```typescript
from vex import String

variable line_break: String = String.line_break()

// 10 Downing Street
// London
variable address: String = "10 Downing Street${line_break}London"
```

[Back to Types](#types)

##### Symbols

A `Symbol` is one character as people see it, like `é`, `😇` or `🇫🇷`. The compiler checks that the text written holds exactly one. See its functions in [Symbol](STANDARD_LIBRARY.md#symbol).

```typescript
from vex import List
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// "h", "é" and "😇"
variable symbols: List<Symbol> = "hé😇".to_symbols()
```

[Back to Types](#types)

##### Raw bytes

`Bytes` hold raw data, like the content of a file or an image: numbers from 0 to 255. See their functions in [Bytes](STANDARD_LIBRARY.md#bytes).

```typescript
from vex import Bytes
from vex import String

variable greeting: Bytes = Bytes(value = [104, 105])

// "6869"
variable hex: String = greeting.to_hex()
```

[Back to Types](#types)

##### Lists

A `List` holds several values of the same type, in order: `List<String>` holds texts. It never changes: `append` gives a new list. An empty one is written with what it will hold, `List<String>()`. See its functions in [List](STANDARD_LIBRARY.md#list).

```typescript
from vex import List
from vex import String

variable languages: List<String> = ["rust", "go"]

// "rust", "go" and "javascript"
variable more: List<String> = languages.append(value = "javascript")
```

[Back to Types](#types)

##### Sets

A `Set` holds values without duplicates, like the tags of a product. It never changes: `with` gives a new set, the same when the value is already there. See its functions in [Set](STANDARD_LIBRARY.md#set).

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

A `Map` gives a value for each key: `Map<String, Decimal>` gives a price for each name. The key may not be there, so `get` gives a [Maybe](#maybe-values). See its functions in [Map](STANDARD_LIBRARY.md#map).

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

A `Secret` holds a value that must not leak, like a password or the key of a service: `Secret<String>` holds a text. It cannot end in a log by accident, since it does not go inside `"${...}"` or in JSON. The code asks for the value with `reveal()`, which is easy to find in a review. See its functions in [Secret](STANDARD_LIBRARY.md#secret).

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

`Random` draws values from the system's secure source, the one used for passwords and keys. A range holds both its ends, and one with no value, like from 6 to 1, is an error. See its functions in [Random](STANDARD_LIBRARY.md#random).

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

A `Duration` is a length of time: a number, and its unit, microseconds, milliseconds, seconds, minutes or hours. It is never negative: `Duration(value = -5, unit = DurationUnit.Seconds)` does not compile. See its functions in [Duration](STANDARD_LIBRARY.md#duration).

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

To measure how long something takes, start a [Stopwatch](STANDARD_LIBRARY.md#stopwatch):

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

`Clock.sleep` pauses for a [Duration](#durations), while the other [tasks](#tasks) go on. It cannot fail, so there is no Result to handle. See [Clock](STANDARD_LIBRARY.md#clock).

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
| [Instant](STANDARD_LIBRARY.md#instant) | When something happened or will happen: a log, a payment, the end of a session. | `2026-12-28T09:30:00Z` |
| [Date](STANDARD_LIBRARY.md#date) | A day with no hour: a birthday, the date of an invoice. | `2026-12-28` |
| [Time](STANDARD_LIBRARY.md#time) | An hour of any day: when a shop opens. | `09:30:00` |
| [DateTime](STANDARD_LIBRARY.md#datetime) | A date and a time on the clocks of one place: an appointment. | `2026-12-28T09:30:00` |

- **Checked**: a Date, a Time or a [Period](STANDARD_LIBRARY.md#period) written in the code is checked while compiling, so 30 February does not compile, also in `"2026-02-30".to_date()`. One made from numbers or a text known only while the program runs gives a [Result](#results).
- **Their texts are ISO 8601**, both ways. They go inside `"${...}"`, and they are what [JSON](STANDARD_LIBRARY.md#json) holds.
- **The smallest step is the microsecond.** Microseconds are in the text only when there are some, always with six digits: `09:30:00.250000`. Reading takes one to six digits. More is an error, since they would be dropped.
- **Years go from 1 to 9999.**

[Back to Types](#types)

###### Days, months and years

A `Period` is a number of days, weeks, months or years, to add to a [Date](STANDARD_LIBRARY.md#date) or to take away. A month has no fixed length, so a Period is not a [Duration](#durations).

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

In Paris, on 29 March 2026, the clocks go from 2:00 to 3:00, so 2:30 does not exist that night. On 25 October, they go back, and 2:30 comes twice. Vex says so instead of choosing: [to_instant](STANDARD_LIBRARY.md#to_instant-datetime) gives a `LocalTimeError`.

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

The rules of each timezone, past and future, come with `vexc`. So a program gives the same answer on every computer, in a container with no timezones, and in the playground. A program only holds those of the timezones it names, 2 KB each at most. One that reads a timezone from a text, with [to_timezone](STANDARD_LIBRARY.md#to_timezone-string) or from JSON, holds all of them, about 140 KB.

[Back to Types](#types)

##### Paths

A `Path` says where a file or a folder is. It is made from its segments, what is between two `/`. It does not say whether something is there. See its functions in [Path](STANDARD_LIBRARY.md#path).

```typescript
from vex import InvalidPathError
from vex import Path
from vex import Result
from vex import String

// invoices/2026.csv
variable invoices: Path = Path(segments = ["invoices", "2026.csv"])

// /etc/hosts
variable hosts: Path = Path.absolute(segments = ["etc", "hosts"])

variable name: String = "../../etc/passwd"

// Result.Error(value = InvalidPathError())
variable photo: Result<Path, InvalidPathError> = Path(segments = ["photos", name])
```

- **One written in the code is checked while compiling**, so it cannot fail.
- **One with a value known only when the program runs gives a [Result](#results).** The value is the name of a file or a folder: with a `/`, or when it is empty, `.` or `..`, this is an `InvalidPathError`. So it never leads out of the folder that your code says.
- **`..` written in the code is fine**, like in `Path(segments = ["..", "shared"])`.
- **A whole path that comes from elsewhere**, like a setting, is read with [to_path](STANDARD_LIBRARY.md#to_path-string). It can lead anywhere.

[Back to Types](#types)

##### Files

A `File` names a file by its [Path](#paths). Making one reads nothing: its functions do, and those reading or changing the disk are called with `await`. `create` makes a new file, `overwrite` replaces the text of one that exists, and `append` adds to its end. Its size is a [FileSize](STANDARD_LIBRARY.md#filesize). See its functions in [File](STANDARD_LIBRARY.md#file), and what can fail in [File and folder errors](#file-and-folder-errors).

```typescript
from vex import File
from vex import FileContentError
from vex import Path
from vex import Result
from vex import String

variable notes: File = File(path = Path(segments = ["notes.txt"]))

variable text: String = match await notes.content() {
  Result.Ok(content: String) -> content
  Result.Error(error: FileContentError) -> error.message()
}
```

[Back to Types](#types)

##### Lines of a file

A large file is read a line at a time, without holding it whole in memory. `lines()` gives a `LineReader`, and each `next()` gives a `Line`, or `Maybe.None` at the end. To write line by line, `writer()` gives a [FileWriter](STANDARD_LIBRARY.md#filewriter). See [LineReader](STANDARD_LIBRARY.md#linereader) for a loop over every line, and [Line](STANDARD_LIBRARY.md#line).

```typescript
from vex import File
from vex import Line
from vex import LineReader
from vex import Maybe
from vex import Path
from vex import Result
from vex import String

variable reader: LineReader = File(path = Path(segments = ["access.log"])).lines()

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

A `Directory` names a folder by its [Path](#paths). Like a [File](#files), making one reads nothing, and its functions reading or changing the disk are called with `await`. See its functions in [Directory](STANDARD_LIBRARY.md#directory).

```typescript
from vex import Boolean
from vex import Directory
from vex import DirectoryReadError
from vex import File
from vex import List
from vex import Path
from vex import Result

variable invoices: Directory = Directory(path = Path(segments = ["invoices"]))

// The files of the folder, without those of the folders inside it
variable files: Result<List<File>, DirectoryReadError> = await invoices.files(recursive = Boolean.False)
```

Links to other folders are not followed: see [files](STANDARD_LIBRARY.md#files-directory).

[Back to Types](#types)

##### Console output

`Output` prints to the console: `Output.log` writes a text, then a line break. Writing can fail, so it gives a [Result](#results). See its functions in [Output](STANDARD_LIBRARY.md#output), and what can fail in [OutputError](#outputerror).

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

`Input` reads the console a line at a time: what the user types, or what is piped into the program. `Input.line()` gives `Maybe.None` once the input ended. To go through every line, `Input.lines()` gives an [InputReader](STANDARD_LIBRARY.md#inputreader), whose lines are each an [InputLine](STANDARD_LIBRARY.md#inputline). Both wait for 1 minute, or up to the limit you give, like `Input.line(within = Duration(value = 10, unit = DurationUnit.Seconds))`: a program that nobody answers then ends. See its functions in [Input](STANDARD_LIBRARY.md#input).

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

JSON has no type of its own: a text is read into your own types with `parse_json`, and a value is written with `to_json`. The compiler writes both from the fields of the type. See [JSON](STANDARD_LIBRARY.md#json) for the form of each type.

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

A [PostgreSqlConnection](#postgresql) or a [SqliteConnection](#sqlite) then runs it.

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

See its functions in [SqlTable](STANDARD_LIBRARY.md#sqltable) and [SqlColumn](STANDARD_LIBRARY.md#sqlcolumn).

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
- **Values can be of different types**: those that a [column](STANDARD_LIBRARY.md#sqlcolumn) holds, a `Maybe` of them, and types of yours that implement [SqlValue](STANDARD_LIBRARY.md#sqlvalue).
- **A text cannot start or end a [transaction](#transactions), nor change a setting**: it would do so for the next query too, since [connections are shared](#shared-connections). So a text that starts with `begin`, `start transaction`, `commit`, `end`, `rollback`, `abort`, `savepoint`, `release`, `prepare transaction`, `set`, `reset` or `discard` does not compile. `set local` does.

[Back to SQL queries](#sql-queries)

##### PostgreSQL

A `PostgreSqlConnection` runs [queries](#sql-queries) on a PostgreSQL database. `query` reads rows into a type of yours, and `execute` makes a change, then gives how many rows changed. See its functions in [PostgreSqlConnection](STANDARD_LIBRARY.md#postgresqlconnection), and what can fail in [PostgreSQL errors](#postgresql-errors).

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
- **Columns go to the fields of the same name**, or of the name that [sql "..."](STANDARD_LIBRARY.md#sqltable) gives to the field. A column with no field is ignored. A field with no column is an error, and so are two columns with the same name, as a join can give.
- **A `null` needs a `Maybe`**: for another field, it is an error.
- **The columns are checked before the rows**, so a query that finds nothing still shows a mistake in its type.
- **`query` gives every row at once.** Use [limit](STANDARD_LIBRARY.md#limit-sqlorder) when there can be many.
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

When only an error of the database should undo everything, [commit_all](STANDARD_LIBRARY.md#commit_all-postgresqlconnection) is shorter: it commits as soon as the function gives a `Result.Ok`.

[Back to PostgreSQL](#postgresql)

##### SQLite

SQLite is a database in one file, with no server to run. It suits a tool, a small site, and tests. A `Sqlite` says where the file is, and `open` or `create` gives a `SqliteConnection`. It runs the same [queries](#sql-queries) as a [PostgreSqlConnection](#postgresql): `query` reads rows into a type of yours, and `execute` makes a change, then gives how many rows changed. See the functions in [Sqlite](STANDARD_LIBRARY.md#sqlite) and [SqliteConnection](STANDARD_LIBRARY.md#sqliteconnection), and what can fail in [SQLite errors](#sqlite-errors).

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
from vex import SqliteConnection
from vex import SqliteExecuteError
from vex import SqliteOpenError
from vex import SqliteQueryError
from vex import String

type Note {
  text: String
}

type Notebook {
  connection: SqliteConnection
  notes: SqlTable<Note>
  limit: Duration
}

async function (notebook: Notebook) prepare(): Result<Integer, SqliteExecuteError> {
  variable table: SqlChange<Nothing> = SqlChange.from_text(sql = "create table if not exists notes (text text not null)", values = [])

  return await notebook.connection.execute(change = table, within = notebook.limit)
}

async function (notebook: Notebook) add(note: Note): Result<Integer, SqliteExecuteError> {
  return await notebook.connection.execute(change = notebook.notes.insert(row = note), within = notebook.limit)
}

async function (notebook: Notebook) all(): Result<List<Note>, SqliteQueryError> {
  return await notebook.connection.query(query = notebook.notes.select(), within = notebook.limit)
}

variable database: Sqlite = Sqlite(path = Path(segments = ["notes.db"]))
variable created: Result<SqliteConnection, SqliteOpenError> = await database.create()

return match created {
  Result.Ok(connection: SqliteConnection) -> {
    variable notebook: Notebook = Notebook(
      connection = connection,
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
- **One query at a time.** The queries of a `SqliteConnection` wait for each other, in the order they were asked. The other tasks of the program go on during a query.
- **`within` is for everything**: the wait for the other queries, the wait for a program that uses the file, and the query itself.
- **A `TimeoutError` means that nothing was changed.** SQLite undoes a change that is stopped. With PostgreSQL, a late change may have been made.
- **Several programs can use the same file.** While one writes, the others wait. Past `within`, this is a `SqliteBusyError`.
- **Foreign keys are checked.** SQLite does not check them unless it is asked to.
- **A name between `"` is always a column.** SQLite would take a misspelled one for a text, and say nothing.
- **The file closes after the last use of its connection**, like the one of a [FileWriter](STANDARD_LIBRARY.md#filewriter): there is nothing to close by hand.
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
- **A value is sent with its type.** In `length(title) > $1`, a text would never be a number. A [SqlValue](STANDARD_LIBRARY.md#sqlvalue) of yours is a text.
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
from vex import SqliteConnection
from vex import SqliteTransaction
from vex import SqliteTransactionError
from vex import String

type Account {
  name: String
  cents: Integer
}

type Bank {
  connection: SqliteConnection
  accounts: SqlTable<Account>
  limit: Duration
}

// Both accounts are there, or neither.
async function (bank: Bank) open_both(first: Account, second: Account): Result<Integer, SqliteTransactionError> {
  return await bank.connection.commit_all(
    within = Duration(value = 5, unit = DurationUnit.Seconds),
    with = async function (transaction: SqliteTransaction): Result<Integer, SqliteTransactionError> {
      variable one: Integer = try await transaction.execute(change = bank.accounts.insert(row = first), within = bank.limit)

      return await transaction.execute(change = bank.accounts.insert(row = second), within = bank.limit)
    }
  )
}
```

- **The first error ends the transaction**, whatever the program does with it. What comes after gives a `SqlTransactionEndedError`, and so does a `SqlCommit`.
- **The other queries of the connection wait for its end.** So does a query of the `SqliteConnection` itself inside the function: it would wait until its `within` is over. Use the transaction there.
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

Everything runs on one thread, so the tasks take turns: each time a task waits at an `await`, for the output, for input, or for [`Clock.sleep`](STANDARD_LIBRARY.md#sleep-clock), another one goes on.

A loop written with [`return again await`](#repeating) may never have to wait, when what it awaits is there each time, like room in a channel. So once a task went 128 rounds without waiting, it gives the others a turn, and goes on after those that are ready. The rounds of all its loops count, one inside the other or one after the other, until it waits. Each item of an awaited [each](STANDARD_LIBRARY.md#each-list) is a round too. They are counted in rounds, not in time, so the tasks take the same turns each time the program runs. Any other work that does not wait, like a long computation with no `await` in it, or a `map` over a long list, makes the other tasks wait until it is done.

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

A list of tasks is written `[spawn ..., spawn ...]`, or made by [`map`](STANDARD_LIBRARY.md#map-list) with a function that spawns a task for each item. `await tasks.all()` gives what each task gave, in the list's order, whether it failed or not, so no error is lost.

```typescript
from vex import File
from vex import FileContentError
from vex import List
from vex import Path
from vex import Result
from vex import String
from vex import Task

variable paths: List<Path> = [Path(segments = ["notes.txt"]), Path(segments = ["missing.txt"])]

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

Any async call can be spawned, your own functions and the built-in ones like [`Clock.sleep`](STANDARD_LIBRARY.md#sleep-clock) or [`File.content`](STANDARD_LIBRARY.md#content-file), but not a `match`: put it in an async function, and spawn that one. A task never runs on another core: tasks spread over the CPU's cores are planned for a later version.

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
- **At least the limit**, like [Clock.sleep](STANDARD_LIBRARY.md#sleep-clock); a task ending at the same moment as the limit wins.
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

`Channel<T>(capacity = ...)` makes a channel, and is its receiving end: [receive](STANDARD_LIBRARY.md#receive-channel) waits for the oldest value sent. [sender](STANDARD_LIBRARY.md#sender-channel) gives a [Sender](STANDARD_LIBRARY.md#sender), which [sends](STANDARD_LIBRARY.md#send-sender) to it. Each wait has a limit, `within`, after which it gives up with a `TimeoutError`: see [Timeouts](#timeouts). A question that needs an answer sends a channel to reply on, like `reply` here:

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

Each wait on a channel has a limit, `within`: [receive](STANDARD_LIBRARY.md#receive-channel) gives up once no value came in that time, and [send](STANDARD_LIBRARY.md#send-sender) once the channel stayed full that long. Both then give a `TimeoutError` in their `Result`, so each timeout shows in the call, and in the errors a `match` names.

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

- **30 seconds when it is left out**: `within` has a [default value](#default-values), so a wait always ends. A task meant to wait as long as the program runs, like a room waiting for people, writes `within = `[`Duration.forever()`](STANDARD_LIBRARY.md#forever-duration), so waiting forever shows in the code.
- **A server needs it most**: without a limit, a room sending to a member whose channel is full would wait for that member, and every other member would wait for the room. Nothing could tell: the server still accepts connections, so the program never looks stuck.
- **At least the limit**: a wait of 500 milliseconds gives up after 500 milliseconds or a little more, never sooner, like [Clock.sleep](STANDARD_LIBRARY.md#sleep-clock).
- **Nothing is lost**: a `receive` that gave up leaves the channel as it was, and a value sent afterwards waits for the next `receive`. A `send` that gave up frees the value it did not send, and leaves the channel as it was. A value, or room, that comes at the same moment as the limit wins.
- **A limit of 0** takes a value, or room, that is already there. Otherwise it lets the tasks ready to run go first, then gives up.
- **The message says how long**, like "Nothing was received within 500 milliseconds."
- Reading the console's [Input](STANDARD_LIBRARY.md#input) has a limit too, of 1 minute when it is left out: `Input.line(within = ...)`.
- A [task](#tasks) is awaited with a limit the same way, `await task(within = ...)`, and is cancelled once it is over.

In the playground, timeouts work the same.

[Back to Channels](#channels)

##### HTTP server

An [HttpServer](STANDARD_LIBRARY.md#httpserver) answers HTTP requests. [serve](STANDARD_LIBRARY.md#serve-httpserver) runs it: each connection gets a task of its own, on the same thread as the rest of the program, and the handler, an async anonymous function, turns each [request](STANDARD_LIBRARY.md#httprequest) into a [response](STANDARD_LIBRARY.md#httpresponse).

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

- **Routing is a `match`**: the handler compares `path()`, a [UrlPath](STANDARD_LIBRARY.md#urlpath), with `equals` or [starts_with](STANDARD_LIBRARY.md#starts_with-urlpath). See [how to read an id in it](STANDARD_LIBRARY.md#path-httprequest).
- **The handler never fails**: it gives an `HttpResponse`, not a `Result`, so each error it meets is answered, like with `HttpStatus.InternalServerError`.
- **A JSON body** is read into your own type with [`request.json<Book>()`](STANDARD_LIBRARY.md#json-httprequest), only when its content type says it is JSON, and a value is answered as JSON with [HttpResponse.json](STANDARD_LIBRARY.md#json-httpresponse-static).
- **A form** is read into your own type too, with the files it sends: see [Forms](#forms).
- **Only the [port](STANDARD_LIBRARY.md#port) and `origins` are required.** `origins` lists the sites whose pages can send something to the server: see [Requests from other sites](#requests-from-other-sites). The other settings have a [default value](#default-values):
  - `max_connections`, how many connections it holds at once: 1000;
  - `max_body_size`, the largest body it reads, a [FileSize](STANDARD_LIBRARY.md#filesize): 1 MB;
  - `header_timeout`, how long a client may take to send its request: 30 seconds;
  - `stop_timeout`, how long the requests in progress may take to finish once it stops: 30 seconds;
  - `open_to_every_site`, the paths that the pages of every site can use: none.
- **The port is taken when `serve` is called**, even with `spawn`, so a request sent right after finds the server. `serve` gives a `ServeError` only when it cannot start: `PortInUseError`, `PortPermissionError` or `AddressError`.
- **The server answers some requests itself**, before the handler, and closes the connection after: 400 to a request it cannot read, like a missing `Host` header, two different lengths, or a query with the same key twice; 403 to a request [from another site](#requests-from-other-sites); 413 to a body over `max_body_size`; 431 to headers over 16 KB; 400 to a body in chunks where what surrounds them, like extensions and trailers, takes over 16 KB more than the body; 501 to an unknown method or a transfer encoding other than `chunked`; 505 to a version other than HTTP/1.x; and 408 when the headers take longer than `header_timeout`, then again when the body does. A connection that sent nothing in that time is closed without an answer, and a client hanging up only ends its own connection.
- **No client keeps the server for itself**: reading a request takes a time in proportion to its size, however it is written or cut. A client that sends without a pause, or that sends many requests at once, still lets the other tasks go on, and `header_timeout` counts for it too.
- **HTTP/1.1 basics**: a connection stays open for the next request, requests sent one after the other without waiting are answered in order, a body can come in chunks, and `Expect: 100-continue` is answered. A `HEAD` request gets the headers without the body, and HTTP/1.0 is answered then closed.
- **What a response holds**: the server writes `content-length`, `date`, and `connection: close` when it closes, so they are not in [HttpHeader](STANDARD_LIBRARY.md#httpheader), and [with_header](STANDARD_LIBRARY.md#with_header-httpresponse) cannot give them. A 204, a 205 or a 304 has no body. A content type written in the code is checked when compiling; one known only while running that is not a valid content type gives a 500.
- **Stopping**: `until` says what stops the server: `Stop.on_signal()` on Ctrl-C, SIGTERM or SIGHUP, or a [Stop()](STANDARD_LIBRARY.md#stop) with `await stop.now()`. The server then stops accepting, closes the connections waiting for a request, and lets the requests in progress finish for up to `stop_timeout`. Those still running then are cancelled, like Ctrl-C cancels a task, and their clients see the connection closed. With a `Stop()`, `serve` then gives `Result.Ok`; with `Stop.on_signal()`, the program stops by the signal, ending with 130, 143 or 129. A second Ctrl-C ends it at once.
- **A full server makes new connections wait**, and refuses none. With `max_connections` of them, it closes the one that has waited longest for its client to send a request, for 100 milliseconds at least: HTTP allows it, and the client connects again for its next request. When all of them are busy, new ones wait until one ends. They wait in the system's queue, up to 4096 or what the system allows, and take no memory in the program. Past that, their clients try again by themselves, then give up. So the bodies of requests take `max_connections` times `max_body_size` at most. What is read from them takes memory too: see [Forms](#forms) for the files of a form.
- **What keeps a place**: a request being answered, one that started to come, for up to `header_timeout`, and an open [WebSocket](#websockets), for as long as it is open. So a server with WebSockets needs a high `max_connections`, or new people wait until someone leaves. The limit is for the whole server: a limit for each address is set in the proxy in front.
- **Open files**: each connection holds a file descriptor, so a Vex program raises its limit of open files to the most the system allows, when it starts. A server that has no more of them is full too, whatever its `max_connections`.
- **Plain HTTP only**: HTTPS is done by a proxy in front, like nginx or Caddy.
- `vexc --run` waits with select(2), which only watches descriptors below 1024: it holds about a thousand connections at once, and is full past that. A server under load runs compiled.
- **A connection can become a [WebSocket](#websockets)**, for messages both ways.
- The playground has no network: `serve` and `send` stop the program with a message saying so.

A test starts the server with `spawn`, sends it requests with the client that comes with Vex, an [HttpRequest](STANDARD_LIBRARY.md#httprequest) and its [send](STANDARD_LIBRARY.md#send-httprequest), then stops it:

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
- **A redirect is a response like another one**: `send` gives it, and your program reads where it leads in its header `location`. To follow redirects, the request says so: see [with_redirects](STANDARD_LIBRARY.md#with_redirects-httprequest).
- **`within` covers it all**, from connecting to the last byte of the response, and gives a `TimeoutError` after. The other failures make an [HttpError](#http-errors).
- **A host's name** is looked up by the system, while the other tasks go on. An address like `127.0.0.1` needs no lookup. Requests looking for the same name at the same time share one lookup, and at most 64 names are looked up at once, the others waiting for their turn. Nothing is kept for the next requests: how long a name stays known is up to the system.
- **A host can have many addresses**, like `localhost`, which is often `::1` and `127.0.0.1`. They are tried in the order the system gives: the next one when an address refuses, or when it did not answer within 250 milliseconds. The slow ones are still waited for, up to 8 at a time, and the first to answer gets the request, which is sent once. The error is a `ConnectionRefusedError` when all of them refuse.
- **What `send` skips**: the interim answers a server may write before its response, with a status from 100 to 199, like 103 Early Hints.
- **The headers have a limit**, so a server cannot fill the memory with them: 64 KB with the interim answers, and 256 headers. Over it, the response is an `InvalidResponseError`.
- **`max_body_size` is the largest body it accepts**, a [FileSize](STANDARD_LIBRARY.md#filesize), so a server cannot fill the memory with it either. A body of exactly this size is accepted. A larger one gives a `ResponseTooLargeError`, and the connection is closed: before any of the body is read when the server says its size, as soon as it goes over otherwise. A response without a body, like the one to a `HEAD` request, is never too large, whatever size the server says.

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
- **`open_to_every_site` lists the paths that every site can use**, like a public API, or the page where a bank sends a customer back. Each one is a [UrlPath](STANDARD_LIBRARY.md#urlpath), and opens what is below it: `/payments/return` opens `/payments/return/42`, but not `/payments/returned`. `[UrlPath.root()]` opens the whole server.
- **These paths are written in the code**, so whoever reads the server sees them all. They are compared with [request.path()](STANDARD_LIBRARY.md#path-httprequest), like [starts_with](STANDARD_LIBRARY.md#starts_with-urlpath) does. A request whose path has a `..` is never open, so `/payments/return/../../books` is checked.
- **It does not say who the visitor is.** A program can write any `origin`, so the handler still checks who is logged in.
- **It does not let the pages of another site read your answers.** For this, the handler gives the header `HttpHeader.AccessControlAllowOrigin`.

[Back to Types](#types)

##### URLs

A [Url](STANDARD_LIBRARY.md#url) says where a request goes. An [HttpRequest](STANDARD_LIBRARY.md#httprequest), a [WebSocketRequest](STANDARD_LIBRARY.md#websocketrequest) and the `origins` of an [HttpServer](STANDARD_LIBRARY.md#httpserver) take one, and so do a [Tcp](STANDARD_LIBRARY.md#tcp) and a [PostgreSqlConnection](STANDARD_LIBRARY.md#postgresqlconnection).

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

Or it is read from a whole text, with [to_url](STANDARD_LIBRARY.md#to_url-string). The values of your program are given apart, to functions that write them the way a URL needs:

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
- **It starts with a [UrlScheme](STANDARD_LIBRARY.md#urlscheme)**: `http://` or `https://` for an `HttpRequest`, `ws://` or `wss://` for a `WebSocketRequest`, `tcp://` for a [Tcp](#tcp) and `postgresql://` for a [PostgreSqlConnection](#postgresql). The wrong one does not compile when the URL is written there. With another URL, [send](STANDARD_LIBRARY.md#send-httprequest), [open](STANDARD_LIBRARY.md#open-websocketrequest), [connect](STANDARD_LIBRARY.md#connect-tcp) and the queries give a `UrlSchemeError`, and nothing is sent.
- **What you wrote is never changed.** Only the values given to the functions are written another way.
- **A space or a letter with an accent** is written with `%` in the text of a URL, like `%20` for a space. The functions do it for you.
- **The host** has letters from a to z, digits, `-`, `.` and `_`, or is an address, like `127.0.0.1` or `[::1]`. A name with other letters also has a form without them, which starts with `xn--`: write this one.
- **No user name and no password**: URLs are often written in logs. Send them in a header, with `HttpHeader.Authorization`.
- **Two URLs are equal when their texts are.** `https://example.com` and `https://example.com:443` lead to the same place, but are not equal.
- **`..` can still lead to the folder above.** A [UrlPath](STANDARD_LIBRARY.md#urlpath) writes it `%2E%2E`, but many servers read that as `..` too. Check a segment that comes from a user when this matters.
- **In JSON, it is a text**, checked when it is read. In a database, it is not the type of a column: write its `to_string()`.

[Back to Types](#types)

##### HTTP requests and responses

An `HttpRequest` asks, an `HttpResponse` answers. Both are used on each side: a [server](#http-server) reads the request it got and makes a response, while a client makes a request and reads the response it got. See their functions in [HttpRequest](STANDARD_LIBRARY.md#httprequest) and [HttpResponse](STANDARD_LIBRARY.md#httpresponse).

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

On a client, the request is made with a method, a URL and a body, sent with [send](STANDARD_LIBRARY.md#send-httprequest), and the response is read:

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

- **Making a response**: `HttpResponse.text`, `HttpResponse.html`, `HttpResponse.json` and `HttpResponse.bytes` each set the content type, and [HttpResponse.websocket](STANDARD_LIBRARY.md#websocket-httpresponse-static) opens a [WebSocket](#websockets).
- **Reading a body** is the same on both: `body()` gives its [Bytes](#raw-bytes), `text()` a text, and `json<Book>()` a value of your own type. The last two give a [Result](#results), since the body may be something else. A request also has `form<Upload>()`, for the [forms](#forms) of a page.
- **Saving a body in a file** is `create_from_bytes(bytes = request.body())`, see [create_from_bytes](STANDARD_LIBRARY.md#create_from_bytes-file), for a photo sent to a server or an image downloaded. The body is saved as it came: a form with a file also holds what is around the file, so read it with [form](#forms) first.
- **Headers** are read with `headers()`, a [Map](#maps) whose names are in lowercase. `with_header` changes nothing in place: it gives a new request or response, in a Result, since a value holding a line break is refused.
- **A request to send has no content type** until you give it one: to send JSON, use `with_header` with `HttpHeader.ContentType` and `"application/json"`.
- **A 404 or a 500 is still a response**: `send` gives it in `Result.Ok`, so check its `status()`, which is always one of [HttpStatus](STANDARD_LIBRARY.md#httpstatus). An [HttpError](#http-errors) means that no valid response came, or one with a body over `max_body_size`.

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

[form](STANDARD_LIBRARY.md#form-httprequest) reads it into a type of yours, which has a field for each of the fields you want. A file is a [FormFile](STANDARD_LIBRARY.md#formfile):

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
  return match gallery.folder.join(segment = photo.content.to_sha256().to_hex()) {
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
| [FormFile](STANDARD_LIBRARY.md#formfile) | A file. |
| `Integer`, `Float`, `Decimal` | A number, like `12`, `4.5` or `9.90`. |
| `Boolean` | A box: `on` or `true` for `Boolean.True`, `false` or nothing for `Boolean.False`. |
| [Date](STANDARD_LIBRARY.md#date) | `2026-12-28` |
| [Time](STANDARD_LIBRARY.md#time) | `14:30:15`, or `14:30` |
| [DateTime](STANDARD_LIBRARY.md#datetime) | `2026-12-28T14:30:15`, or `2026-12-28T14:30` |
| [Instant](STANDARD_LIBRARY.md#instant) | `2026-12-28T13:30:15Z` |
| An [enumerable](#enumerables) | The name of its variant, like `Published`. |
| [Port](STANDARD_LIBRARY.md#port), [Url](STANDARD_LIBRARY.md#url) | Their text. |

Each of them can be in a `Maybe` or in a `List`, except a `Boolean` in a `List`. A type with any other field does not compile in `form<T>()`.

- **The name in the form is the name of the field.** To use another one, write it after the type of the field: `name: String form "full-name"`.
- **A missing field is an error**, unless it is a `Maybe`, a `List`, which is then empty, or a `Boolean`. The same name twice is an error too, unless it is a `List`, which keeps the order of the form. A field of the form with no field in your type is ignored.
- **In a `Maybe`, a field left empty is `Maybe.None`**, since browsers send an empty text for it. Without a `Maybe`, a `String` holds this empty text, and it is an error for a number or a date.
- **A box that is not checked sends nothing**, so a missing `Boolean` is `Boolean.False`. A name misspelled in the page is then always `Boolean.False`: check these names twice.
- **A file that was not chosen is a missing one.** An empty file that has a name is a file.
- **Nothing is changed in a text**: spaces around it stay, and browsers send `\r\n` for each line of a `<textarea>`.
- **The name of a file can lie**, and its type too: they are what the client wrote, which is why they are called `sent_name` and `sent_type`. A client can send `../../etc/passwd`, so choose the name on your disk yourself, like in the sample. `folder.join(segment = photo.sent_name)` and `Path(segments = ["uploads", photo.sent_name])` never leave the folder, but `"uploads/${photo.sent_name}".to_path()` can leave the folder.
- **A page of any site can send a form to your server**, with the cookies of its visitor, as if they had sent it. The server refuses it with a 403, unless this site is in its `origins`: see [Requests from other sites](#requests-from-other-sites).
- **`max_body_size` is the limit of a whole form**, with all its files. The files read are copies, so a form can take twice its size in memory until the handler ends. A `List` of many short texts takes more, like with JSON.
- **A password** is a `String` in the form: make a [Secret](STANDARD_LIBRARY.md#secret) of it, with `Secret(value = login.password)`.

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

A WebSocket is a connection that stays open, on which a browser and a server send each other messages at any time. A handler of an [HTTP server](#http-server) opens one by answering with [HttpResponse.websocket](STANDARD_LIBRARY.md#websocket-httpresponse-static): the connection then belongs to the WebSocket's own handler, an async anonymous function given the [socket](STANDARD_LIBRARY.md#websocket), until it returns a [WebSocketClose](STANDARD_LIBRARY.md#websocketclose).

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
- **A message is a [WebSocketMessage](STANDARD_LIBRARY.md#websocketmessage)**, a union of `WebSocketText` and `WebSocketBytes`, so a `match` covers both. One larger than `max_message_size`, a [FileSize](STANDARD_LIBRARY.md#filesize), closes the socket, before any memory is taken for it.
- **`receive` waits up to 1 hour** when its limit is left out, which is a [default value](#default-values). Someone who only listens can then stay silent for long, and [pings](STANDARD_LIBRARY.md#websocketrequest) see who is gone much sooner.
- **At most one message waits** for [receive](STANDARD_LIBRARY.md#receive-websocket). Until it is received, nothing more is read, so the other side is slowed down instead of filling the memory.
- **A socket closes once**. After that, `receive` and `send` give the error saying why, in a [WebSocketError](#websocket-errors), each time they are called. A message that came before the other side left is still received first. The handler is not stopped by a close: it goes on until it returns.
- **The close it returns is sent** when the socket is still open, and changes nothing otherwise. [close](STANDARD_LIBRARY.md#close-websocket) closes it earlier, from any task.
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

A program opens a WebSocket to a server with a [WebSocketRequest](STANDARD_LIBRARY.md#websocketrequest), like a test does with its own server. [open](STANDARD_LIBRARY.md#open-websocketrequest) connects, gives the socket to its handler, and gives back what the handler returns:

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

- **The socket lives as long as its handler**: once the handler returned, the socket is closed with the code 1000, unless it is closed already, so none is left open by mistake. Both sides use a [WebSocket](STANDARD_LIBRARY.md#websocket) the same way.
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

- **[join](STANDARD_LIBRARY.md#join-websocketroom) lasts as long as the socket is in the room**, so what comes before it happens when someone arrives, and what comes after it when they left. Nothing is to be removed by hand.
- **`on_message` gets each text the socket sends**, one after the other. It gives `Maybe.None` to go on, or a [WebSocketClose](STANDARD_LIBRARY.md#websocketclose) to end the visit, which `join` then gives.
- **[broadcast](STANDARD_LIBRARY.md#broadcast-websocketroom) sends a text to every socket in the room**, but those of `except`. The room knows who is in it, so nobody is to be tracked: `except = [socket]` leaves out the person the handler is for, and `List<WebSocket>()` nobody.
- **To write to the person the handler is for**, use their socket's [send](STANDARD_LIBRARY.md#send-websocket). The message comes after the texts broadcast before it, and before those broadcast later. A room holds sockets, not names, so writing to someone else takes a program that keeps each name with its socket.
- **A broadcast gives Nothing**, since nobody knows yet who will get the text: someone whose connection just died looks connected until a ping goes unanswered. What goes wrong with a person ends their own `join`, once, which is the place to log it.
- **Nobody waits for someone slow**: a text that a socket cannot take yet waits for it. At most `capacity` texts wait in a room, whoever they wait for. When one more has to, the sockets still waiting for the oldest one are cut first: their own `join` gives a `ConnectionLostError`, and the others hear everything.
- **A text is kept once**, however many sockets it waits for, and freed when the last of them took it or was cut. A large text said to a thousand slow people takes hardly more memory than said to one, and a room never holds more than `capacity` texts, even when `except` makes each of them wait for different people.
- **Everyone who left is told apart**: `join` gives the [WebSocketError](#websocket-errors) saying why, whether they closed the page, lost their connection, or were cut.
- **Texts only, for now**: bytes close the socket, with the code 1003. Sending any type comes later, with [unions in JSON](#roadmap).
- **A socket is in one room at a time**: in two, each text it sends goes to one of them only.

[Back to WebSockets](#websockets)

[Back to Types](#types)

##### TLS

TLS makes a connection safe: nobody between a program and a server can read or change what they say, and the server proves who it is with a certificate. An [HttpRequest](STANDARD_LIBRARY.md#httprequest) uses it for `https://`, a [WebSocketRequest](STANDARD_LIBRARY.md#websocketrequest) for `wss://`, and a [TcpConnection](STANDARD_LIBRARY.md#tcpconnection) with [secure](STANDARD_LIBRARY.md#secure-tcpconnection):

```typescript
from vex import Bytes
from vex import HttpMethod
from vex import HttpRequest

variable books: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "https://example.com/books".to_url(), body = Bytes(value = []))
```

This request trusts the certificates that the computer trusts, like a browser does. To trust others, for a server of your own, give it a `Tls`. See its functions in [Tls](STANDARD_LIBRARY.md#tls).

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

A `Tcp` is a place to connect to, a [URL](#urls) with a host and a port, to speak a protocol that Vex does not have, like the one of Redis or of a mail server. `connect` gives a `TcpConnection`, which sends and receives [Bytes](STANDARD_LIBRARY.md#bytes). See its functions in [TcpConnection](STANDARD_LIBRARY.md#tcpconnection).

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
- **TCP carries bytes, not messages**: what was sent at once can come in two parts, and two parts can come as one. [receive](STANDARD_LIBRARY.md#receive-tcpconnection) gives what came, [receive_exactly](STANDARD_LIBRARY.md#receive_exactly-tcpconnection) waits for a number of bytes, and [receive_until](STANDARD_LIBRARY.md#receive_until-tcpconnection) for a byte, like the one that ends a line.
- **Every call has a limit**, `within`, and gives a `TimeoutError` past it.
- **What was not given stays for the next call**: what came after the bytes asked for, and also what came before an error. So a `receive_exactly` that ran out of time can be asked again.
- **One task receives at a time.** While it waits, a second one gets a `ConnectionBusyError` at once. A task can send while another receives.
- **Tasks that send take turns**, in the order they asked, so what each one sends arrives whole.
- **A `send` past its limit cuts the connection**, since a part may have left. So does cancelling a task in the middle of one.
- **The connection closes after its last use**, like a [FileWriter](STANDARD_LIBRARY.md#filewriter): there is nothing to close by hand. With `vexc --run`, it can close a little later, once nothing in its block can use it.
- **For TLS, call [secure](STANDARD_LIBRARY.md#secure-tcpconnection)**, right after `connect` or later, when the protocol starts in plain text.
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

A custom type has functions too, written next to it: see [Type functions](#type-functions). A field can also give its key in [JSON](STANDARD_LIBRARY.md#json), after its type: `first_name: String json "firstName"`. It is the same for the name of its column in a [query](#sql-queries), `pages: Integer sql "page_count"`, and for its name in a [form](#forms), `name: String form "full-name"`. A [`doc`](#documenting-your-code), always last, says what it is: `pages: Integer doc "Without the cover."`. These four are called annotations: they are written after the type of a field, and do not change it. A field that is nearly always the same can also have a [default value](#default-values), before them: `size: Integer = 20`.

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

A type can check its values when they are created. For example, a longitude is a [Float](STANDARD_LIBRARY.md#float) from -180 to 180. By declaring a `new` [static function](#static-functions) on the type, every `Longitude(...)` goes through it, and gets a Result.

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

A built-in type, like `Integer` or [WebSocketClose](STANDARD_LIBRARY.md#websocketclose), cannot be given a `new`: how its values are built never changes.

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

A `new` that the compiler runs must give the same answer each time, and quickly. If it uses [Random](STANDARD_LIBRARY.md#random), takes too long, or builds more than 64 MB of texts and lists, the call does not compile, and the message says which. Put a value in a variable first: `new` then runs with the program, and gives a Result.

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

- **These functions do it**: [to_url](STANDARD_LIBRARY.md#to_url-string), [to_date](STANDARD_LIBRARY.md#to_date-string), [to_time](STANDARD_LIBRARY.md#to_time-string), [to_date_time](STANDARD_LIBRARY.md#to_date_time-string), [to_instant](STANDARD_LIBRARY.md#to_instant-string), [to_timezone](STANDARD_LIBRARY.md#to_timezone-string), [to_path](STANDARD_LIBRARY.md#to_path-string), [to_integer](STANDARD_LIBRARY.md#to_integer-string), [to_float](STANDARD_LIBRARY.md#to_float-string), [to_decimal](STANDARD_LIBRARY.md#to_decimal-string), [parse_hex](STANDARD_LIBRARY.md#parse_hex-string) and [parse_base64](STANDARD_LIBRARY.md#parse_base64-string).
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

Two [Secrets](STANDARD_LIBRARY.md#secret) are compared too, and [always read to the end](STANDARD_LIBRARY.md#equals-secret), so the time it takes does not help anyone to guess one.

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
- **It is written in the code**, like `20`, `"new"`, `["a", "b"]` or `Duration(value = 5, unit = DurationUnit.Seconds)`: see [what counts](#check-at-instantiation-new). It cannot use a variable or another parameter, nor call a function like `Clock.now()`. The functions that always give the same value are the only exception: [Duration.forever()](STANDARD_LIBRARY.md#forever-duration), [Tls.system()](#tls), [String.line_break()](STANDARD_LIBRARY.md#line_break-string), [String.tab()](STANDARD_LIBRARY.md#tab-string), [String.carriage_return()](STANDARD_LIBRARY.md#carriage_return-string) and [UrlPath.root()](STANDARD_LIBRARY.md#root-urlpath-static).
- **It is checked while compiling**, where it is declared, even when no call takes it. A wrong one, like `Port(value = 0)`, does not compile.
- **Leaving it out and writing it are the same.** `vexc --format` never removes an argument for being equal to its default: it can be there to be seen.
- **With `new`**, its parameters are what a call can leave out. The defaults of the fields then only serve inside the type, for `Page { ... }`.
- **The annotations come after**: `first_name: String = "Ada" json "firstName"`. It is the same for `sql`, `form` and `doc`.
- **Reading data never takes a default.** A field missing in [JSON](STANDARD_LIBRARY.md#json), in a [form](#forms) or in a row of a database stays an error: a default is for who writes the code, not for who sends the data.

A default is a value that the call does not show. So the [VS Code extension](#visual-studio-code) shows it in gray at the end of the call, while you hold `Ctrl+Option` on macOS or `Ctrl+Alt` elsewhere, and the message about a missing argument says what can be left out:

```text
main.vex:10:24
error: missing_argument
message: The call to "Page" is missing the argument "number".
Only what has a default can be left out, which is size = 20.
documentation: https://github.com/khalyomede/vex/blob/main/README.md#custom-types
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

`Integer`, `Float`, `Decimal`, `Symbol`, `String` and `Boolean` accept your own functions too, as long as their names are not already taken by a [built-in function](STANDARD_LIBRARY.md#standard-library). This is "extending" a type.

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

An anonymous function has no name: it is written where it is given, as an argument. For example, [`map`](STANDARD_LIBRARY.md#map-list) changes each item of a list with the function given as its `with` parameter, here to discount each price.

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

A match must cover every possibility of [Booleans](STANDARD_LIBRARY.md#boolean), [Maybe](STANDARD_LIBRARY.md#maybe), [Results](STANDARD_LIBRARY.md#result), [enumerables](#enumerables) and [unions](#unions), so adding a variant shows you every place to update.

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

- **An arm gives `Nothing`**, a call that gives nothing, like [`await Clock.sleep(...)`](STANDARD_LIBRARY.md#sleep-clock), or another match that stands alone. A block with several steps ends with `yield Nothing`, or leaves the function with `return`.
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

To work on each item of a list, give a function to the list's functions, like `map`, `filter` or `aggregate`: see [List](STANDARD_LIBRARY.md#list).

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

To do something for each item, without making a value, use [each](STANDARD_LIBRARY.md#each-list). It stops at the first error, and gives it back:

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

One variant is enough, so a program can start with one and get the others later. Its signatures then stay the same, and the compiler shows each `match` that needs a new arm.

```typescript
from vex import String

enumerable PaymentMethod {
  Card
}

function (method: PaymentMethod) label(): String {
  return match method {
    PaymentMethod.Card -> "Paid by card"
  }
}
```

The built-in [`Boolean`](STANDARD_LIBRARY.md#boolean) is an enumerable with two possibilities: `True` or `False`.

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

One type is enough here too. The functions that name the union keep their signature when it gets a second one:

```typescript
from vex import OutputError

union SaveError {
  OutputError
}
```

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

In Vex, a function that can fail says so: it returns a [Result](STANDARD_LIBRARY.md#result). There are no exceptions that jump out of nowhere.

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

A list or a map of Results is read too: [map](STANDARD_LIBRARY.md#map-list) handles each one, and [find](STANDARD_LIBRARY.md#find-list) looks for one that failed. `length()` and `is_empty()` look at none of them, so a list that is only counted does not compile:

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

It is the same for a map: `length()`, `is_empty()`, `keys()` and `has(key = ...)` look at none of its values. Read them with [get](STANDARD_LIBRARY.md#get-map) or [values](STANDARD_LIBRARY.md#values-map).

To count the errors, choose them with [filter](STANDARD_LIBRARY.md#filter-list), whose function looks at each Result. What it gives can then be counted:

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

It is the same for a [Maybe](#absent-values-maybe) in an arm, and for a list, a map or a [Secret](STANDARD_LIBRARY.md#secret) that holds Results or Maybes.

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
| `DuplicateValueError` | A list made into a [Set](STANDARD_LIBRARY.md#set) holds a value twice: see [unique](STANDARD_LIBRARY.md#unique-list). |
| `DuplicateKeyError` | A list of entries made into a [Map](STANDARD_LIBRARY.md#map) holds a key twice, or the [query](STANDARD_LIBRARY.md#query-url) of a [Url](STANDARD_LIBRARY.md#url) does. |
| `EmptyRangeError` | A [Random](STANDARD_LIBRARY.md#random) range holds no value: its minimum is above its maximum, or no value with the digits asked lies between them. |
| `NegativeLengthError` | A length is below 0, like in [Random.bytes](STANDARD_LIBRARY.md#bytes-random). |
| `DifferentLengthsError` | Two [Bytes](STANDARD_LIBRARY.md#bytes) must have the same length, and do not: see [xor](STANDARD_LIBRARY.md#xor-bytes). |
| `RandomDecimalError` | Either an `EmptyRangeError` or an `OverflowError`, from [Random.decimal](STANDARD_LIBRARY.md#decimal-random). |
| `NegativeDurationError` | A [Duration](STANDARD_LIBRARY.md#duration) is made from a number below 0, [minus](STANDARD_LIBRARY.md#minus-duration) takes away a longer one, or [duration_since](STANDARD_LIBRARY.md#duration_since-instant) is given a later instant. |
| `DurationError` | Either a `NegativeDurationError` or an `OverflowError`, from a [Duration](STANDARD_LIBRARY.md#duration) made from a number known only while the program runs. |
| `NegativeFileSizeError` | A [FileSize](STANDARD_LIBRARY.md#filesize) is made from a number below 0. |
| `FileSizeError` | Either a `NegativeFileSizeError` or an `OverflowError`, from a [FileSize](STANDARD_LIBRARY.md#filesize) made from a number known only while the program runs. |
| `InvalidPortError` | A [Port](STANDARD_LIBRARY.md#port) is made from a number that is not from 1 to 65535. |
| `InvalidUrlError` | A [Url](STANDARD_LIBRARY.md#url) is read from a text that is not one, or made from parts that are not right, like a base with a port. |
| `InvalidDateError` | A [Date](STANDARD_LIBRARY.md#date) is made from numbers that are no date: 30 February, or a year not from 1 to 9999. |
| `InvalidTimeError` | A [Time](STANDARD_LIBRARY.md#time) is made from an hour, a minute, a second or a microsecond out of its range. |
| `NegativePeriodError` | A [Period](STANDARD_LIBRARY.md#period) is made from a number below 0. |
| `PeriodError` | Either a `MissingDayError` or an `OverflowError`, from a [Date](STANDARD_LIBRARY.md#date) moved by a Period. |
| `MissingDayError` | The month has no such day, like 31 February. It holds two dates: `last_of_month` and `first_of_next_month`. |
| `LocalTimeError` | Either a `SkippedTimeError`, a `RepeatedTimeError` or an `OverflowError`, from [to_instant](STANDARD_LIBRARY.md#to_instant-datetime). |
| `SkippedTimeError` | The clocks jump over this time. It holds `clock_change`, the [Instant](STANDARD_LIBRARY.md#instant) when they do. |
| `RepeatedTimeError` | The clocks show this time twice. It holds both instants, `first` and `second`. |
| `TimeoutError` | A wait on a [channel](#timeouts), on a [task](#tasks), on a [WebSocket](#websockets), or for a [request sent](STANDARD_LIBRARY.md#send-httprequest), lasted longer than its limit, `within`. Its message says how long. |
| `ConversionError` | A value cannot be converted: a text that is not a number, a date, a time, a timezone, hexadecimal digits or base64, a number that does not fit, codes that do not make one symbol, or bytes that are not a text. |
| `AssertionError` | A [test](#testing) assertion fails. |
| `OutputError` | Writing to the output fails: one of the [errors below](#outputerror). |
| `FileNotFoundError`, ... | A file or a folder cannot be read, written or found: see [File and folder errors](#file-and-folder-errors). |
| `InvalidPathError` | A text or segments do not make a valid [Path](STANDARD_LIBRARY.md#path). |
| `InputError` | Reading the console's input fails: see [InputError](#inputerror). |
| `JsonError` | A text is not JSON, or does not fit the type it is read into: see [JsonError](#jsonerror). |
| `JsonBodyError` | The body of an HTTP request or response cannot be read as JSON: see [JsonError](#jsonerror). |
| `FormError` | The body of an HTTP request cannot be read as a form: see [Form errors](#form-errors). |
| `ServeError` | An [HTTP server](#http-server) cannot start: see [HTTP errors](#http-errors). |
| `HttpError` | A request [sent](STANDARD_LIBRARY.md#send-httprequest) got no response, or one too large: see [HTTP errors](#http-errors). |
| `InvalidHeaderError` | A header given with [with_header](STANDARD_LIBRARY.md#with_header-httprequest) cannot be sent: see [HTTP errors](#http-errors). |
| `WebSocketError` | A [WebSocket](#websockets) closed, or a wait on it lasted too long: see [WebSocket errors](#websocket-errors). |
| `WebSocketConnectError` | A [WebSocketRequest](STANDARD_LIBRARY.md#websocketrequest) opened no WebSocket: see [WebSocket errors](#websocket-errors). |
| `InvalidCertificateError` | A text given to [Tls.trusting](STANDARD_LIBRARY.md#trusting-tls) does not hold certificates, or holds something else: see [TLS errors](#tls-errors). |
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

Each function of [File](STANDARD_LIBRARY.md#file) and [Directory](STANDARD_LIBRARY.md#directory) that can fail gives a union of only the errors it can give, like `FileContentError`. They share these errors:

| Error | When |
|---|---|
| `FileNotFoundError` | The file does not exist, or a folder on its path does not. |
| `DirectoryNotFoundError` | The folder does not exist. |
| `FileAlreadyExistsError` | A file is already where a new one would go: from [create](STANDARD_LIBRARY.md#create-file), [create_from_bytes](STANDARD_LIBRARY.md#create_from_bytes-file), [copy](STANDARD_LIBRARY.md#copy-file) and [move](STANDARD_LIBRARY.md#move-file), which never replace one. |
| `DirectoryAlreadyExistsError` | The folder to [create](STANDARD_LIBRARY.md#create-directory) is already there. |
| `NotAFileError` | The path names a folder, where a file is expected. |
| `NotADirectoryError` | The path names a file, where a folder is expected. |
| `ParentDirectoryNotFoundError` | The folder that should hold a new file or folder does not exist. |
| `DirectoryNotEmptyError` | A folder to [delete](STANDARD_LIBRARY.md#delete-directory) is not empty. |
| `AccessDeniedError` | The program is not allowed to do this, or the disk is read-only. |
| `NotUtf8TextError` | A file read with [content](STANDARD_LIBRARY.md#content-file) or [next (LineReader)](STANDARD_LIBRARY.md#next-linereader) is not a UTF-8 text. The same error comes from the console's input: see [InputError](#inputerror). |
| `DiskFullError` | The disk is full, or the disk quota is exceeded. |
| `UnknownFileSystemError` | Any other failure the system reports. |
| `InvalidPathError` | A text or segments do not make a valid [Path](STANDARD_LIBRARY.md#path). |

Each function gives one of these unions:

| Union | What it is |
|---|---|
| `FileReadError` | What can happen in [bytes](STANDARD_LIBRARY.md#bytes-file) and [size](STANDARD_LIBRARY.md#size-file). |
| `FileContentError` | What can happen in [content](STANDARD_LIBRARY.md#content-file) and [next (LineReader)](STANDARD_LIBRARY.md#next-linereader). |
| `FileCreateError` | What can happen in [create](STANDARD_LIBRARY.md#create-file) and [create_from_bytes](STANDARD_LIBRARY.md#create_from_bytes-file). |
| `FileOpenError` | What can happen in [writer](STANDARD_LIBRARY.md#writer-file). |
| `FileWriteError` | What can happen in [overwrite](STANDARD_LIBRARY.md#overwrite-file), [overwrite_from_bytes](STANDARD_LIBRARY.md#overwrite_from_bytes-file), [append](STANDARD_LIBRARY.md#append-file), [append_bytes](STANDARD_LIBRARY.md#append_bytes-file), [append_line](STANDARD_LIBRARY.md#append_line-filewriter) and [append_bytes (FileWriter)](STANDARD_LIBRARY.md#append_bytes-filewriter). |
| `FileCopyError` | What can happen in [copy](STANDARD_LIBRARY.md#copy-file). |
| `FileMoveError` | What can happen in [move](STANDARD_LIBRARY.md#move-file). |
| `FileDeleteError` | What can happen in [delete](STANDARD_LIBRARY.md#delete-file). |
| `DirectoryReadError` | What can happen in [files](STANDARD_LIBRARY.md#files-directory). |
| `DirectoryCreateError` | What can happen in [create](STANDARD_LIBRARY.md#create-directory). |
| `DirectoryDeleteError` | What can happen in [delete](STANDARD_LIBRARY.md#delete-directory). |

In the playground, files and folders are kept in memory: each run starts with an empty folder.

[Back to Error handling](#error-handling)

#### InputError

Reading a line of the console's input, with [Input.line](STANDARD_LIBRARY.md#line-input) or [next (InputReader)](STANDARD_LIBRARY.md#next-inputreader), gives an `InputError`, a union of:

| Error | When |
|---|---|
| `NotUtf8TextError` | The line is not a UTF-8 text, or holds a byte 0. The lines after it can still be read. |
| `TimeoutError` | No line came within the limit, which is 1 minute when it is left out. |
| `UnknownInputError` | Any other failure the system reports, like an input that is a folder. |

The end of the input is not an error: it is `Maybe.None`.

When the input fails, the whole lines read before come first, then the error. The next read asks the system again: a folder fails each time, but another input may go on. The start of a line that came before the failure is not lost: the next read goes on with it, up to its `\n`, or to the end of the input.

[Back to Error handling](#error-handling)

#### JsonError

Reading JSON with [parse_json](STANDARD_LIBRARY.md#parse_json-string) gives a `JsonError`, a union of the errors below. Each message says where, with the line and column of the text, or the place of the value, like `$.authors[2].born`.

| Error | When | Message |
|---|---|---|
| `JsonSyntaxError` | The text is not JSON, or its values are nested more than 512 deep. | `The text is not JSON: expected "," or "]" at line 1, column 6.` |
| `JsonMissingFieldError` | A field that is not a `Maybe` is missing. | `The field "title" is missing at $[0].` |
| `JsonTypeError` | A value is not of the type expected, like a text for an `Integer`, or `null` for a field that is not a `Maybe`. | `Expected a text at $.title, found a number.` |
| `JsonTypeError` | A text is not a date, a time, or both, as its type asks. | `The text "2026-02-30" at $.born is not a date like 2026-12-28.` |
| `JsonTypeError` | A text is not a URL, as its type asks. | `The text "localhost" at $.home is not a URL like https://example.com/books.` |
| `JsonNumberError` | A number does not fit its type: a fraction for an `Integer`, a number out of its range, like 0 for a [Port](STANDARD_LIBRARY.md#port), or more than 18 digits after the dot for a `Decimal`. | `The number 1.5 at $.year is not an Integer: it has a fraction or an exponent.` |
| `JsonVariantError` | A text is not a variant of its enumerable. | `The text "Gone" at $.status is not a variant of Status: Draft, Published.` |
| `JsonDuplicateKeyError` | An object read into a type or a `Map` has the same key twice. | `The key "title" is there twice at $.` |

Reading the body of an HTTP request or response with [json](STANDARD_LIBRARY.md#json-httprequest) gives a `JsonBodyError`: one of the errors above, or one of these two, which a text cannot have.

| Error | When | Message |
|---|---|---|
| `JsonContentTypeError` | The content type is missing, or does not say JSON. | `The body is not said to be JSON: its content type is "text/plain".` |
| `JsonNotUtf8Error` | The body is not UTF-8. | `The body is not JSON: it is not UTF-8.` |

[Back to Error handling](#error-handling)

#### Form errors

[form (HttpRequest)](STANDARD_LIBRARY.md#form-httprequest) gives a `FormError`, a union of the errors below. The first mistake found is the one given.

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

[serve (HttpServer)](STANDARD_LIBRARY.md#serve-httpserver) gives a `ServeError` when the server cannot start, and [send (HttpRequest)](STANDARD_LIBRARY.md#send-httprequest) gives an `HttpError` when no response came, or one too large. [with_header](STANDARD_LIBRARY.md#with_header-httprequest) gives an `InvalidHeaderError`.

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
| `RedirectError` | `HttpError` | A redirect cannot be followed: see [with_redirects](STANDARD_LIBRARY.md#with_redirects-httprequest). | `The server redirects more than 5 times.` |
| `TimeoutError` | `HttpError` | No whole response came within `within`. | `No response came within 5000 milliseconds.` |
| `InvalidHeaderError` | | A header's value holds a line break or another control character. | `The header is not valid: its value holds a line break or another control character.` |

[Back to Error handling](#error-handling)

#### WebSocket errors

[receive](STANDARD_LIBRARY.md#receive-websocket), [send](STANDARD_LIBRARY.md#send-websocket) and [send_bytes](STANDARD_LIBRARY.md#send_bytes-websocket) give a `WebSocketError`. Each says what happened in its message, for a log. Once a [WebSocket](#websockets) is closed, every call gives the same error again.

| Error | When | Message, like |
|---|---|---|
| `WebSocketClosedError` | The WebSocket was closed by the other side, by the program, or by the server stopping. | `The other side closed the WebSocket with the code 1001.` |
| `ConnectionLostError` | The connection ended without a close, did not answer a ping, or was cut after a send that took too long, or in a [room](#rooms), for reading too slowly. | `The connection was lost: the other side hung up without closing the WebSocket.` |
| `WebSocketProtocolError` | The other side sent what the protocol does not allow, a message larger than `max_message_size`, or bytes in a [room](#rooms). It is told so, with the code 1002, 1003, 1007 or 1009. | `The other side sent a message larger than 65536 bytes.` |
| `TimeoutError` | No message came within `within`, or the other side did not take one in that time. | `Nothing was received within 5000 milliseconds.` |

[open](STANDARD_LIBRARY.md#open-websocketrequest) gives a `WebSocketConnectError` when it opened no socket:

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

[connect](STANDARD_LIBRARY.md#connect-tcp) gives a `TcpConnectError` when it opened no connection:

| Error | When | Message, like |
|---|---|---|
| `UrlSchemeError` | The URL does not start with `tcp://`, or it has a path or a query. | `A Tcp takes a URL that starts with tcp://, and this one starts with https://.` |
| `HostNotFoundError` | No address has this name. | `The host was not found.` |
| `ConnectionRefusedError` | No server listens at the address. | `The connection was refused: no server listens at this address.` |
| `TimeoutError` | The connection was not open within `within`. | `The connection was not open within 5000 milliseconds.` |

The functions of a [TcpConnection](STANDARD_LIBRARY.md#tcpconnection) that send and receive give a `TcpError`:

| Error | When | Message, like |
|---|---|---|
| `ConnectionLostError` | The connection was cut, or it ended before the bytes that [receive_exactly](STANDARD_LIBRARY.md#receive_exactly-tcpconnection) or [receive_until](STANDARD_LIBRARY.md#receive_until-tcpconnection) waits for. Also given by the first connection, once [secure](STANDARD_LIBRARY.md#secure-tcpconnection) was called on it. | `The connection ended after 3 of the 8 bytes.` |
| `TimeoutError` | It took longer than `within`. | `Only 3 of the 8 bytes came within 5000 milliseconds.` |
| `ConnectionBusyError` | Another task receives already. | `Another task already receives on this connection.` |
| `ResponseTooLargeError` | The byte of `receive_until` is not in the first `max_size` bytes. | `The byte 10 is not in the first 1000 bytes.` |
| `NegativeLengthError` | The `length` of `receive_exactly`, known only while running, is negative. | `The length is negative: a length counts something, from 0.` |
| `ConversionError` | The `byte` of `receive_until`, known only while running, is not from 0 to 255. | `The value cannot be converted: ...` |

[Back to Error handling](#error-handling)

#### TLS errors

[Tls.trusting](STANDARD_LIBRARY.md#trusting-tls) gives an `InvalidCertificateError`, whose message says what is wrong in the text, like `The certificate number 2 is cut or damaged.`

A `TlsError` says why a connection cannot be made safe with [TLS](#tls). [send (HttpRequest)](STANDARD_LIBRARY.md#send-httprequest) and [open (WebSocketRequest)](STANDARD_LIBRARY.md#open-websocketrequest) have these errors among theirs, in `HttpError` and `WebSocketConnectError`. [secure (TcpConnection)](STANDARD_LIBRARY.md#secure-tcpconnection) gives a `TlsError`.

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
| `PostgreSqlExecuteError` | What can happen in [execute](STANDARD_LIBRARY.md#execute-postgresqlconnection). |
| `PostgreSqlQueryError` | What can happen in [query](STANDARD_LIBRARY.md#query-postgresqlconnection): the same, or a `SqlRowError`. |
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

[create](STANDARD_LIBRARY.md#create-sqlite) and [open](STANDARD_LIBRARY.md#open-sqlite) give a `SqliteOpenError`. It is the same for both, so a program that creates the file when `open` does not find it gives a single type of error:

| Error | When |
|---|---|
| `FileAlreadyExistsError` | From `create`: a file already has this name. |
| `FileNotFoundError` | From `open`: no file has this name. |
| `NotADatabaseError` | From `open`: the file holds something else. |
| `ParentDirectoryNotFoundError`, `NotAFileError`, `AccessDeniedError`, `DiskFullError`, `UnknownFileSystemError` | See [File and folder errors](#file-and-folder-errors). |

Each function gives one of these unions:

| Union | What it is |
|---|---|
| `SqliteOpenError` | What can happen in [create](STANDARD_LIBRARY.md#create-sqlite) and [open](STANDARD_LIBRARY.md#open-sqlite). |
| `SqliteExecuteError` | What can happen in [execute](STANDARD_LIBRARY.md#execute-sqliteconnection). |
| `SqliteQueryError` | What can happen in [query](STANDARD_LIBRARY.md#query-sqliteconnection): the same, or a `SqlRowError`. |
| `SqliteTransactionError` | What can happen in a [transaction](#transactions-in-sqlite): the same as in a query, or a `SqlTransactionEndedError`. |

The last three are made of these errors:

| Error | When | Message, like |
|---|---|---|
| `SqlUniqueError` | A row with the same key is already there. SQLite does not name the rule, so `constraint` holds its columns, like `books.isbn`. | `UNIQUE constraint failed: books.isbn` |
| `SqlQueryError` | SQLite refused the query. `code` is [its number in SQLite](https://www.sqlite.org/rescode.html), like `787` for a foreign key. | `no such table: bookz` |
| `SqlRowError` | The rows do not fit their type. | `The column pages holds a text in a row, which cannot be read into the type Integer.` |
| `SqlTransactionEndedError` | The transaction already ended, so this did not run, or was not committed. | `The transaction is over, so nothing more runs in it.` |
| `SqliteBusyError` | Another program, or another `SqliteConnection` of this one, used the file for all of `within`. | `Another program, or another connection of this one, used the file for 5000 milliseconds, so this query did not run.` |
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
- the items of a [List](STANDARD_LIBRARY.md#list), in one block, side by side, and [Bytes](STANDARD_LIBRARY.md#bytes) too. A [Map](STANDARD_LIBRARY.md#map) and a [Set](STANDARD_LIBRARY.md#set) keep theirs in a few blocks;
- each `Maybe.Some`, even for an `Integer`;
- each value given as a [union](#unions) or as a [contract](#contracts), since it can be of several types;
- each [Secret](STANDARD_LIBRARY.md#secret), even for an `Integer`: it is filled with zeros after its last use;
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
> To go through a large list, use its functions, like [aggregate](STANDARD_LIBRARY.md#aggregate-list), rather than [get](STANDARD_LIBRARY.md#get-list) in a loop: `get` gives a `Maybe`, so each item read takes a block, while `aggregate` takes none to read them. A `Maybe` without a block of its own is planned: see the [Roadmap](#roadmap).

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

## Follow us

- [Discord](https://discord.gg/Sudcxunwp): Community discussion with the team
- [X (Twitter)](https://x.com/vex_lang): To follow the latest updates

## Roadmap

Where Vex is going. Nothing here is frozen: items can move as the design evolves. Each one links to its [spec](spec/README.md), with the details and what is still to decide.

### 0.4

1. [ ] [A limit on awaiting a list of tasks](spec/0015-limit-on-awaiting-tasks.md): `await tasks.all(within = ...)`
2. [ ] [To fix: "1 error" with no error in the playground](spec/0065-playground-error-label.md), after running a program that is not formatted
3. [ ] [`variants()`](spec/0082-variants.md): every variant of an enumerable, in a list
4. [ ] [Your own functions on any type](spec/0083-functions-on-any-type.md): on `HttpRequest` or `List` too
5. [ ] [The name of a header, and of others, as a text](spec/0084-header-names.md): `HttpHeader.ContentType.to_string()`
6. [ ] [`Mime` and `ContentType`](spec/0085-mime-type.md): the type of a content, like `Mime.ApplicationJson`, instead of a text
7. [ ] [A type for the headers](spec/0086-headers.md): `request.headers().get(name = HttpHeader.ContentType)`, and custom ones, like `X-Request-Id`
8. [ ] [What a client accepts](spec/0087-accepts.md): answering in JSON or in HTML
9. [ ] [The type of a file](spec/0022-mime.md): its `Mime`, from its first bytes
10. [ ] [Sending mail](spec/0064-mail.md): through a mail server, with TLS

### Later

11. [ ] [`Command`](spec/0017-command.md): command line tools, with options, flags, commands inside commands, checks and `--help`
12. [ ] [HTTP bodies in pieces](spec/0019-http-streaming.md): a response of `HttpServer` sent in constant memory
13. [ ] [Type-safe regular expressions](spec/0020-regular-expressions.md)
14. [ ] [Finding files](spec/0021-finding-files.md): with these regular expressions
15. [ ] [Capabilities](spec/0023-capabilities.md): a program says which files and addresses it may use
16. [ ] [Constraints on type parameters](spec/0024-generic-constraints.md): what a `T` must allow
17. [ ] [Unused variables in gray](spec/0026-unused-variables.md): in the editor
18. [ ] [Headers on a WebSocket client](spec/0027-websocket-client-headers.md): `with_header` on a `WebSocketRequest`
19. [ ] [Indented JSON](spec/0028-indented-json.md)
20. [ ] [Unions in JSON](spec/0029-unions-in-json.md)
21. [ ] [Typed messages in `WebSocketRoom`](spec/0030-websocket-room-unions.md): with unions in JSON
22. [ ] [A `Json` value](spec/0031-json-value.md): for data whose shape is not known in advance
23. [ ] [Fakes in tests](spec/0032-fakes-in-tests.md): replacing files, the clock and the other built-ins for one test
24. [ ] [Generated tests](spec/0033-generated-tests.md): a rule, tried on many values made up by the compiler
25. [ ] [`vexc --profile`](spec/0036-profiler.md): the time, the calls and the memory of each line, then of the whole run
26. [ ] [Running a program step by step](spec/0037-debugger.md): a debugger
27. [ ] [Deleting a folder and what it holds](spec/0038-deleting-folders.md): `Directory.delete(only_if_empty = Boolean.False)`
28. [ ] [Running some tests](spec/0039-filtering-tests.md): `vexc --run --filter`
29. [ ] [`vex`, ready to use on each system](spec/0040-one-binary-per-platform.md): one file to download
30. [ ] [The commands of `vex`](spec/0041-vex-commands.md): `run`, `build`, `test`, `todos`, `format` and `watch`
31. [ ] [`vex check breaking`](spec/0042-breaking-changes.md): finding what breaks the code that uses a new version
32. [ ] [Parallelism](spec/0043-parallelism.md): tasks spread over the cores
33. [ ] [Keeping the compiled runtime](spec/0044-runtime-cache.md): for faster builds
34. [ ] [Mutation tests](spec/0045-mutation-tests.md): finding the code whose tests check too little
35. [ ] [`vex check concurrency`](spec/0046-simulated-concurrency.md): tests that run the tasks in many orders
36. [ ] [`platform javascript`](spec/0047-platform-javascript.md): running in browsers
37. [ ] [`platform html`](spec/0048-platform-html.md): making static pages
38. [ ] [`vex self check` and `vex self update`](spec/0049-self-check-and-update.md)
39. [ ] [Packages](spec/0051-packages.md): the code of others in `vex_packages`, with `vex package install`, `remove`, `tree` and `why`
40. [ ] [Loops between functions](spec/0052-mutual-loops.md): two functions calling each other in constant memory
41. [ ] [Any comparable value as a key](spec/0053-own-types-as-keys.md): of a `Map`, or in a `Set`
42. [ ] [JSON Lines](spec/0055-json-lines.md)
43. [ ] [`file.aggregate_lines(...)`](spec/0056-aggregate-lines.md): a function run on each line of a file
44. [ ] [A linter](spec/0058-linter.md): improvements to code that is correct
45. [ ] [Less memory, and faster programs](spec/0061-less-memory-faster-programs.md): what was measured and is left to do
46. [ ] [`parse_json` in functions that call each other, on a Mac](spec/0062-parse-json-on-a-mac.md)
47. [ ] [`vexc --repl`, `vex repl` to test a code quickly](spec/0063-repl-code-tester.md)
48. [ ] [Storing passwords](spec/0066-storing-passwords.md): with a function that is slow on purpose, like Argon2id
49. [ ] [Encryption](spec/0067-encryption.md): hiding data with a key, and seeing whether it changed

[Back to summary](#summary)
