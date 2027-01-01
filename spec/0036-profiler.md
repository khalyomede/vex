# 0036: `vexc --profile`

- **Version**: later
- **Status**: accepted
- **Needs**: nothing
- **Blocks**: [0037](0037-debugger.md)
- **Replaces**: [0059](0059-usage.md)

## Why

Nothing says where a program spends its time and its memory, nor whether a change made it better.

## The idea

`vexc --profile main.vex` builds a program that measures itself. Once it ends, it writes a report: a table with a line for each line of the program, then the totals of the run.

```text
line            calls      time    allocations   allocated   most at once
main.vex:14    20,000    3.1 ms         20,000      1.2 MB         640 KB
main.vex:22         1    0.4 ms              3       96 KB          96 KB

Duration: 3 ms 540 µs
Memory usage (peak): 700 KB
Allocations: 20,003 (1.3 MB in all)
Exit code: 0
```

- **Only compiled programs.** `--run` holds its values in its own way: the numbers would be those of the interpreter.
- **A program built without it** is not slower, nor larger.
- **The report goes to the error output**, so `./main > file` only has what the program prints.
- **It comes however the program ends**: with its `return`, with Ctrl-C for a server, and also when the stack is full or the memory runs out.
- **The totals are written like in Vex**: the text of a [Duration](../STANDARD_LIBRARY.md#duration), which is exact, and the one of a [FileSize](../STANDARD_LIBRARY.md#filesize), which is rounded.

## The totals

- **`Duration`**: from the start of the program to its end. The time to compile it is not in it.
- **`Memory usage (peak)`**: the most bytes held at once.
- **`Allocations`**: how many times the program asked for memory, then how many bytes in all, with those it gave back since. Making a block larger, like for a list that grows, counts as one more, with its whole new size: the system may have to copy it.
- **`Exit code`**: the one the program gives. A program stopped by a signal has none, so `Stopped by: SIGINT` takes the place of this line after Ctrl-C, and the same with `SIGTERM` and `SIGHUP`.

The memory is what the program and the runtime of Vex ask for. What OpenSSL and SQLite take for themselves is not counted, and the README must say so.

The bytes are those asked for, not those the system gives. The system rounds them, and not always in the same way: the same program was given 1,703,632 bytes, then 1,695,920.

## Comparing before and after a change

The time changes at each run, with what else the computer does. The allocations do not, as long as the program does the same work. So they show the effect of a change after one run, even a small one.

Their number is not enough alone. This was measured on 2026-12-31, on a text of 108,894 characters made in 20,000 rounds:

| | Allocations | Allocated in all | Peak | Time, 3 runs |
|---|---|---|---|---|
| `"${text}${next},"` at each round | 40,004 | 1 GB | 218 KB | 85 to 122 ms |
| `append` on a list, then `join` | 40,026 | 1.7 MB | 800 KB | 8 to 53 ms |

The number is almost the same, and the peak is even better for the slow one. Only the bytes in all show the problem: each round copies the whole text. This is why both are on the same line of the report.

Measuring also slows the program down, the small lines most, so `Duration` is longer than without `--profile`. It does not change the allocations. The README must say so, and say to compare the allocations and their bytes rather than the time.

## How it is built

In two steps, each with its tests:

1. **The totals**, without the table. They need much less work: the runtime already counts the values alive for the tests, and writes a report at the end. They are enough to compare before and after a change.
2. **The table**, with a line for each line of the program.

This spec is `done` after the second one.

## Refused

- **`--usage`, an option of `--run`** (2026-12-31), as [0059](0059-usage.md) wanted: the numbers would be those of the interpreter.
- **The number of allocations without their bytes**: the two programs above would look the same.
- **Waiting for the table to give the totals**: they are useful alone.
- **`Exit code: 130` after Ctrl-C**: the program gave no exit code, it is the shell that shows this one.
