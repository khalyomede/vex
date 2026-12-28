# 0045: Mutation tests

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

A test can run a line without checking what it does. Counting the lines that ran does not show it.

## The idea

The compiler changes the program in small ways, like `is_greater_than` into `is_less_than`, and runs its tests again. A change that no test notices shows code whose tests check too little.

## Questions

1. **Time**: each change runs all the tests. Suggestion: only the tests that reach the changed line, with `--run`, so nothing is compiled.
2. **Some changes do nothing visible**, and will always be listed. How are they put aside?
