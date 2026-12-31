# 0059: `--usage`

- **Version**: later
- **Status**: deprecated
- **Replaced by**: [0036](0036-profiler.md)

## Why it was replaced

On 2026-12-31. With `--run`, the numbers would be those of the interpreter: a program printing "Hello world" takes 15 MB, nearly all of it for `vexc` itself, while the compiled one asks for 96 bytes. So the time and the memory are measured on compiled programs, and are the last lines of the report of [`--profile`](0036-profiler.md), with the allocations.

The rest of this file is the idea as it was.

## Why

To know, without another tool, how long a program ran and how much memory it took.

## The idea

After a program ends, how long it ran, in microseconds, and the most memory it held at once: `vexc --run --usage main.vex`.

## Questions

1. **Is it still needed with [`--profile`](0036-profiler.md)?** With `--run`, the memory is that of the interpreter, not of the compiled program, so the number can mislead. Suggestion: drop it, and put both totals at the end of the report of `--profile`.
