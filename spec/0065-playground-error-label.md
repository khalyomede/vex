# 0065: The playground says "1 error" with no error under it

- **Version**: 0.4
- **Status**: to review
- **Needs**: nothing

## The problem

In the playground, write a program that works but is not formatted, then press Run. The program runs, and its output shows with `Exit code 0: success`. Above it, the page still says "1 error" in red, and the list of errors is empty.

Seen on 2026-12-28. It is only in the page: `vexc` is right.

## What is known

- Running a program that is not formatted is allowed on purpose, as with `vexc --run`. Only compiling requires the layout.
- As you type, the page checks the program, so it shows "1 error" and says to press Format.
- `run`, in `docs/playground/playground.js`, then removes the mark on the line and empties the list of errors when the program starts. It does not change the label above it, which `showError` wrote.

A program with any other error does not run, and shows its error as it should.

## Rules

- **The label and the list always say the same thing**: never a number of errors with none under it.

## Tests

`tests/playground` calls the compiler as the page does, without a browser, so it does not see this. The fix is to try in a browser: a program that is not formatted, then one that is, each checked, run, stopped and changed.

## Questions

1. **What does the page show while such a program runs?** Suggestion: keep the error in the list, with its label and its marked line, above the output. The program still does not compile, and the message says what to do. Another way is to remove the label too, but then nothing says that Format is needed.
