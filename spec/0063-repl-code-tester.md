# 0063: `vexc --repl`, `vex repl` to try a code quickly on the command line

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## The problem

Today users have to use the playground or save a `test.vex` file to test quickly a code, an output.

## What is known

Other programming languages already allow to try run some code. We could imagine:

- Each time a line starts by `from ...` it is placed on the top of the virtual code that is being ran
- Each `variable` value is stored (to be used in the next command)
- Errors don't break the code: they just appear and keep the state of the previous code that had no errors (to be retried again)

## What it looks like

```text
> from vex import Integer
> variable price: Integer = 20
> price
20
> price.multiplied_by(value = 2)
Result.Ok(value = 40)
> price.divided_by(value = 0)
Result.Error(value = DivisionByZeroError())
> variable price: Integer = 25
> price
25
```

## Rules

Agreed on 2026-12-28. The first three are errors in a program, and stay so there.

- **The same name can be declared twice.** The new value takes the name from then on, so a mistake is corrected by writing the line again. A value made before from the old one does not change.
- **An import or a variable that is not used is not an error.** Each line typed starts that way. It is the same for a `Result` kept in a variable and not read yet.
- **An expression alone shows its value**, without `Output.log`: `20`, or `Result.Ok(value = 40)` for a `Result`. A value is shown the way it is written in code, as `Assert.equal` does in its messages, like `Maybe.Some(value = "Ada")`. `Assert.equal` does not take a `Result` or an error yet, so their form is new.
- **A block can take several lines**, like a `match`, a function or a type. The REPL runs it once it is finished, and waits for the next line until then.

### A type declared again

The new type takes the name, and the values made before keep the old one. The REPL says so at once, with their names:

```text
> type Book {
      title: String
  }
> variable dune: Book = Book(title = "Dune")
> type Book {
      title: String
      pages: Integer
  }
"dune" keeps the old Book. Declare "dune" again to use the new one, or restart the REPL to start from nothing.
```

Giving `dune` where the new `Book` is expected is an error, with the same advice.

### Leaving

- **Ctrl-C in a block that is not finished** drops this block, and keeps everything else.
- **Ctrl-C on an empty line** shows `Press Ctrl-C again to leave.`, and a second one leaves. Refused: leaving at the first one, since a key pressed by mistake would lose every value.
- **Ctrl-C while a line is running**, like a long pause or a server, stops this line only, and keeps the values.
- **Ctrl-D** leaves at once, as in a shell.

### Knowing that a block is finished

This is the hard part, to work out when the item starts. What could help:

- A block ends with `}`, `)` or `]`, and a text over several lines with `"""`.
- Counting them is not enough: a text or a comment can hold a `}` too.
- The compiler already reads a program up to the place that is wrong. For most unfinished blocks, it says `found the end of the file`, so the REPL could wait for the next line in this case, and show any other error at once. Some still have another message, like `3.plus(` alone.
