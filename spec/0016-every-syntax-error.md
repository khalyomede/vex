# 0016: Every syntax error at once

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing

## Why

Since 0.3, the compiler shows every mistake at once, except in a file that it cannot read as Vex. There, it stops at the first one. Three missing brackets take three tries.

## What it looks like

Before, only the first one of these was shown:

```text
main.vex:5:23
Expected a value but found '='.

main.vex:7:23
Expected a value but found '='.

2 errors.
```

## Rules

- **One mistake gives one message.** After an error, the compiler leaves out the smallest part that holds it, like a statement, an arm, a field or an item of a list, and goes on from there. Showing fewer errors is better than showing wrong ones.
- **A new declaration starts at the start of a line**, with `type`, `function`, `enumerable`, `union`, `contract` or `variable`. So a missing `}` does not hide the rest of the file.
- **A bracket that is never closed** is shown where it opens, like `This '{' is never closed. Add its '}'.`
- **20 errors at most for each file**, then a line that says how many are left out: a file that is not Vex at all could give hundreds.
- **Types are not checked in a file with a syntax error**: a function that could not be read would give false errors everywhere it is called. Checking the parts that could be read would show more at once, with this risk, so it is left for later.
- **The other files of the project** are still read, and their syntax errors are shown.
- **The formatter still refuses the file**, and changes nothing in it.

## The editor

The language server shows all of them too, as it uses the same compiler.

## Tests

- Two mistakes in two functions, in one function, and in two files.
- A missing `}`, `)` and `"`, each followed by correct code: one error each.
- Each program of the tests, cut at many places: the compiler always ends, and never crashes.
- `tools/checks/syntax.py` breaks the programs of the tests in thousands of ways, and lists the breaks that give more than one error.
