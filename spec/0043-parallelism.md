# 0043: Parallelism

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

All tasks share one thread, so a long computation blocks the others, and the other cores do nothing.

## The idea

Tasks spread over the cores. It is safe, since values never change.

## Questions

1. **The counters of memory are not made for several threads.** Making them safe slows every program, even with one core. To measure first.
2. **Is it for every task, or asked for**, like `spawn parallel ...`? Suggestion: asked for. Then a program does the same thing at each run unless it says otherwise.
3. **`vexc --run` and the playground**: the same output is needed, with one thread only.
