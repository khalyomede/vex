# 0056: `file.aggregate_lines(...)`

- **Version**: later
- **Status**: outline
- **Needs**: nothing
- **Related**: [0078](0078-each.md), a function run on each item of a list

## Why

Reading a file line by line takes a type and a function that calls itself. It is a lot of code to count lines.

## The idea

`File(...).aggregate_lines(start =, with =)`: a function run on each line, like `aggregate` on a list, in constant memory.

## Questions

1. **How does the function given fail?** Its errors are those of the program, so `aggregate_lines` cannot name them. Suggestion: as in a [transaction](0009-postgresql.md#transactions), it only fails with errors of reading, and an error of the program goes out as a value.
