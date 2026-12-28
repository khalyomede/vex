# 0015: A limit on awaiting a list of tasks

- **Version**: 0.4
- **Status**: to review
- **Needs**: [0013](0013-default-values.md)

## Why

`await task(within = ...)` gives a limit to one task. A list of them has none, so a single slow one keeps all the others waiting.

## What it looks like

<!-- skip -->
```typescript
variable reads: List<Task<Result<String, FileContentError>>> = paths.map(with = function (path: Path): Task<Result<String, FileContentError>> {
  return spawn File(path = path).content()
})

variable contents: List<Result<Result<String, FileContentError>, TimeoutError>> = await reads.all(within = Duration(value = 2, unit = DurationUnit.Seconds))
```

## Rules

- **One limit for the whole list**, counted from the `await`.
- **Each task gives its own answer**, in the order of the list: what it gave, or a `TimeoutError`. Those that ended in time are never lost.
- **The tasks that did not end are cancelled**, like with `await task(within = ...)`: where they wait, freeing what they hold.
- **`await tasks.all()` does not change**, and still gives a `List<T>`, with no `Result` around each one.

## Refused already

One `TimeoutError` for the whole list. It would throw away what the other tasks gave, with their errors, against "no error may vanish".

## Compiled, `--run` and the playground

Both parts exist: waiting for a list, and a limit on one task that cancels it.

## Tests

All in time, none in time, some in time, an empty list, a limit of 0, and a task that ends at the same moment as the limit.

## Questions

1. **The type is long to write**, with a `Result` in a `Result`. It is the same as for one task today. Suggestion: keep it, since it says exactly what can happen.
