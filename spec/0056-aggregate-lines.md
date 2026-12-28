# 0056: `file.aggregate_lines(...)`

- **Version**: later
- **Status**: outline
- **Needs**: [0057](0057-unnamed-unions.md)

## Why

Reading a file line by line takes a type and a function that calls itself. It is a lot of code to count lines.

## The idea

`File(...).aggregate_lines(start =, with =)`: a function run on each line, like `aggregate` on a list, in constant memory.

## Questions

1. **Its errors** are those of reading, and those of the function given. Vex cannot write that union without a name, so 0057 comes first.
