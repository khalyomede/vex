# 0059: `--usage`

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

To know, without another tool, how long a program ran and how much memory it took.

## The idea

After a program ends, how long it ran, in microseconds, and the most memory it held at once: `vexc --run --usage main.vex`.

## Questions

1. **Is it still needed with [`--profile`](0036-profiler.md)?** With `--run`, the memory is that of the interpreter, not of the compiled program, so the number can mislead. Suggestion: drop it, and put both totals at the end of the report of `--profile`.
