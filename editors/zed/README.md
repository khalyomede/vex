# Vex for Zed

[Vex](../../README.md) in [Zed](https://zed.dev), the programming language for humans who like to sleep at night:

- **Highlighting**: keywords, types, union variants like `Result.Ok`, functions, named arguments, numbers, comments, the `@todo` of a comment that `vexc --todos` lists, and the `${...}` inside texts. The outline panel lists the types, their fields and the functions of a file.
- **Every error as you type**: the compiler checks each file as it is, saved or not, and underlines every error in the code. A file that belongs to a project is checked through the programs that import it, so a change in one file shows the errors it causes in the others.
- **Autocomplete**: the fields and the functions of a value after its dot, the arguments left in a call, with their default value, every arm missing in a `match`, and the types you can name. Choosing a name that is not imported adds its import.
- **Hover**: with the mouse over a name, how it is declared, with the types of this call, then its documentation.
- **Go to Definition**: `Cmd+click` on a name on macOS, `Ctrl+click` elsewhere, or `F12`, opens the line that declares it, in any file of the project.
- **Default values on demand**, and **formatting**: see [Settings](#settings).

## Install it

Build it from the root of your copy of the Vex repository. Docker Compose does it, so you do not need Rust:

```bash
docker compose run --rm zed
```

Then link this folder to the extensions of Zed. On macOS:

```bash
ln -sfn "$PWD/editors/zed" "$HOME/Library/Application Support/Zed/extensions/installed/vex"
```

On Linux:

```bash
ln -sfn "$PWD/editors/zed" "$HOME/.local/share/zed/extensions/installed/vex"
```

Zed sees it right away, even when it is open. It runs the extension from this folder, so keep it there. To update it, pull the newer Vex, build it again, then start Zed again. To remove it, delete the link.

## Where vexc is

Errors, autocomplete, hover, definitions, default values and formatting come from the compiler, `vexc`: [install it](../../README.md#installation) first, or use Docker. When it is on your `PATH`, there is nothing to set.

Otherwise, run "zed: open settings file" from the command palette (`Cmd+Shift+P` on macOS, `Ctrl+Shift+P` elsewhere), and write where it is:

```json
{
  "lsp": {
    "vexc": {
      "binary": {
        "path": "/path/to/vexc",
        "arguments": ["--lsp"]
      }
    }
  }
}
```

To run the compiler with Docker Compose, without installing it, write this, with the path of your copy of the Vex repository:

```json
{
  "lsp": {
    "vexc": {
      "binary": {
        "path": "sh",
        "arguments": [
          "-c",
          "docker compose -f /path/to/vex/docker-compose.yml run --rm -T -v \"$PWD:$PWD\" ocaml --lsp"
        ]
      }
    }
  }
}
```

Zed runs the command in the folder of the project, which is `$PWD`. The `-v` part shares it with the container at the same path, so the compiler finds the files your program imports. Build the image first, and again after pulling a newer Vex: `docker compose build --no-cache ocaml`.

## Settings

An extension cannot change the settings of Zed, so these are yours to add:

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

- `format_on_save` puts a file in Vex's one layout each time it is saved. Without it, run "editor: format" from the command palette.
- `inlay_hints` shows in gray the default values that a call leaves out, like `Page(number = 1, size = 20)`, while you hold `Ctrl+Option` on macOS, or `Ctrl+Alt` elsewhere. To always see them, write `"inlay_hints": { "enabled": true }` instead.

## When the server does not run

A file without errors can also be a file that nothing checks. The lightning bolt at the bottom of the window lists the language servers: `vexc` is there, with the reason when it could not start. "editor: restart language server", from the command palette, starts it again, like after building a newer image. "zed: open log" says more.

## Publish it

Zed's own [list of extensions](https://zed.dev/docs/extensions/publishing/publishing-guide) would make it one click to install. It asks for a license, which Vex does not have yet, and for the SHA of a commit in the `rev` of `extension.toml`, instead of `main`.

"Install Dev Extension", in Zed, works too. It needs Rust, and reads the grammar from GitHub instead of from your copy.

## How it works

- `extension.toml` says what the extension holds.
- `src/lib.rs` tells Zed how to start `vexc --lsp`, the compiler's language server, and shows suggestions with the arguments of a function. Zed speaks the Language Server Protocol by itself.
- `languages/vex` says what Zed does with the code: its colors (`highlights.scm`), its outline, its indentation and its brackets.
- The grammar that reads the code is in [editors/tree-sitter](../tree-sitter). It only knows the shape of the code, not its types.
- `build.sh` builds it all. It stops when the grammar does not read a program of the tests that compiles.
