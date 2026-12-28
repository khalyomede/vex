# 0037: Running a program step by step

- **Version**: later
- **Status**: outline
- **Needs**: [0036](0036-profiler.md), which comes first

## Why

To follow a program, one has to add `Output.log` everywhere, then remove them.

## The idea

A debugger for `vexc --run`, that editors drive with their usual buttons, through the Debug Adapter Protocol.

- Stopping at a line, then going to the next one, or into the function it calls.
- At each step, each variable with its value and the memory it takes, and the total. The sizes are those of the compiled program, worked out and not measured.
- The time of the program stops with it, so a limit like `within` does not pass while you read.

## Questions

1. **How is it started without an editor?**
2. **What do the other tasks do while one is stopped?** Suggestion: they stop too.
