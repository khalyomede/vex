# 0062: `parse_json` in functions that call each other, on a Mac

- **Version**: later
- **Status**: outline
- **Needs**: perhaps [0052](0052-mutual-loops.md)

## The problem

Two functions that call each other as their last step, up to a million times, reach their end on Linux. On a Mac, they stop before with `The program called itself too deeply, and stopped.` when they read a type, a list or a `Maybe` with `parse_json` at each call.

Reading an `Integer` or a `Map` is fine, and so is a function that calls itself with `return again`.

## What is known

The cause is still to be found, in the C code that Vex writes. The same happened with numbers and texts, and was fixed on 2026-12-26 for each of them.

- It happens with the Clang of Apple (21.0.0), with `vexc` and with `vexc --quick`. It does not with GCC nor Clang 21.1.8 on Linux.
- A C compiler only turns a last call into a jump when nothing on the stack of the function is still in use. Something here makes Apple's Clang think that it is.
- **These stop**: reading a type, even one that only holds Integers, a `List<Integer>`, a `List<String>`, an empty list, a list that is not valid, and a `Maybe<Integer>`.
- **These work**: reading an `Integer`, valid or not, and a `Map<String, Integer>`. So do `to_integer()`, `sum()`, and a function of the program that gives a `Result<List<Integer>, ...>` or a type with 4 fields.

No test sees it: the tests run on Linux, with AddressSanitizer, which stops GCC from making these jumps.

## What was tried

`noinline` keeps a C function out of the one that calls it. It fixed numbers and texts, but not this:

- `noinline` on `vex_json_whole`, the function of the runtime that reads the JSON;
- the whole call to `parse_json` moved to a C function of its own, which gives the `Result` back, with `noinline` and without it.

So the address of the `Result` given to `vex_json_parse` is not the cause, or not the only one.

**To try next**: what frees the `Result`, like `vex_release_Result_List_Integer_Error`. It takes a value of more than 16 bytes, given by value.

## A program that shows it

On a Mac, it stops with the message above. On Linux, it prints `Done: 3`.

```typescript
platform console

function (left: Integer) even(length: Integer): Integer {
    variable size: Integer = match "[1, 2, 3]".parse_json<List<Integer>>() {
        Result.Ok(values: List<Integer>) -> values.length()
        Result.Error -> 0
    }

    return match left.minus(value = 1) {
        Result.Ok(next: Integer) -> match next.is_less_than(value = 1) {
            Boolean.True -> length
            Boolean.False -> next.odd(length = size)
        }
        Result.Error -> 0
    }
}

// "odd" is the same function, and ends by calling "even".

variable length: Integer = 1000000.even(length = 0)

return match await Output.log(message = "Done: ${length}") {
    Result.Ok -> 0
    Result.Error -> 1
}
```
