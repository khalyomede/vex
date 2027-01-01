# 0002: The rest of `Clock` and `Duration`

- **Version**: 0.4
- **Status**: done
- **Needs**: [0001](0001-dates-and-times.md), for `Clock.now()`

## What exists already

`Duration(value =, unit =)` with [`DurationUnit`](../STANDARD_LIBRARY.md#durationunit), its comparisons and `to_microseconds()`, `Clock.sleep(duration =)`, and `Clock.now()` since [0001](0001-dates-and-times.md). This spec only holds what is missing.

## Why

- Two durations cannot be added.
- A duration cannot be shown, except as a number of microseconds.
- A program cannot measure how long something took.

## What it looks like

```typescript
variable pause: Duration = Duration(value = 90, unit = DurationUnit.Seconds)

// 3690 seconds
variable longer: Result<Duration, OverflowError> = pause.plus(value = Duration(value = 1, unit = DurationUnit.Hours))

// "Next try in 1 min 30 s"
variable shown: String = "Next try in ${pause}"

variable stopwatch: Stopwatch = Clock.stopwatch()

await Clock.sleep(duration = Duration(value = 200, unit = DurationUnit.Milliseconds))

variable took: Duration = stopwatch.elapsed()
```

## API

<!-- skip -->
```typescript
function (duration: Duration) plus(value: Duration): Result<Duration, OverflowError>
function (duration: Duration) minus(value: Duration): Result<Duration, NegativeDurationError>
function (duration: Duration) to_string(): String

function Clock.stopwatch(): Stopwatch
function (stopwatch: Stopwatch) elapsed(): Duration

// Replaces to_text()
function (size: FileSize) to_string(): String
```

## Rules

- **A `Duration` is still never negative**: taking a longer one away gives a `NegativeDurationError`.
- **`plus` and `minus` give the smaller of the two units**, so nothing is lost: 1 hour plus 30 minutes is 90 minutes, and 2 hours minus 1 hour is 1 hour.
- **`duration.to_string()` drops nothing**: `1 ms 500 µs`, `250 ms`, `1 min 30 s`, `2 h 0 min 5 s`. It goes from the largest unit there is to the smallest, and a duration of 0 is `0 s`. It only tells the length: 90 seconds, and 1 minute plus 30 seconds, have the same text.
- **`size.to_string()` is rounded**, as `to_text()` was: `1.5 MB`. Both types then go in `"${...}"`. `byte_count()` stays the exact number.
- **A `Stopwatch` does not follow the clock of the computer**, which can be corrected at any time, even backwards. Measuring with two `Clock.now()` can then be wrong, and the README says so.
- **A `Stopwatch` starts when it is made, and never stops.** `elapsed()` can be called many times. It gives microseconds.
- **No unit for days.** On the day the clocks change, a day is 23 or 25 hours. Days belong to dates.

## Compiled, `--run` and the playground

Compiled programs already use a clock that never goes back. `vexc --run` used the time of the computer, also for its sleeps and its limits, since OCaml's standard library has nothing else. A small C file in `vexc`, `src/clock.c`, now gives it the same clock as compiled programs. The playground uses the browser's, `performance.now()`.

## Tests

- Each unit, and the largest `Duration`, with `plus`, `minus` and `to_string`.
- A stopwatch around a sleep gives at least the time slept.
