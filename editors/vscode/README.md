# Vex for Visual Studio Code

[Vex](../../README.md) in VS Code, the programming language for humans who like to sleep at night:

- **Highlighting**: keywords, types, union variants like `Result.Ok`, functions, named arguments, numbers, comments, and the `${...}` inside texts. It also comments lines with the usual shortcut, and closes brackets and quotes.
- **Every error as you type**: the compiler checks each file as it is, saved or not, and lists every error in the Problems panel, underlined in the code. A file that belongs to a project is checked through the programs that import it, so a change in one file shows the errors it causes in the others.
- **Formatting**: "Format Document" puts a file in Vex's one layout, and every `.vex` file is formatted when saved. To turn that off, set `"[vex]": { "editor.formatOnSave": false }` in your settings.

## Try it

Errors and formatting come from the compiler, `vexc`: [install it](../../README.md#installation) first. The extension starts `vexc --lsp`, so `vexc` must be on your `PATH`, or set `vex.path` in your settings to where it is, like `/usr/local/bin/vexc`.

Then copy this folder into your VS Code extensions folder, and restart VS Code:

```bash
cp -r editors/vscode ~/.vscode/extensions/vex
```

Every `.vex` file is now highlighted and checked.

## Package it

To build a `.vsix` file that anyone can install with "Extensions: Install from VSIX...":

```bash
npx @vscode/vsce package
```

Publishing to the VS Code Marketplace and to Open VSX needs a publisher account: replace `vex-lang` in `package.json` with yours.

## How it works

The colors come from a TextMate grammar, `syntaxes/vex.tmLanguage.json`, the format that VS Code, GitHub and most highlighters read. It only knows the shape of the code, not its types.

The errors and the formatting come from `vexc --lsp`, the compiler's language server. It speaks the Language Server Protocol, which other editors speak too. `extension.js` is the client: it starts the server, sends it each `.vex` file as it is typed, and shows what it answers. It speaks the protocol itself, so the extension has no npm dependencies, and installs by copying its folder.
