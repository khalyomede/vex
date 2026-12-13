# Vex for Visual Studio Code

Syntax highlighting for [Vex](../../README.md), the programming language for humans who like to sleep at night.

It colors keywords, types, union variants like `Result.Ok`, functions, named arguments, numbers, comments, and the `${...}` inside texts. It also comments lines with the usual shortcut, and closes brackets and quotes.

## Try it

Copy this folder into your VS Code extensions folder, then restart VS Code:

```bash
cp -r editors/vscode ~/.vscode/extensions/vex
```

Every `.vex` file is now highlighted.

## Package it

To build a `.vsix` file that anyone can install with "Extensions: Install from VSIX...":

```bash
npx @vscode/vsce package
```

Publishing to the VS Code Marketplace and to Open VSX needs a publisher account: replace `vex-lang` in `package.json` with yours.

## How it works

The colors come from a TextMate grammar, `syntaxes/vex.tmLanguage.json`, the format that VS Code, GitHub and most highlighters read. It only knows the shape of the code, not its types: errors as you type will come with the Vex language server, planned for 1.0.
