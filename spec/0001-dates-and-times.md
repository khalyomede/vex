# 0001: Dates and times

- **Version**: 0.4
- **Status**: accepted
- **Needs**: nothing

## Why

A program cannot say what time it is. Logs, invoices, sessions and most tables of a database need it.

## What it looks like

```typescript
variable now: Instant = Clock.now()

// What a calendar and a clock show in Paris, at this instant.
variable in_paris: DateTime = now.to_date_time(timezone = Timezone.EuropeParis)
variable today: Date = in_paris.date

// Checked while compiling: day = 32 does not compile.
variable release: Date = Date(year = 2026, month = Month.December, day = 27)

// A date typed by someone can be wrong.
variable birthday: Result<Date, ConversionError> = "1990-02-30".to_date()
```

## API

<!-- skip -->
```typescript
enumerable Month {
  January
  February
  // ... until December
}

enumerable Weekday {
  Monday
  Tuesday
  // ... until Sunday
}

type Date {
  year: Integer
  month: Month
  day: Integer
}

type Time {
  hour: Integer
  minute: Integer
  second: Integer
  microsecond: Integer
}

type DateTime {
  date: Date
  time: Time
}

enumerable PeriodUnit {
  Days
  Weeks
  Months
  Years
}

type Period {
  value: Integer
  unit: PeriodUnit
}

function Clock.now(): Instant

function (instant: Instant) to_date_time(timezone: Timezone): DateTime
function (instant: Instant) plus(value: Duration): Result<Instant, OverflowError>
function (instant: Instant) minus(value: Duration): Result<Instant, OverflowError>
function (instant: Instant) duration_since(value: Instant): Result<Duration, NegativeDurationError>
function (instant: Instant) is_before(value: Instant): Boolean
function (instant: Instant) is_after(value: Instant): Boolean
function (instant: Instant) to_string(): String

function (date_time: DateTime) to_instant(timezone: Timezone): Result<Instant, LocalTimeError>
function (date_time: DateTime) to_string(): String

function (date: Date) weekday(): Weekday
function (date: Date) plus(value: Period): Result<Date, PeriodError>
function (date: Date) minus(value: Period): Result<Date, PeriodError>
function (date: Date) is_before(value: Date): Boolean
function (date: Date) is_after(value: Date): Boolean
function (date: Date) to_string(): String

function (time: Time) is_before(value: Time): Boolean
function (time: Time) is_after(value: Time): Boolean
function (time: Time) to_string(): String

function (month: Month) to_number(): Integer
function (number: Integer) to_month(): Result<Month, ConversionError>

function (timezone: Timezone) name(): String

function (text: String) to_date(): Result<Date, ConversionError>
function (text: String) to_time(): Result<Time, ConversionError>
function (text: String) to_date_time(): Result<DateTime, ConversionError>
function (text: String) to_instant(): Result<Instant, ConversionError>
function (text: String) to_timezone(): Result<Timezone, ConversionError>
```

`Duration` changes too:

- `DurationUnit.Microseconds` is new.
- `to_microseconds()` replaces `to_milliseconds()`, which would drop digits.
- The longest one goes from 292 million years to 292,000 years.

## Rules

- **An `Instant` is a point in time**, the same everywhere. A `Date`, a `Time` and a `DateTime` are what a calendar and a clock show, in one place.
- **A `DateTime` is a `Date` and a `Time`**, with no timezone. It is not a point in time until `to_instant` says where.
- **The timezone is always written.** No function uses the one of the computer without saying so.
- **The smallest step is the microsecond**, for an `Instant`, a `Time` and a `Duration`. `duration_since` gives a `Duration` in microseconds. Two calls to `Clock.now()` can give the same `Instant`.
- **`microsecond` is 0 by default**, once [0013](0013-default-values.md) is there. Until then, it is written like the others.
- **A month is a `Month`**, and a day is a number. For a month typed by someone, `to_month()` gives a `Result`: `12` is `Month.December`.
- **Years go from 1 to 9999**, so a text always has four digits for the year. An `Instant` stops one day before both ends: whatever the timezone, its date then stays inside these years.
- **`Timezone` is an enumerable** of the places of the IANA database, without `/`, `_` and `-`: `Timezone.EuropeParis`, `Timezone.AmericaNewYork`. The only one that is not a place is `Timezone.Utc`: names like `Etc/GMT+1`, `EST` and `Japan` are left out. A misspelled one does not compile.
- **Texts are ISO 8601**, both ways: `2026-12-28`, `09:30:00`, `2026-12-28T09:30:00` and `2026-12-28T09:30:00Z`. In JSON, they are these texts.
- **Microseconds are only in the text when there are some**, always with six digits: `09:30:00.250000`. Reading takes one to six digits. More is an error, since they would be dropped.
- **The text of an `Instant` ends with `Z`.** Reading one also takes an offset, like `+01:00`. With neither, it is an error: it could be anywhere.
- **All of them go in `"${...}"`**, since they have `to_string()`.
- **A `new` checks a `Date`, a `Time` and a `Period`**: 30 February does not exist, neither does 25 o'clock, and a `Period` is never negative.
- **Leap seconds are not there**, like in most systems: `23:59:60` is refused.

