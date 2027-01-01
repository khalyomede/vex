# Vex for Visual Studio Code

[Vex](../../README.md) in VS Code, the programming language for humans who like to sleep at night:

- **Highlighting**: keywords, types, union variants like `Result.Ok`, functions, named arguments, numbers, comments, the `@todo` of a comment that `vexc --todos` lists, and the `${...}` inside texts. It also comments lines with the usual shortcut, and closes brackets and quotes.
- **Every error as you type**: the compiler checks each file as it is, saved or not, and lists every error in the Problems panel, underlined in the code. The name of an error, like `missing_arm`, opens the documentation about it. A file that belongs to a project is checked through the programs that import it, so a change in one file shows the errors it causes in the others.
- **Autocomplete**: the fields and the functions of a value after its dot, the arguments left in a call, with their default value, every arm missing in a `match`, and the types you can name. Choosing a name that is not imported adds its import.
- **Hover**: with the mouse over a name, how it is declared, with the types of this call, then its documentation: your `doc "..."`, or the one of the [standard library](../../STANDARD_LIBRARY.md) for what is built in.
- **Go to Definition**: `Cmd+click` on a name on macOS, `Ctrl+click` elsewhere, or `F12`, opens the line that declares it, in any file of the project.
- **Default values on demand**: hold `Ctrl+Option` on macOS, `Ctrl+Alt` elsewhere, and each call shows in gray the ones it leaves out, like `Page(number = 1, size = 20)`. To always see them, set `"[vex]": { "editor.inlayHints.enabled": "on" }` in your settings.
- **Formatting**: "Format Document" puts a file in Vex's one layout, and every `.vex` file is formatted when saved. To turn that off, set `"[vex]": { "editor.formatOnSave": false }` in your settings.

## Try it

Errors, autocomplete, hover, definitions, default values and formatting come from the compiler, `vexc`: [install it](../../README.md#installation) first, or use Docker. The extension runs the command in the `vex.command` setting with `--lsp` after it: `vexc` by default, so `vexc` must be on your `PATH`. Otherwise, set `vex.command` to where it is, like `/usr/local/bin/vexc`.

To run the compiler with Docker Compose, without installing it, set `vex.command` to this, with the path of your copy of the Vex repository:

```text
docker compose -f /path/to/vex/docker-compose.yml run --rm -T -v "${workspaceFolder}:${workspaceFolder}" ocaml
```

The shell runs the command in the workspace's folder, and `${workspaceFolder}` stands for that folder. The `-v` part shares it with the container at the same path, so the compiler finds the files your program imports, and `-T` keeps the container's output clean for the extension. Build the image first, and again after pulling a newer Vex: `docker compose build --no-cache ocaml`.

Then, in VS Code:

1. open the Command Palette (`Cmd+Shift+P` on macOS, `Ctrl+Shift+P` elsewhere);
2. run "Developer: Install Extension from Location...";
3. choose the `editors/vscode` folder of your copy of the repository.

Every `.vex` file is now highlighted and checked, and suggestions come as you type.

VS Code runs the extension from that folder, so keep it there. To update it, pull the newer Vex, run "Developer: Install Extension from Location..." again with the same folder, then "Developer: Reload Window". Reloading alone runs the new code, but keeps the old settings of the extension: VS Code has a copy of them. If you had copied the extension into `~/.vscode/extensions` before, these steps replace that copy.

## When the server does not run

For a `.vex` file, the status bar shows the language server's state:

- **Vex: starting**: errors come once it runs. With Docker, that takes a few seconds.
- **Vex**, with a check mark: it runs, so a file without errors has none.
- **Vex: not running**, in red: errors are not checked. Hover it for the reason.

When the server cannot start, or stops, a notification says it once. The extension then tries again by itself, after 2 seconds, then waiting twice as long each time, up to 30 seconds. Once the server runs, every open `.vex` file is checked again, without reloading the window.

To start it again right away, like after building a newer image, run "Vex: Restart Language Server" from the Command Palette, or click the state in the status bar.

## Package it

To build a `.vsix` file that anyone can install with "Extensions: Install from VSIX...":

```bash
npx @vscode/vsce package
```

Publishing to the VS Code Marketplace and to Open VSX needs a publisher account: replace `vex-lang` in `package.json` with yours.

## How it works

The colors come from a TextMate grammar, `syntaxes/vex.tmLanguage.json`, the format that VS Code, GitHub and most highlighters read. It only knows the shape of the code, not its types.

The errors, the suggestions, what a hover shows, where a name is declared, the default values and the formatting come from `vexc --lsp`, the compiler's language server. It speaks the Language Server Protocol, which other editors speak too. `extension.js` is the client: it starts the server, sends it each `.vex` file as it is typed, and shows what it answers. It speaks the protocol itself, so the extension has no npm dependencies, and VS Code runs it from its folder as it is.
