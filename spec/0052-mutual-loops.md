# 0052: Loops between functions

- **Version**: later
- **Status**: outline
- **Needs**: nothing
- **Related**: [0078](0078-each.md), the other way to repeat

## Why

`return again` runs a function that calls itself in constant memory. Two functions that call each other, like `is_even` and `is_odd`, still fill the stack when nothing turns their calls into jumps.

## The idea

The same promise for functions that call each other as their last step.

C has no portable way to do it, so it costs something:

- a trampoline slows every call;
- `musttail` forces the jump, but only with Clang, and GCC from version 15. Where the jump cannot be made, a valid program does not compile: Clang stops on some calls with more than 5 parameters on 32-bit ARM ([bug 73167](https://github.com/llvm/llvm-project/issues/73167), still open on 2026-12-31);
- merging the functions into one makes the C code much harder to follow.

It would also solve [0062](0062-parse-json-on-a-mac.md).

## Questions

1. **Is it written**, like `again`, or found by the compiler? Suggestion: written, since it is a promise.
2. **Who needs it?** A function that calls itself with a union of states does the same today.