### When the day does not exist

One month after 31 December is 31 January, in the next year. But one month after 31 January is not a date. Vex does not choose between the end of February and 1 March: the error holds both.

```typescript
variable signed: Date = Date(year = 2026, month = Month.January, day = 31)

variable due: Date = match signed.plus(value = Period(value = 1, unit = PeriodUnit.Months)) {
  Result.Ok(date: Date) -> date
  Result.Error(error: PeriodError) -> match error {
    // Or error.first_of_next_month.
    MissingDayError -> error.last_of_month
    OverflowError -> signed
  }
}
```

It is the same one year after 29 February, and with `minus`. Days and weeks always give a date that exists.

For something that comes back every month, count from the first date: 31 January plus 1 month, then plus 2 months. Counting from the last result loses the 31: after 28 February comes 28 March. The README will say so.

### When the clocks change

In Paris, on 29 March 2026, the clocks go from 2:00 to 3:00. So 2:30 does not exist that night. In October, 2:30 comes twice. Vex says so, instead of choosing:

```typescript
variable opening: DateTime = DateTime(
  date = Date(year = 2026, month = Month.March, day = 29),
  time = Time(hour = 2, minute = 30, second = 0, microsecond = 0)
)

variable shown: String = match opening.to_instant(timezone = Timezone.EuropeParis) {
  Result.Ok(instant: Instant) -> instant.to_string()
  Result.Error(error: LocalTimeError) -> error.message()
}
```

## Errors

| Error | In | When |
|---|---|---|
| `InvalidDateError` | `Date(...)` | The day does not exist, like 30 February, or the year is not between 1 and 9999. |
| `InvalidTimeError` | `Time(...)` | The hour, the minute, the second or the microsecond is out of its range. |
| `NegativePeriodError` | `Period(...)` | The number is below 0. |
| `MissingDayError` | `PeriodError` | The month has no such day. It holds `last_of_month` and `first_of_next_month`. |
| `OverflowError` | `PeriodError` | The date is out of the years 1 to 9999. |
| `SkippedTimeError` | `LocalTimeError` | The clocks jump over this time that day. It holds `clock_change`, the instant when they do. |
| `RepeatedTimeError` | `LocalTimeError` | This time comes twice that day. It holds both instants, `first` and `second`. |
| `OverflowError` | `LocalTimeError`, `plus` and `minus` of an `Instant` | The instant is too far. |
| `ConversionError` | `to_date()` and the others | The text is not in the ISO form, or names nothing that exists. |

## Compiled, `--run` and the playground

- All three need the same timezone rules. A small container often has none, and two computers can have different ones. So the rules come with `vexc`, and only programs that use `Timezone` hold them.
- Their size in a program is to measure before choosing how they are stored.

## Tests

- Every day from 1600 to 2400, written as a text and read again.
- The first and the last day, and the first and the last `Instant` in the timezones farthest from UTC.
- One month and one year after each day of a leap year, and before it.
- Texts with no microseconds, with one to six digits, and with seven.
- The changes of the clock in both directions, in several timezones, and a timezone that changed its rules in the past.
- Each name of the IANA database that is a place gives one variant, and no two give the same.

## Not in this version

- Writing a date in a language, like "28 décembre 2026", or in a form of your choice.
- Calendars other than the usual one.
- `is_between`.
- `is_before` and `is_after` on a `DateTime`: on the night when 2:30 comes twice, they could be wrong. Compare the instants.
- A fake clock for tests: see [0032](0032-fakes-in-tests.md).
