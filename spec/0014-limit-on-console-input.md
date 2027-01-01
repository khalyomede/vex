# 0014: A limit on reading the console

- **Version**: 0.4
- **Status**: done
- **Needs**: [0013](0013-default-values.md)
- **Related**: [0015](0015-limit-on-awaiting-tasks.md), the limit on a list of tasks

Done on 2027-01-01.

## Why

A program that asks a question waits forever when nobody answers.

## What it looks like

<!-- skip -->
```typescript
variable answer: Result<Maybe<String>, InputError> = await Input.line(within = Duration(value = 10, unit = DurationUnit.Seconds))

variable shown: String = match answer {
  Result.Ok(line: Maybe<String>) -> match line {
    Maybe.Some(text: String) -> text
    Maybe.None -> "the input ended"
  }
  Result.Error(error: InputError) -> error.message()
}
```

## API

<!-- skip -->
```typescript
async function Input.line(within: Duration = Duration(value = 1, unit = DurationUnit.Minutes)): Result<Maybe<String>, InputError>
async function (reader: InputReader) next(within: Duration = Duration(value = 1, unit = DurationUnit.Minutes)): Result<Maybe<InputLine>, InputError>
```

## Rules

- **Without `within`, it waits for 1 minute**, so a program that nobody answers ends. Waiting forever is written `within = Duration.forever()`.
- **A line that comes at the same moment as the limit wins**, like in a channel.
- **Nothing typed is lost.** The start of a line that came before the limit stays for the next read.
- **A limit of 0** takes a line that is already there, or gives up at once.
- **The same reader can try again.** It keeps the line it read, but not a `TimeoutError`.
- **A line that never ends does not go past the limit**, even when there is always more of it to read.

## Errors

`TimeoutError`, with a message like "No line was typed within 10000 milliseconds." It is one of the errors of `InputError`, so each `match` that names them all needs one more arm.

Reading a file has no limit: a file does not wait for someone.

## Compiled, `--run` and the playground

All three can already wait for the input and for a time together. In the playground, the field under the output disappears when the limit comes, and keeps what was typed for the next read.

Two differences were found in compiled programs, and fixed: a reader asked again waited for one more line, and a task could wait for a line that another task had already taken from the system.

## Tests

An input that never comes, one that comes in the middle, half a line before the limit and the rest after, a line that never ends, and the end of the input during the wait.
