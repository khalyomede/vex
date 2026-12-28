# 0062: `parse_json` in functions that call each other, on a Mac

- **Version**: later
- **Status**: outline
- **Needs**: perhaps [0052](0052-mutual-loops.md)

## The problem

Two functions that call each other as their last step, up to a million times, reach their end on Linux. On a Mac, they stop before with `The program called itself too deeply, and stopped.` when they read a type, a list or a `Maybe` with `parse_json` at each call.

Reading an `Integer` or a `Map` is fine, and so is a function that calls itself with `return again`.

## What is known

The cause is still to be found, in the C code that Vex writes. The same happened with numbers and texts, and was fixed on 2026-12-26 for each of them.
