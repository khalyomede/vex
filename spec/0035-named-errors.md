# 0035: Named errors

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

A message can change, and two can look alike. Nothing gives an error a name to search for.

## The idea

Every message of the compiler gets the same shape, with a name that never changes. The editor shows it, and it links to its explanation.

```text
main.vex:41:8
error: missing_match
message: ...
```

## Questions

1. **Where are the explanations?** Suggestion: one page for each, with a program that fails and the same one corrected.
2. **How many errors does the compiler have?** To count first: naming all of them, and changing the expected output of every test that fails to compile, is most of the work.
