# 0002: The rest of `Clock` and `Duration`

- **Version**: 0.4
- **Status**: to review
- **Needs**: [0001](0001-dates-and-times.md), for `Clock.now()`

## What exists already

Since 0.3: `Duration(value =, unit =)` with [`DurationUnit`](../README.md#durationunit), its comparisons and `to_milliseconds()`, and `Clock.sleep(duration =)`. [0001](0001-dates-and-times.md) adds `DurationUnit.Microseconds`, and replaces `to_milliseconds()` by `to_microseconds()`. This spec only holds what is missing.

## Why

- Two durations cannot be added.
- A duration cannot be shown, except as a number of milliseconds.
- A program cannot measure how long something took.

## What it looks like

```typescript
variable pause: Duration = Duration(value = 90, unit = DurationUnit.Seconds)
variable longer: Result<Duration, OverflowError> = pause.plus(value = Duration(value = 1, unit = DurationUnit.Hours))

// "1 min 30 s"
variable shown: String = pause.to_text()

variable stopwatch: Stopwatch = Clock.stopwatch()

await Clock.sleep(duration = Duration(value = 200, unit = DurationUnit.Milliseconds))

variable took: Duration = stopwatch.elapsed()
```

## API

<!-- skip -->
```typescript
function (duration: Duration) plus(value: Duration): Result<Duration, OverflowError>
function (duration: Duration) minus(value: Duration): Result<Duration, NegativeDurationError>
function (duration: Duration) multiplied_by(value: Integer): Result<Duration, DurationError>
function (duration: Duration) to_text(): String

function Clock.stopwatch(): Stopwatch
function (stopwatch: Stopwatch) elapsed(): Duration
```

## Rules

- **A `Duration` is still never negative**: taking a longer one away gives a `NegativeDurationError`.
- **`to_text()` drops nothing**: `1 ms 500 µs`, `250 ms`, `1 min 30 s`, `2 h 0 min 5 s`. It is not rounded, unlike `FileSize.to_text()`.
- **A `Stopwatch` does not follow the clock of the computer**, which can be corrected at any time, even backwards. Measuring with two `Clock.now()` can then be wrong, and the README will say so.
- **No unit for days.** On the day the clocks change, a day is 23 or 25 hours. Days belong to dates.

## Compiled, `--run` and the playground

Compiled programs already use a clock that never goes back. `vexc --run` uses the time of the computer, since OCaml's standard library has nothing else. [0003](0003-tls.md) puts a small C file in `vexc`: the right clock can go there too.

## Tests

- Each unit, and the largest `Duration`, with `plus` and `multiplied_by`.
- A stopwatch around a sleep gives at least the time slept.

## Questions

1. **`to_text()` or `to_string()`?** With `to_string()`, a duration goes straight in `"${...}"`. `FileSize` has `to_text()`, because it rounds. Suggestion: `to_string()`, since nothing is lost here.
2. **Is `Stopwatch` the right name?** Suggestion: yes, most people know what it does.
