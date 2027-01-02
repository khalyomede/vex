# Vex for Sublime Text 4

Highlighting, comments and indentation for `.vex` files. With the [LSP](https://lsp.sublimetext.io) package: every error as you type, autocomplete, hover, going to a declaration, default values and formatting, from the Vex compiler.

[Install it](../../../README.md#sublime-text), and say where `vexc` is or how to run it with Docker Compose.

On Windows, link it with PowerShell, from the root of the repository:

```powershell
New-Item -ItemType Junction -Path "$env:APPDATA\Sublime Text\Packages\Vex" -Target "$PWD\editors\sublime-text\Vex"
```
