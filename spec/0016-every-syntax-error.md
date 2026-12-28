# 0016: Every syntax error at once

- **Version**: 0.4
- **Status**: to review
- **Needs**: nothing

## Why

Since 0.3, the compiler shows every mistake at once, except in a file that it cannot read as Vex. There, it stops at the first one. Three missing brackets take three tries.

## What it looks like

Today, only the first line of these is shown:

```text
main.vex:5:23
Expected a value but found '='.

main.vex:7:23
Expected a value but found '='.

2 errors.
```

## Rules

- **One mistake gives one message.** After an error, the compiler skips to the next statement or declaration, and goes on from there. Showing fewer errors is better than showing wrong ones.
- **A new declaration starts at the start of a line**, with `type`, `function`, `enumerable`, `union`, `contract` or `variable`. So a missing `}` does not hide the rest of the file.
- **Types are not checked in a file with a syntax error**: a function that could not be read would give false errors everywhere it is called.
- **The other files of the project** are still read, and their syntax errors are shown.
- **The formatter still refuses the file**, and changes nothing in it.

## The editor

The language server shows all of them too, as it uses the same compiler.

## Tests

- Two mistakes in two functions, in one function, and in two files.
- A missing `}`, `)` and `"`, each followed by correct code: one error each.
- Each program of the tests, cut at many places: the compiler always ends, and never crashes.

## Questions

1. **A limit on how many are shown?** A file that is not Vex at all could give hundreds. Suggestion: 20 for each file, then a line that says how many are left out.
2. **Checking the types of the parts that could be read** would show more at once, with the risk of false errors. Suggestion: not now.
