# 0014: A limit on reading the console

- **Version**: 0.4
- **Status**: to review
- **Needs**: [0013](0013-default-values.md)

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
async function Input.line(within: Duration = Duration.forever()): Result<Maybe<String>, InputError>
async function (reader: InputReader) next(within: Duration = Duration.forever()): Result<Maybe<InputLine>, InputError>
```

## Rules

- **Without `within`, nothing changes**: it waits, as today.
- **A line that comes at the same moment as the limit wins**, like in a channel.
- **Nothing typed is lost.** The start of a line that came before the limit stays for the next read.
- **A limit of 0** takes a line that is already there, or gives up at once.
- **The same reader can try again.** It keeps the line it read, but not a `TimeoutError`.

## Errors

`TimeoutError`, with a message like "No line was typed within 10000 milliseconds."

## Compiled, `--run` and the playground

All three can already wait for the input and for a time together. In the playground, the field under the output disappears when the limit comes.

## Tests

An input that never comes, one that comes in the middle, half a line before the limit and the rest after, and the end of the input during the wait.

## Questions

1. **`TimeoutError` joins `InputError`**, so each `match` that names all the errors of `InputError` needs one more arm, even with no limit. Suggestion: accept it, since `HttpError` holds it too, and the compiler shows each place.
2. **Reading a file has no limit.** Is it needed? Suggestion: no, a file does not wait for someone.
