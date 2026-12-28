# 0046: `vex check concurrency`

- **Version**: later
- **Status**: outline
- **Needs**: [0032](0032-fakes-in-tests.md), [0041](0041-vex-commands.md)

## Why

A bug that depends on the order of the tasks comes once in a thousand runs, and rarely while someone looks.

## The idea

Tests that run tasks with a fake clock and in many different orders. A timeout of 30 seconds is tested at once, and a bug is found, then run again from its seed.

## Questions

1. **How many orders?** All of them for few tasks, and some drawn at random for more.
2. **Real files and connections** cannot be run in another order. Suggestion: only with fakes.
