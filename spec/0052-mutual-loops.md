# 0052: Loops between functions

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

`return again` runs a function that calls itself in constant memory. Two functions that call each other, like `is_even` and `is_odd`, still fill the stack when nothing turns their calls into jumps.

## The idea

The same promise for functions that call each other as their last step.

C has no portable way to do it, so it costs something:

- a trampoline slows every call;
- `musttail` of Clang leaves other C compilers out;
- merging the functions into one makes the C code much harder to follow.

It would also solve [0062](0062-parse-json-on-a-mac.md).

## Questions

1. **Is it written**, like `again`, or found by the compiler? Suggestion: written, since it is a promise.
2. **Who needs it?** A function that calls itself with a union of states does the same today.
