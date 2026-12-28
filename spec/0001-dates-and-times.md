# 0001: Dates and times

- **Version**: 0.4
- **Status**: to review
- **Needs**: nothing

## Why

A program cannot say what time it is. Logs, invoices, sessions and most tables of a database need it.

## What it looks like

```typescript
variable now: Instant = Clock.now()

// The date and the time on a clock in Paris, at this instant.
variable today: Date = now.date(timezone = Timezone.EuropeParis)
variable time: Time = now.time(timezone = Timezone.EuropeParis)

// Checked while compiling: month = 13 does not compile.
variable release: Date = Date(year = 2026, month = 12, day = 27)

// A date typed by someone can be wrong.
variable birthday: Result<Date, ConversionError> = "1990-02-30".to_date()
```

## API

<!-- skip -->
```typescript
type Date {
  year: Integer
  month: Integer
  day: Integer
}

type Time {
  hour: Integer
  minute: Integer
  second: Integer
}

function Clock.now(): Instant

function Instant.at(date: Date, time: Time, timezone: Timezone): Result<Instant, LocalTimeError>
function (instant: Instant) date(timezone: Timezone): Date
function (instant: Instant) time(timezone: Timezone): Time
function (instant: Instant) plus(value: Duration): Result<Instant, OverflowError>
function (instant: Instant) minus(value: Duration): Result<Instant, OverflowError>
function (instant: Instant) duration_since(value: Instant): Result<Duration, NegativeDurationError>
function (instant: Instant) is_before(value: Instant): Boolean
function (instant: Instant) is_after(value: Instant): Boolean
function (instant: Instant) to_string(): String

function (date: Date) weekday(): Weekday
function (date: Date) is_before(value: Date): Boolean
function (date: Date) is_after(value: Date): Boolean
function (date: Date) to_string(): String

function (time: Time) to_string(): String

function (timezone: Timezone) name(): String

function (text: String) to_date(): Result<Date, ConversionError>
function (text: String) to_time(): Result<Time, ConversionError>
function (text: String) to_instant(): Result<Instant, ConversionError>
function (text: String) to_timezone(): Result<Timezone, ConversionError>
```

## Rules

- **An `Instant` is a point in time**, the same everywhere. A `Date` and a `Time` are what a calendar and a clock show, in one place.
- **The timezone is always written.** No function uses the one of the computer without saying so.
- **`Timezone` is an enumerable** of the names of the IANA database, without `/`, `_` and `-`: `Timezone.EuropeParis`, `Timezone.AmericaNewYork`, `Timezone.Utc`. A misspelled one does not compile.
- **Texts are ISO 8601**, both ways: `2026-12-28`, `09:30:00` and `2026-12-28T09:30:00Z`. In JSON, they are these texts.
- **All of them go in `"${...}"`**, since they have `to_string()`.
- **A `new` checks a `Date` and a `Time`**: 30 February does not exist, and neither does 25 o'clock.
- **Leap seconds are not there**, like in most systems: `23:59:60` is refused.

### When the clocks change

In Paris, on 29 March 2026, the clocks go from 2:00 to 3:00. So 2:30 does not exist that night. In October, 2:30 comes twice. Vex says so, instead of choosing:

```typescript
variable opening: Result<Instant, LocalTimeError> = Instant.at(
  date = Date(year = 2026, month = 3, day = 29),
  time = Time(hour = 2, minute = 30, second = 0),
  timezone = Timezone.EuropeParis
)

variable shown: String = match opening {
  Result.Ok(instant: Instant) -> instant.to_string()
  Result.Error(error: LocalTimeError) -> error.message()
}
```

## Errors

| Error | In | When |
|---|---|---|
| `InvalidDateError` | `Date(...)` | The day does not exist, like 30 February. |
| `InvalidTimeError` | `Time(...)` | The hour, the minute or the second is out of its range. |
| `SkippedTimeError` | `LocalTimeError` | The clocks jump over this time that day. |
| `RepeatedTimeError` | `LocalTimeError` | This time comes twice that day. The error holds both instants. |
| `ConversionError` | `to_date()` and the others | The text is not in the ISO form, or names nothing that exists. |

## Compiled, `--run` and the playground

- All three need the same timezone rules. A small container often has none, and two computers can have different ones. So the rules come with `vexc`, and only programs that use `Timezone` hold them.
- Their size in a program is to measure before choosing.

## Tests

- Every day from 1600 to 2400, written as a text and read again.
- The changes of the clock in both directions, in several timezones, and a timezone that changed its rules in the past.

## Not in this version

- Writing a date in a language, like "28 décembre 2026", or in a form of your choice.
- Calendars other than the usual one.
- A fake clock for tests: see [0032](0032-fakes-in-tests.md).

## Questions

1. **How precise is an `Instant`?** `Duration` counts in milliseconds, but PostgreSQL stores microseconds, so reading a date from it would drop digits. Suggestion: microseconds, with `DurationUnit.Microseconds` added.
2. **Is a month a number or an enumerable**, like `month = Month.December`? Suggestion: a number, as in the ISO form.
3. **Adding days and months to a `Date`**: `date.plus(value = Period(value = 1, unit = PeriodUnit.Months))`, like the other quantities. One month after 31 January is not a date: is it an error? Suggestion: days and weeks in 0.4, months later.
4. **A date and a time with no timezone**, like the `timestamp` of PostgreSQL: a `DateTime` type, or a `Date` and a `Time` side by side? Suggestion: `DateTime`, only if [0009](0009-postgresql.md) really needs it.
5. **`is_before` and `is_after`, or `is_less_than` and `is_greater_than`** like `Duration`? Suggestion: the first, which read better for time.
