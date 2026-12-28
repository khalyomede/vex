# 0061: Less memory, and faster programs

- **Version**: later
- **Status**: outline
- **Needs**: nothing

What was measured and is left to do, the largest gain first. All of it was checked again on 2026-12-28, after the audit of 0.3.

- **A `Maybe` with no block of its own.** Each `Maybe.Some` takes memory, even for an `Integer`, and most are read at once and freed. It will matter more with [0005](0005-bytes-functions.md), where each number read from bytes is a `Maybe`. A type holding itself, like a `Node` with a `Maybe<Node>`, still needs the block.
- **More functions in place.** `without`, `filter`, `map`, and `intersection` and `difference` on sets always make a new list, map or set, even when nothing else uses the first one. Removing 20,000 values from a set one by one takes about 0.7 s. A text growing in a loop is copied each time too.
- **Functions with very many `try`.** Each one writes the releases of all the variables again. A function with 800 variables still in use and 400 `try` takes 38 s to compile, one with 400 and 200 takes 5.5 s, and one with 200 and 100 takes 1.4 s.
- **Freeing a value in the middle of a statement**, at its last use, not when the statement ends. To check first: in the four kinds of statement tried on 2026-12-28, eight large values took no more memory than one. So it may be done already, or only be left in rarer cases.

## Measured, and not worth it for now

Short texts kept in the variable itself, a `${...}` written straight into the output, and instructions that work on 16 bytes at once. The reasons are in [DECISIONS.md](../DECISIONS.md#memory).
