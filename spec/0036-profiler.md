# 0036: `vexc --profile`

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

Nothing says where a program spends its time and its memory.

## The idea

`vexc --profile main.vex` builds a program that measures itself. Once it ends, it says for each line how many times it ran, how long it took, the memory it asked for, and the most it held at once. A program built without it is not slower, nor larger.

```text
line            calls      time    allocated   most at once
main.vex:14    20,000    3.1 ms       1.2 MB         640 KB
main.vex:22         1    0.4 ms        96 KB          96 KB
```

It works on compiled programs, since `--run` holds its values in its own way.

## Questions

1. **A server never ends by itself.** Suggestion: Ctrl-C ends it cleanly today, so the report comes then.
2. **Measuring slows the program down**, the small lines most. How is it said in the report?
