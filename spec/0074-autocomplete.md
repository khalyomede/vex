# 0074: Autocomplete

- **Version**: 0.4
- **Status**: done
- **Needs**: [0013](0013-default-values.md)

## Why

Vex asks for much to be written: the names of the arguments, the types of the variables, every arm of a `match`, an import for each built-in. The compiler knows all of it, so the editor can write it.

## What it looks like

The `|` is the cursor.

| Written | Suggested |
|---|---|
| `names.\|` | the functions and the fields of the value |
| `HttpStatus.\|` | the variants of an enumerable, or the functions of a type |
| `Output.log(message = na\|)` | variables, types and keywords, those that fit there first |
| `variable page: Pa\|` | types |
| `Page(number = 1, \|)` | the arguments not given yet, those left out with their default |
| `filter(with = function (\|))` | the whole function that is wanted there, or its parameters |
| `match read { \| }` | the missing arms, all at once or one by one |
| `"Hello ${pa\|}"` | variables, then their fields |
| `from vex import Cl\|` | what can be imported |

## Rules

- **Choosing a function writes its call**, with the arguments it needs: `log(message = )`, and the cursor in the first one. What has a default is not written, since the editor can show it in gray.
- **Inside a call, every argument left is suggested.** One with a default is written with it, like `size = 20`, ready to be changed: the choice between keeping it and changing it is made there.
- **A name that is not imported is suggested too**, and choosing it adds its import, at its place in the sorted list. The import is in the code, so nothing is hidden.
- **An anonymous function is suggested whole**, also when a part of its first line is written: what is there is kept, like the name of a parameter. Once it has a body, only what is missing around the cursor is suggested. For the type of a parameter, or what the function gives, the type wanted comes first.
- **All the missing arms of a `match` are one suggestion**, the first one. Each arm is one too.
- **A function is suggested with its signature only.** Its text is shown on hover, in [0060](0060-language-server.md).
- **Where a name is being chosen, nothing is suggested**: after `variable`, or for a parameter.
- **Code that is not finished is not a problem.** What is written after the cursor may be missing, and a declaration that cannot be read is left out, without hiding the others.
- **A mistake in a call does not hide what follows it.** `HttpServer(port = 80)` needs a `Port`, but it is an `HttpServer` whatever it is given, so its functions are suggested after its dot.
- **Nothing is suggested in a comment or in a text**, outside `${...}`.

## How

- The name at the cursor is replaced by one that the file does not have, and the compiler checks the file as usual. When it meets this name, it knows what is expected there, and stops.
- The signature of a built-in is not written a second time: the compiler is asked to check a call of it, and says which arguments it takes. A new built-in is then suggested with nothing to add.
- Only the function holding the cursor is checked, not the others.

## The editor

- `vexc --lsp` answers `textDocument/completion`, so any editor that speaks the protocol has it.
- The VS Code extension asks for it while a name is typed, and after `.`, `(`, `,` and `{`.
- An editor without snippets gets the same texts, without the places to fill.

## Tests

- Each row of the table above, in a program (`tests/suggestions`) and in a project (`tests/lsp/suggestions`).
- Unfinished code: a line that stops at the cursor, a missing `}` in another function, a missing argument, a missing arm.
- Measured on 2026-12-30, by erasing each word of the examples in turn: all 1,852 are suggested, also when the rest of the file is missing. An answer takes about 3 ms, and 40 ms at most.
- In the programs of `tests/programs`, 99.9 % of about 10,500 words are. Left out on purpose: a function right after a whole number, since `7.` may be the start of `7.5`, and an arm that names the whole union being matched, since it catches everything.
