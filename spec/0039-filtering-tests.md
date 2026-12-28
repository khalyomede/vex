# 0039: Running some tests

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

Working on one test means waiting for all of them.

## The idea

`--filter` only runs the tests whose name has a text: `vexc --run --filter "Greenwich" geography/Longitude_test.vex`.

- The summary says how many were left out, like `1 passed, 0 failed, 1 left out`, so it is never taken for a full run.
- A filter that matches no test fails, so a misspelled one does not look like a success.

## Questions

1. **Does a compiled test take it too**, like `./geography/Longitude_test --filter "Greenwich"`?
2. **Do capital letters count?** Suggestion: no.
