# 0058: A linter

- **Version**: later
- **Status**: outline
- **Needs**: [0035](0035-named-errors.md)

## Why

Correct code can still be simpler.

## The idea

The compiler suggests improvements, in the same shape as errors, with `lint:` instead of `error:`. It is a long item, made of many small rules.

```text
main.vex:45:21
lint: superfluous_variable
message: The variable "path" is used only once. Write its value where it is used.
```

The first rule: a variable used only once, written where it is used instead.

## Questions

1. **When is such a variable worth keeping?** When its name explains the value, or when moving the value would change the order of an `await`.
2. **Does a suggestion stop the program from compiling?** Or does it only show with a command, and in the editor? Suggestion: the second.
3. **Can a rule be turned off**, for a project or for one line?
