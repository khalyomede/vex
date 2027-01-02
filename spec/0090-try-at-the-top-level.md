# 0090: `try` at the top level

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing
- **Related**: [0035](0035-named-errors.md), and better messages for the built-in errors, which have no spec yet

## Why

Short programs are the first ones that people write, and they were the most nested. Each call that can fail needs a `match` with two arms, inside an arm of the one before. Reading a number from a file, multiplying it and printing it took 34 lines, and most of them only printed `error.message()` then returned 1.

A function avoids it with `try`, but needs a type and a union of errors to be written: 42 lines for the same program.

## What it looks like

```typescript
platform console

from vex import File
from vex import Integer
from vex import Output
from vex import Path
from vex import String

variable text: String = try await File(path = Path(segments = ["quantity.txt"])).content()
variable quantity: Integer = try text.to_integer()
variable total: Integer = try quantity.multiplied_by(value = 3)

try await Output.log(message = "Total: ${total}")

return 0
```

When the file does not exist, this program writes `The file does not exist.` on its error output, and ends with the exit code 1.

## Rules

- **`try` works at the top level of a program**, as in a function that returns a `Result`. It takes the value out of a `Result`. On an error, the program ends there.
- **The program then writes `error.message()`**, and a line break, on its error output. Nothing is added around the message.
- **It ends with the exit code 1.** Another code needs a `match`.
- **Any error can be tried**, one of yours or a built-in one, alone or in a union. The program declares no list of its errors.
- **A program still ends with `return` and an exit code.** It never gives a `Result`.
- **What the program holds is freed**, as with a `return`.
- **No `try` runs between a `spawn` and its `await`**, as in a function: the result of the task would be lost.
- **When the error output cannot be written**, nothing else can be said. The exit code is still 1.
- **An anonymous function is not the top level.** A `try` inside one gives the error back to who calls it, as before.
- **A default value is not either**, and still holds no `try`.

What it does not do:

- **It makes no exception for `./main | head`.** When `head` stops early, a `try` on `Output.log` fails with a `BrokenPipeError`, and the program says so. Match this error to end with 0.
- **It does not read a `Maybe`**, which is only read with `match`.

## Compiled, `--run` and the playground

The same in all three. The playground has no error output, so it shows the message in red under what the program printed.

## In the editor

`try` is suggested at the top level. The message about a `Result` that nothing reads says that `try` can be used there.

## Tests

- A built-in error, one of a type, and a union of both, each with its message and the exit code 1.
- Nothing runs after the `try` that fails, and what the program held is freed.
- `try` in a statement, in a variable, in an argument, in the arms of a `match`, and before one.
- With tasks: a `try` after the `await`, and one before it, which does not compile.
- The output that fails, and the error output closed too.
- The playground, and what an editor suggests.

## Refused

All of 2027-01-02.

- **A program that gives a `Result<Integer, Error>`.** `Error` is only a contract, never a type, and `return 0` would be changed into a `Result.Ok` without saying so.
- **The message on the normal output.** `./main > total.txt` would write it in the file, and an `Output.log` that failed could not say it.
- **An exit code for each error.** Nobody could guess which one, and a `match` says it.
