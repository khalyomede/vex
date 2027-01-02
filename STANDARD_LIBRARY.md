# Standard library

The functions of every built-in type. The [README](README.md#documentation) says how Vex works.

- [Boolean](#boolean)
- [Integer](#integer)
- [Float](#float)
- [Decimal](#decimal)
- [Rounding](#rounding)
- [String](#string)
- [Symbol](#symbol)
- [Bytes](#bytes)
- [IntegerFormat](#integerformat)
- [ByteOrder](#byteorder)
- [Base64Format](#base64format)
- [List](#list)
- [Map](#map)
- [Entry](#entry)
- [Set](#set)
- [Maybe](#maybe)
- [Result](#result)
- [Error](#error)
- [Secret](#secret)
- [Random](#random)
- [Duration](#duration)
- [DurationUnit](#durationunit)
- [Clock](#clock)
- [Stopwatch](#stopwatch)
- [Instant](#instant)
- [DateTime](#datetime)
- [Date](#date)
- [Time](#time)
- [Period](#period)
- [PeriodUnit](#periodunit)
- [Month](#month)
- [Weekday](#weekday)
- [Timezone](#timezone)
- [Task](#task)
- [Channel](#channel)
- [Sender](#sender)
- [Path](#path)
- [File](#file)
- [Directory](#directory)
- [FileSize](#filesize)
- [FileSizeUnit](#filesizeunit)
- [LineReader](#linereader)
- [Line](#line)
- [FileWriter](#filewriter)
- [Output](#output)
- [Input](#input)
- [InputReader](#inputreader)
- [InputLine](#inputline)
- [HttpServer](#httpserver)
- [HttpRequest](#httprequest)
- [HttpResponse](#httpresponse)
- [HttpMethod](#httpmethod)
- [HttpStatus](#httpstatus)
- [HttpHeader](#httpheader)
- [FormFile](#formfile)
- [WebSocket](#websocket)
- [WebSocketMessage](#websocketmessage)
- [WebSocketText](#websockettext)
- [WebSocketBytes](#websocketbytes)
- [WebSocketClose](#websocketclose)
- [WebSocketRequest](#websocketrequest)
- [WebSocketRoom](#websocketroom)
- [Stop](#stop)
- [Tls](#tls)
- [Port](#port)
- [Url](#url)
- [UrlPath](#urlpath)
- [UrlScheme](#urlscheme)
- [Domain](#domain)
- [Tcp](#tcp)
- [TcpConnection](#tcpconnection)
- [JSON](#json)
- [SqlTable](#sqltable)
- [SqlColumn](#sqlcolumn)
- [SqlCondition](#sqlcondition)
- [SqlFilter](#sqlfilter)
- [SqlOrder](#sqlorder)
- [SqlLimit](#sqllimit)
- [SqlUpdate](#sqlupdate)
- [SqlQuery](#sqlquery)
- [SqlChange](#sqlchange)
- [SqlDirection](#sqldirection)
- [SqlValue](#sqlvalue)
- [PostgreSqlConnection](#postgresqlconnection)
- [PostgreSqlTransaction](#postgresqltransaction)
- [Sqlite](#sqlite)
- [SqliteConnection](#sqliteconnection)
- [SqliteTransaction](#sqlitetransaction)
- [SqlTransactionOutcome](#sqltransactionoutcome)
- [SqlCommit](#sqlcommit)
- [SqlRollback](#sqlrollback)
- [Test](#test)
- [Assert](#assert)

Each function is shown with its signature: the value it is called on comes first, in parentheses, then the function's name, its parameters, and the type it gives back. In `List<T>`, `T` stands for the type of the items.

<!-- skip -->
```typescript
function (number: Integer) plus(value: Integer): Result<Integer, OverflowError>
```

## Boolean

A Boolean is either `Boolean.True` or `Boolean.False`. See [Conditions](README.md#conditions).

- [not (Boolean)](#not-boolean)
- [and (Boolean)](#and-boolean)
- [or (Boolean)](#or-boolean)
- [equals (Boolean)](#equals-boolean)
- [to_string (Boolean)](#to_string-boolean)

### not (Boolean)

Gives the opposite value.

<!-- skip -->
```typescript
function (boolean: Boolean) not(): Boolean
```

```typescript
from vex import Boolean

variable is_banned: Boolean = Boolean.False

// Boolean.True
variable is_allowed: Boolean = is_banned.not()
```

[Back to Boolean](#boolean)

### and (Boolean)

Gives `Boolean.True` when both values are true.

<!-- skip -->
```typescript
function (boolean: Boolean) and(value: Boolean): Boolean
```

```typescript
from vex import Boolean

variable is_adult: Boolean = Boolean.True
variable has_card: Boolean = Boolean.False

// Boolean.False
variable can_borrow: Boolean = is_adult.and(value = has_card)
```

[Back to Boolean](#boolean)

### or (Boolean)

Gives `Boolean.True` when at least one of the values is true.

<!-- skip -->
```typescript
function (boolean: Boolean) or(value: Boolean): Boolean
```

```typescript
from vex import Boolean

variable is_admin: Boolean = Boolean.False
variable is_author: Boolean = Boolean.True

// Boolean.True
variable can_edit: Boolean = is_admin.or(value = is_author)
```

[Back to Boolean](#boolean)

### equals (Boolean)

Gives `Boolean.True` when both values are the same.

<!-- skip -->
```typescript
function (boolean: Boolean) equals(value: Boolean): Boolean
```

```typescript
from vex import Boolean

variable wants_newsletter: Boolean = Boolean.True
variable subscribed: Boolean = Boolean.False

// Boolean.False
variable up_to_date: Boolean = wants_newsletter.equals(value = subscribed)
```

[Back to Boolean](#boolean)

### to_string (Boolean)

Gives `"true"` or `"false"`. It is what `${...}` writes for a Boolean.

<!-- skip -->
```typescript
function (boolean: Boolean) to_string(): String
```

```typescript
from vex import Boolean
from vex import String

variable is_paid: Boolean = Boolean.True

// "true"
variable text: String = is_paid.to_string()
```

[Back to Boolean](#boolean)

[Back to Standard library](#standard-library)

## Integer

An Integer is a whole number. Arithmetic can fail: a result too large for an Integer is an `OverflowError`, and dividing by zero is a `DivisionByZeroError`. So these functions return a [Result](#result).

- [plus (Integer)](#plus-integer)
- [minus (Integer)](#minus-integer)
- [multiplied_by (Integer)](#multiplied_by-integer)
- [divided_by (Integer)](#divided_by-integer)
- [remainder (Integer)](#remainder-integer)
- [equals (Integer)](#equals-integer)
- [is_less_than (Integer)](#is_less_than-integer)
- [is_greater_than (Integer)](#is_greater_than-integer)
- [is_between (Integer)](#is_between-integer)
- [to_string (Integer)](#to_string-integer)
- [to_float (Integer)](#to_float-integer)
- [to_decimal (Integer)](#to_decimal-integer)
- [to_bytes (Integer)](#to_bytes-integer)

### plus (Integer)

Adds a number.

<!-- skip -->
```typescript
function (number: Integer) plus(value: Integer): Result<Integer, OverflowError>
```

```typescript
from vex import Integer
from vex import Result

variable age: Integer = 25

// 35
variable age_in_ten_years: Integer = match age.plus(value = 10) {
  Result.Ok(older: Integer) -> older
  Result.Error -> age
}
```

[Back to Integer](#integer)

### minus (Integer)

Subtracts a number.

<!-- skip -->
```typescript
function (number: Integer) minus(value: Integer): Result<Integer, OverflowError>
```

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result

variable stock: Integer = 12

// Result.Ok(value = 9)
variable left: Result<Integer, OverflowError> = stock.minus(value = 3)
```

[Back to Integer](#integer)

### multiplied_by (Integer)

Multiplies by a number.

<!-- skip -->
```typescript
function (number: Integer) multiplied_by(value: Integer): Result<Integer, OverflowError>
```

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result

variable delay: Integer = 5

// Result.Ok(value = 10)
variable next_delay: Result<Integer, OverflowError> = delay.multiplied_by(value = 2)
```

[Back to Integer](#integer)

### divided_by (Integer)

Divides by a number, and rounds toward zero: `7` divided by `2` is `3`. It fails with a `DivisionError`, which is either a `DivisionByZeroError` or an `OverflowError`.

<!-- skip -->
```typescript
function (number: Integer) divided_by(value: Integer): Result<Integer, DivisionError>
```

```typescript
from vex import DivisionError
from vex import Integer
from vex import Result

variable minutes: Integer = 135

// Result.Ok(value = 2)
variable hours: Result<Integer, DivisionError> = minutes.divided_by(value = 60)
```

[Back to Integer](#integer)

### remainder (Integer)

What is left after dividing, with the sign of the divided number.

<!-- skip -->
```typescript
function (number: Integer) remainder(value: Integer): Result<Integer, DivisionByZeroError>
```

```typescript
from vex import DivisionByZeroError
from vex import Integer
from vex import Result

variable minutes: Integer = 135

// Result.Ok(value = 15)
variable minutes_left: Result<Integer, DivisionByZeroError> = minutes.remainder(value = 60)
```

[Back to Integer](#integer)

### equals (Integer)

Gives `Boolean.True` when both numbers are the same.

<!-- skip -->
```typescript
function (number: Integer) equals(value: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable answer: Integer = 42

// Boolean.True
variable is_right: Boolean = answer.equals(value = 42)
```

[Back to Integer](#integer)

### is_less_than (Integer)

Gives `Boolean.True` when the number is smaller than the other.

<!-- skip -->
```typescript
function (number: Integer) is_less_than(value: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable age: Integer = 16

// Boolean.True
variable is_minor: Boolean = age.is_less_than(value = 18)
```

[Back to Integer](#integer)

### is_greater_than (Integer)

Gives `Boolean.True` when the number is larger than the other.

<!-- skip -->
```typescript
function (number: Integer) is_greater_than(value: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable cart_total: Integer = 120

// Boolean.True
variable free_shipping: Boolean = cart_total.is_greater_than(value = 100)
```

[Back to Integer](#integer)

### is_between (Integer)

Gives `Boolean.True` when the number is between the minimum and the maximum, both included.

<!-- skip -->
```typescript
function (number: Integer) is_between(minimum: Integer, maximum: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable rating: Integer = 5

// Boolean.True
variable is_valid: Boolean = rating.is_between(minimum = 1, maximum = 5)
```

[Back to Integer](#integer)

### to_string (Integer)

Gives the number as a text.

<!-- skip -->
```typescript
function (number: Integer) to_string(): String
```

```typescript
from vex import Integer
from vex import String

variable year: Integer = 2026

// "2026"
variable text: String = year.to_string()
```

[Back to Integer](#integer)

### to_float (Integer)

Gives the number as a Float. It is exact up to 2⁵³, about 9 million billion.

<!-- skip -->
```typescript
function (number: Integer) to_float(): Float
```

```typescript
from vex import Float
from vex import Integer

variable quantity: Integer = 3

// 3.0
variable amount: Float = quantity.to_float()
```

[Back to Integer](#integer)

### to_decimal (Integer)

Gives the number as a [Decimal](#decimal), always exactly, with no digit after the dot.

<!-- skip -->
```typescript
function (number: Integer) to_decimal(): Decimal
```

```typescript
from vex import Decimal
from vex import Integer

variable quantity: Integer = 3

// 3
variable amount: Decimal = quantity.to_decimal()
```

[Back to Integer](#integer)

### to_bytes (Integer)

Writes the number on 2, 4 or 8 bytes, as an [IntegerFormat](#integerformat) and a [ByteOrder](#byteorder) say. It fails with a `ConversionError` when the number does not fit, like 70,000 on 2 bytes, or -1 in an unsigned format. [integer_at](#integer_at-bytes) reads it again.

<!-- skip -->
```typescript
function (number: Integer) to_bytes(format: IntegerFormat, order: ByteOrder): Result<Bytes, ConversionError>
```

```typescript
from vex import ByteOrder
from vex import Bytes
from vex import ConversionError
from vex import Integer
from vex import IntegerFormat
from vex import Result

variable length: Integer = 256

// Result.Ok(value = Bytes(value = [0, 0, 1, 0]))
variable written: Result<Bytes, ConversionError> = length.to_bytes(format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)
```

For one byte, use [Bytes.from_integers](#from_integers-bytes).

[Back to Integer](#integer)

[Back to Standard library](#standard-library)

## Float

A Float is always a real number: a result too large to fit, or a division by zero, is an error, never "infinity". So arithmetic returns a [Result](#result), like for Integers.

- [plus (Float)](#plus-float)
- [minus (Float)](#minus-float)
- [multiplied_by (Float)](#multiplied_by-float)
- [divided_by (Float)](#divided_by-float)
- [equals (Float)](#equals-float)
- [is_less_than (Float)](#is_less_than-float)
- [is_greater_than (Float)](#is_greater_than-float)
- [is_between (Float)](#is_between-float)
- [round (Float)](#round-float)
- [floor (Float)](#floor-float)
- [ceil (Float)](#ceil-float)
- [to_string (Float)](#to_string-float)
- [to_decimal (Float)](#to_decimal-float)

### plus (Float)

Adds a number.

<!-- skip -->
```typescript
function (number: Float) plus(value: Float): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import Result

variable price: Float = 9.5

// 11.5
variable with_shipping: Float = match price.plus(value = 2.0) {
  Result.Ok(total: Float) -> total
  Result.Error -> price
}
```

[Back to Float](#float)

### minus (Float)

Subtracts a number.

<!-- skip -->
```typescript
function (number: Float) minus(value: Float): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import OverflowError
from vex import Result

variable balance: Float = 100.0

// Result.Ok(value = 75.5)
variable after_payment: Result<Float, OverflowError> = balance.minus(value = 24.5)
```

[Back to Float](#float)

### multiplied_by (Float)

Multiplies by a number.

<!-- skip -->
```typescript
function (number: Float) multiplied_by(value: Float): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import OverflowError
from vex import Result

variable price: Float = 20.0

// Result.Ok(value = 24.0)
variable with_tax: Result<Float, OverflowError> = price.multiplied_by(value = 1.2)
```

[Back to Float](#float)

### divided_by (Float)

Divides by a number. It fails with a `DivisionError`, which is either a `DivisionByZeroError` or an `OverflowError`.

<!-- skip -->
```typescript
function (number: Float) divided_by(value: Float): Result<Float, DivisionError>
```

```typescript
from vex import DivisionError
from vex import Float
from vex import Result

variable bill: Float = 90.0

// Result.Ok(value = 30.0)
variable share: Result<Float, DivisionError> = bill.divided_by(value = 3.0)
```

[Back to Float](#float)

### equals (Float)

Gives `Boolean.True` when both numbers are the same.

<!-- skip -->
```typescript
function (number: Float) equals(value: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable temperature: Float = 0.0

// Boolean.True
variable is_freezing_point: Boolean = temperature.equals(value = 0.0)
```

[Back to Float](#float)

### is_less_than (Float)

Gives `Boolean.True` when the number is smaller than the other.

<!-- skip -->
```typescript
function (number: Float) is_less_than(value: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable grade: Float = 9.5

// Boolean.True
variable failed: Boolean = grade.is_less_than(value = 10.0)
```

[Back to Float](#float)

### is_greater_than (Float)

Gives `Boolean.True` when the number is larger than the other.

<!-- skip -->
```typescript
function (number: Float) is_greater_than(value: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable temperature: Float = 38.5

// Boolean.True
variable has_fever: Boolean = temperature.is_greater_than(value = 38.0)
```

[Back to Float](#float)

### is_between (Float)

Gives `Boolean.True` when the number is between the minimum and the maximum, both included.

<!-- skip -->
```typescript
function (number: Float) is_between(minimum: Float, maximum: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable latitude: Float = 48.85

// Boolean.True
variable is_valid: Boolean = latitude.is_between(minimum = -90.0, maximum = 90.0)
```

[Back to Float](#float)

### round (Float)

Gives the nearest Integer. Halves go away from zero: `2.5` gives `3`, and `-2.5` gives `-3`. A Float too large for an Integer is an `OverflowError`.

<!-- skip -->
```typescript
function (number: Float) round(): Result<Integer, OverflowError>
```

```typescript
from vex import Float
from vex import Integer
from vex import OverflowError
from vex import Result

variable grade: Float = 17.79

// Result.Ok(value = 18)
variable rounded: Result<Integer, OverflowError> = grade.round()
```

[Back to Float](#float)

### floor (Float)

Gives the nearest Integer below, or equal.

<!-- skip -->
```typescript
function (number: Float) floor(): Result<Integer, OverflowError>
```

```typescript
from vex import Float
from vex import Integer
from vex import OverflowError
from vex import Result

variable age: Float = 17.9

// Result.Ok(value = 17)
variable full_years: Result<Integer, OverflowError> = age.floor()
```

[Back to Float](#float)

### ceil (Float)

Gives the nearest Integer above, or equal.

<!-- skip -->
```typescript
function (number: Float) ceil(): Result<Integer, OverflowError>
```

```typescript
from vex import Float
from vex import Integer
from vex import OverflowError
from vex import Result

variable boxes_needed: Float = 4.2

// Result.Ok(value = 5)
variable boxes: Result<Integer, OverflowError> = boxes_needed.ceil()
```

[Back to Float](#float)

### to_string (Float)

Gives the number as a text.

<!-- skip -->
```typescript
function (number: Float) to_string(): String
```

```typescript
from vex import Float
from vex import String

variable price: Float = 9.5

// "9.5"
variable text: String = price.to_string()
```

### to_decimal (Float)

Gives the number as a [Decimal](#decimal), rounded to `scale` digits after the dot. The Float is read as [to_string](#to_string-float) writes it, with 15 digits: `0.1` gives `0.1`, and not the `0.1000000000000000055` a Float really holds. It fails with an `OverflowError` when the number does not fit in a Decimal.

<!-- skip -->
```typescript
function (number: Float) to_decimal(scale: Integer, rounding: Rounding): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import Float
from vex import OverflowError
from vex import Result
from vex import Rounding

variable ratio: Float = 2.675

// Result.Ok(value = 2.68)
variable rounded: Result<Decimal, OverflowError> = ratio.to_decimal(scale = 2, rounding = Rounding.HalfUp)
```

[Back to Float](#float)

[Back to Standard library](#standard-library)

## Decimal

A Decimal is an exact number, for money and anything counted in fixed units: `0.1` plus `0.2` is exactly `0.3`, where Floats give `0.30000000000000004`.

It is written `Decimal(value = 2.50)`, with a number written directly in the code. The compiler reads its digits as they are written, so `2.50` keeps its last `0` and reads `"2.50"`. To make a Decimal from a value, use `to_decimal` on an [Integer](#to_decimal-integer), a [String](#to_decimal-string) or a [Float](#to_decimal-float).

```typescript
from vex import Decimal

variable price: Decimal = Decimal(value = 2.50)
variable discount: Decimal = Decimal(value = -0.05)
```

Each Decimal keeps its own number of digits after the dot, its scale: `2.50` has a scale of 2, and `1.2` a scale of 1. Its digits, without the dot, fit in 64 bits, like an [Integer](#integer), and the scale goes from 0 to 18.

- `plus`, `minus` and `multiplied_by` keep every digit: `2.50` times `1.2` is `3.000`. When the result does not fit, it is an `OverflowError`. That is also the case when a multiplication would need more than 18 digits after the dot: round first.
- `divided_by` and `round` always say how many digits to keep, and how to round. Nothing is rounded without being written.
- Decimals are compared by their value: `2.5` equals `2.50`.

How to round is a `Rounding`, a built-in [enumerable](README.md#enumerables):

| Rounding | Rounds | Example |
|---|---|---|
| `Rounding.HalfEven` | To the nearest, and a half to the even digit. Also called banker's rounding, the usual choice for accounting. | `2.5` gives `2`, `3.5` gives `4` |
| `Rounding.HalfUp` | To the nearest, and a half away from zero, as taught at school. | `2.5` gives `3`, `-2.5` gives `-3` |
| `Rounding.Up` | Away from zero. | `2.41` gives `2.5` |
| `Rounding.Down` | Toward zero. | `-2.49` gives `-2.4` |
| `Rounding.Ceiling` | Toward the larger number. | `-2.41` gives `-2.4` |
| `Rounding.Floor` | Toward the smaller number. | `-2.41` gives `-2.5` |

- [plus (Decimal)](#plus-decimal)
- [minus (Decimal)](#minus-decimal)
- [multiplied_by (Decimal)](#multiplied_by-decimal)
- [divided_by (Decimal)](#divided_by-decimal)
- [round (Decimal)](#round-decimal)
- [equals (Decimal)](#equals-decimal)
- [is_less_than (Decimal)](#is_less_than-decimal)
- [is_greater_than (Decimal)](#is_greater_than-decimal)
- [is_between (Decimal)](#is_between-decimal)
- [to_string (Decimal)](#to_string-decimal)
- [to_float (Decimal)](#to_float-decimal)

### plus (Decimal)

Adds a number. The result keeps the larger scale: `0.1` plus `0.20` is `0.30`.

<!-- skip -->
```typescript
function (number: Decimal) plus(value: Decimal): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import Result

variable price: Decimal = Decimal(value = 0.1)

// 0.30
variable total: Decimal = match price.plus(value = Decimal(value = 0.20)) {
  Result.Ok(sum: Decimal) -> sum
  Result.Error -> price
}
```

[Back to Decimal](#decimal)

### minus (Decimal)

Subtracts a number. The result keeps the larger scale.

<!-- skip -->
```typescript
function (number: Decimal) minus(value: Decimal): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result

variable balance: Decimal = Decimal(value = 100.00)

// Result.Ok(value = 75.50)
variable after_payment: Result<Decimal, OverflowError> = balance.minus(value = Decimal(value = 24.50))
```

[Back to Decimal](#decimal)

### multiplied_by (Decimal)

Multiplies by a number, keeping every digit: the result's scale is the sum of both scales. Past 18 digits after the dot, it is an `OverflowError`.

<!-- skip -->
```typescript
function (number: Decimal) multiplied_by(value: Decimal): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result

variable price: Decimal = Decimal(value = 19.90)

// Result.Ok(value = 23.880)
variable with_tax: Result<Decimal, OverflowError> = price.multiplied_by(value = Decimal(value = 1.2))
```

[Back to Decimal](#decimal)

### divided_by (Decimal)

Divides by a number, keeping `scale` digits after the dot, from 0 to 18, rounded with `rounding`. It fails with a `DivisionError`: a `DivisionByZeroError`, or an `OverflowError` when the result does not fit.

<!-- skip -->
```typescript
function (number: Decimal) divided_by(value: Decimal, scale: Integer, rounding: Rounding): Result<Decimal, DivisionError>
```

```typescript
from vex import Decimal
from vex import DivisionError
from vex import Result
from vex import Rounding

variable bill: Decimal = Decimal(value = 100.00)

// Result.Ok(value = 33.33)
variable share: Result<Decimal, DivisionError> = bill.divided_by(value = Decimal(value = 3), scale = 2, rounding = Rounding.HalfEven)
```

[Back to Decimal](#decimal)

### round (Decimal)

Keeps `scale` digits after the dot, from 0 to 18, rounded with `rounding`. A larger scale adds zeros: `2.5` rounded to a scale of 2 is `2.50`. That can make the digits too many for 64 bits, so it returns a Result.

<!-- skip -->
```typescript
function (number: Decimal) round(scale: Integer, rounding: Rounding): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result
from vex import Rounding

variable with_tax: Decimal = Decimal(value = 23.885)

// Result.Ok(value = 23.88)
variable charged: Result<Decimal, OverflowError> = with_tax.round(scale = 2, rounding = Rounding.HalfEven)
```

[Back to Decimal](#decimal)

### equals (Decimal)

Checks that two numbers have the same value, whatever their scale.

<!-- skip -->
```typescript
function (number: Decimal) equals(value: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable price: Decimal = Decimal(value = 2.50)

// Boolean.True
variable same: Boolean = price.equals(value = Decimal(value = 2.5))
```

[Back to Decimal](#decimal)

### is_less_than (Decimal)

Checks that the number is smaller than another.

<!-- skip -->
```typescript
function (number: Decimal) is_less_than(value: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable balance: Decimal = Decimal(value = 12.30)

// Boolean.True
variable low: Boolean = balance.is_less_than(value = Decimal(value = 20))
```

[Back to Decimal](#decimal)

### is_greater_than (Decimal)

Checks that the number is larger than another.

<!-- skip -->
```typescript
function (number: Decimal) is_greater_than(value: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable total: Decimal = Decimal(value = 120.00)

// Boolean.True
variable free_shipping: Boolean = total.is_greater_than(value = Decimal(value = 100))
```

[Back to Decimal](#decimal)

### is_between (Decimal)

Checks that the number is between a minimum and a maximum, both included.

<!-- skip -->
```typescript
function (number: Decimal) is_between(minimum: Decimal, maximum: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable rate: Decimal = Decimal(value = 0.055)

// Boolean.True
variable usual: Boolean = rate.is_between(minimum = Decimal(value = 0.05), maximum = Decimal(value = 0.20))
```

[Back to Decimal](#decimal)

### to_string (Decimal)

Gives the number as a text, with every digit of its scale.

<!-- skip -->
```typescript
function (number: Decimal) to_string(): String
```

```typescript
from vex import Decimal
from vex import String

variable price: Decimal = Decimal(value = 2.50)

// "2.50"
variable text: String = price.to_string()
```

[Back to Decimal](#decimal)

### to_float (Decimal)

Gives the number as the nearest Float, which may not be exact.

<!-- skip -->
```typescript
function (number: Decimal) to_float(): Float
```

```typescript
from vex import Decimal
from vex import Float

variable price: Decimal = Decimal(value = 2.50)

// 2.5
variable amount: Float = price.to_float()
```

[Back to Decimal](#decimal)

[Back to Standard library](#standard-library)

## Rounding

An [enumerable](README.md#enumerables) of the ways to round a [Decimal](#decimal): `Rounding.HalfEven`, `HalfUp`, `Up`, `Down`, `Ceiling` and `Floor`. What each one gives is in [Decimal](#decimal).

[Back to Standard library](#standard-library)

## String

A String is a piece of text. It counts in [symbols](#symbol), characters as people see them, never in bytes: `"été🇫🇷"` has a length of 4.

- [line_break (String)](#line_break-string)
- [carriage_return (String)](#carriage_return-string)
- [tab (String)](#tab-string)
- [length (String)](#length-string)
- [is_empty (String)](#is_empty-string)
- [equals (String)](#equals-string)
- [contains (String)](#contains-string)
- [starts_with (String)](#starts_with-string)
- [ends_with (String)](#ends_with-string)
- [split (String)](#split-string)
- [to_string (String)](#to_string-string)
- [to_integer (String)](#to_integer-string)
- [to_float (String)](#to_float-string)
- [to_decimal (String)](#to_decimal-string)
- [to_symbols (String)](#to_symbols-string)
- [to_bytes (String)](#to_bytes-string)
- [parse_hex (String)](#parse_hex-string)
- [parse_base64 (String)](#parse_base64-string)
- [to_url (String)](#to_url-string)

Other functions read a text too, and are with the type that they give: [to_path](#to_path-string), [to_date](#to_date-string), [to_time](#to_time-string), [to_date_time](#to_date_time-string), [to_instant](#to_instant-string) and [to_timezone](#to_timezone-string). A text written in the code is [read while compiling](README.md#texts-read-while-compiling).

### line_break (String)

Gives a line break, `\n`, on every system. It is the one of a [text over several lines](README.md#strings), and the one that ends the lines of a file.

<!-- skip -->
```typescript
function String.line_break(): String
```

```typescript
from vex import List
from vex import String

variable books: List<String> = ["Dune", "Emma"]

// Dune
// Emma
variable shelf: String = books.join(separator = String.line_break())
```

[Back to String](#string)

### carriage_return (String)

Gives a carriage return, `\r`. HTTP, emails and files made on Windows end each line with one, then a line break.

<!-- skip -->
```typescript
function String.carriage_return(): String
```

```typescript
from vex import String

variable carriage_return: String = String.carriage_return()
variable line_break: String = String.line_break()
variable end_of_line: String = "${carriage_return}${line_break}"
variable command: String = "PING${end_of_line}"
```

> [!NOTE]
> A carriage return followed by a line break is one [symbol](#symbol), so the `length()` of `end_of_line` is `1`. It is 2 bytes.

[Back to String](#string)

### tab (String)

Gives a tab, `\t`, like the one between the columns of a TSV file.

<!-- skip -->
```typescript
function String.tab(): String
```

```typescript
from vex import List
from vex import String

variable cells: List<String> = ["Dune", "412"]

// "Dune" and "412", with a tab between them
variable row: String = cells.join(separator = String.tab())
```

[Back to String](#string)

### length (String)

Gives the number of [symbols](#symbol), characters as people see them: `"été🇫🇷"` has a length of `4`, even though the flag is made of two Unicode code points.

<!-- skip -->
```typescript
function (text: String) length(): Integer
```

```typescript
from vex import Integer
from vex import String

variable city: String = "Orléans"

// 7
variable letters: Integer = city.length()
```

[Back to String](#string)

### is_empty (String)

Gives `Boolean.True` when the text has no characters.

<!-- skip -->
```typescript
function (text: String) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable comment: String = ""

// Boolean.True
variable no_comment: Boolean = comment.is_empty()
```

[Back to String](#string)

### equals (String)

Gives `Boolean.True` when both texts are the same, character for character.

<!-- skip -->
```typescript
function (text: String) equals(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable answer: String = "yes"

// Boolean.True
variable agreed: Boolean = answer.equals(value = "yes")
```

[Back to String](#string)

### contains (String)

Gives `Boolean.True` when the other text appears in this one.

<!-- skip -->
```typescript
function (text: String) contains(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable email: String = "ada@example.com"

// Boolean.True
variable has_at_sign: Boolean = email.contains(value = "@")
```

[Back to String](#string)

### starts_with (String)

Gives `Boolean.True` when the text begins with the other one.

<!-- skip -->
```typescript
function (text: String) starts_with(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable title: String = "Dune Messiah"

// Boolean.True
variable is_dune: Boolean = title.starts_with(value = "Dune")
```

[Back to String](#string)

### ends_with (String)

Gives `Boolean.True` when the text ends with the other one.

<!-- skip -->
```typescript
function (text: String) ends_with(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable file_name: String = "invoice.pdf"

// Boolean.True
variable is_pdf: Boolean = file_name.ends_with(value = ".pdf")
```

[Back to String](#string)

### split (String)

Cuts the text at each separator, and gives the pieces. An empty separator gives each [symbol](#symbol), as a String.

<!-- skip -->
```typescript
function (text: String) split(separator: String): List<String>
```

```typescript
from vex import List
from vex import String

variable tags: String = "vex,compiler,ocaml"

// ["vex", "compiler", "ocaml"]
variable each_tag: List<String> = tags.split(separator = ",")
```

[Back to String](#string)

### to_string (String)

Gives the same text. Every built-in has a `to_string()`, so any of them can go inside `${...}`.

<!-- skip -->
```typescript
function (text: String) to_string(): String
```

```typescript
from vex import String

variable name: String = "Ada"

// "Ada"
variable same: String = name.to_string()
```

[Back to String](#string)

### to_integer (String)

Reads a whole number. The text must be written like an Integer in Vex, like `"-12"`, without spaces or a `+`. Otherwise, or when the number is too large, the result is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_integer(): Result<Integer, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

variable typed: String = "42"

// Result.Ok(value = 42)
variable age: Result<Integer, ConversionError> = typed.to_integer()
```

[Back to String](#string)

### to_float (String)

Reads a number with or without decimals, like `"2.5"` or `"3"`. Otherwise, the result is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_float(): Result<Float, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Float
from vex import Result
from vex import String

variable typed: String = "19.99"

// Result.Ok(value = 19.99)
variable price: Result<Float, ConversionError> = typed.to_float()
```

[Back to String](#string)

### to_decimal (String)

Reads a [Decimal](#decimal), keeping every digit as written: `"2.50"` gives `2.50`. The text is written like a number in Vex, with at most 18 digits after the dot. Otherwise, the result is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_decimal(): Result<Decimal, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Decimal
from vex import Result
from vex import String

variable typed: String = "19.90"

// Result.Ok(value = 19.90)
variable price: Result<Decimal, ConversionError> = typed.to_decimal()
```

[Back to String](#string)

### to_symbols (String)

Cuts the text into its [symbols](#symbol).

<!-- skip -->
```typescript
function (text: String) to_symbols(): List<Symbol>
```

```typescript
from vex import List
from vex import String
from vex import Symbol

variable greeting: String = "😇🇫🇷🇫🇷"

// [😇, 🇫🇷, 🇫🇷]
variable symbols: List<Symbol> = greeting.to_symbols()
```

[Back to String](#string)

### to_bytes (String)

Gives the text's [bytes](#bytes), in UTF-8: `é` is two bytes, and `🇫🇷` is eight.

<!-- skip -->
```typescript
function (text: String) to_bytes(): Bytes
```

```typescript
from vex import Bytes
from vex import String

variable word: String = "été"

// Bytes(value = [195, 169, 116, 195, 169])
variable bytes: Bytes = word.to_bytes()
```

[Back to String](#string)

### parse_hex (String)

Reads what [to_hex](#to_hex-bytes) writes: two hexadecimal digits for each byte, in lowercase or in capitals. An empty text gives no bytes. It fails with a `ConversionError` when the text holds anything else, like a space or `0x`, or an odd number of digits.

<!-- skip -->
```typescript
function (text: String) parse_hex(): Result<Bytes, ConversionError>
```

```typescript
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import String

// Bytes(value = [0, 16, 255])
variable key: Bytes = "0010ff".parse_hex()

// Result.Ok(value = Bytes(value = [0, 16, 255]))
variable typed: String = "0010ff"
variable read: Result<Bytes, ConversionError> = typed.parse_hex()
```

[Back to String](#string)

### parse_base64 (String)

Reads what [to_base64](#to_base64-bytes) writes, in the form that a [Base64Format](#base64format) says. An empty text gives no bytes. It fails with a `ConversionError` when the text is not exactly what `to_base64` writes: a space, a line break, a missing `=` or a digit of the other form is never skipped.

<!-- skip -->
```typescript
function (text: String) parse_base64(format: Base64Format): Result<Bytes, ConversionError>
```

```typescript
from vex import Base64Format
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import String

// The bytes of "abc"
variable written: Bytes = "YWJj".parse_base64(format = Base64Format.Standard)

// Result.Ok, with the same bytes
variable received: String = "YWJj"
variable decoded: Result<Bytes, ConversionError> = received.parse_base64(format = Base64Format.Standard)
```

Emails and certificates write base64 on several lines. Remove the line breaks first:

```typescript
from vex import Base64Format
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import String

variable lines: String = """
  Zm9v
  YmFy
  """

variable one_line: String = lines.split(separator = String.line_break()).join(separator = "")

// Result.Ok, with the bytes of "foobar"
variable decoded: Result<Bytes, ConversionError> = one_line.parse_base64(format = Base64Format.Standard)
```

> [!NOTE]
> Emails, and files made on Windows, end each line with a [carriage return](#carriage_return-string), then a line break. Removing only the line breaks leaves the carriage returns, and reading then fails.

[Back to String](#string)

### to_url (String)

Reads a whole [Url](#url), like `https://example.com/books?page=2`. It fails with an `InvalidUrlError` when the text is not one, like `example.com`, which does not say `https://`. To make one from its parts, see [Url](#url).

<!-- skip -->
```typescript
function (text: String) to_url(): Result<Url, InvalidUrlError>
```

```typescript
from vex import InvalidUrlError
from vex import Result
from vex import String
from vex import Url

// Read while compiling: a Url, not a Result
variable books: Url = "https://example.com/books?page=2".to_url()

function (text: String) read_url(): Result<Url, InvalidUrlError> {
  return text.to_url()
}
```

A text with a value inside does not compile, since the value could change where the request goes: see [URLs](README.md#urls).

[Back to String](#string)

[Back to Standard library](#standard-library)

## Symbol

A Symbol is one character as people see it: `é`, `😇` and `🇫🇷` are one symbol each. Some characters are made of several Unicode code points: the French flag is two regional letters, 🇫 then 🇷, and `👍🏽` is a thumb then a skin tone. A symbol holds all of them, following Unicode's extended grapheme clusters (Unicode 16).

A symbol is what people count on a screen, like a `Character` in Swift, and not a single Unicode code point like a rune in Go.

It is written `Symbol(value = "é")`, with a text written directly in the code, holding exactly one symbol. The compiler checks it: `Symbol(value = "🇫🇷🇧🇪")` does not compile, since it holds two. To make symbols from a value, use [to_symbols](#to_symbols-string) on a String, or [Symbol.from_codes](#from_codes-symbol).

```typescript
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")
```

Symbols are compared by their code points. `é` can be written as one code point, or as an `e` followed by an accent: both are one symbol, but two different symbols for now.

- [from_codes (Symbol)](#from_codes-symbol)
- [equals (Symbol)](#equals-symbol)
- [codes (Symbol)](#codes-symbol)
- [to_string (Symbol)](#to_string-symbol)

### from_codes (Symbol)

Makes a symbol from its Unicode code points, called on the type itself. It fails with a `ConversionError` when a number is not a character, or when the codes do not make exactly one symbol.

<!-- skip -->
```typescript
function Symbol.from_codes(codes: List<Integer>): Result<Symbol, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Result
from vex import Symbol

// Result.Ok(value = 🇫🇷)
variable flag: Result<Symbol, ConversionError> = Symbol.from_codes(codes = [127467, 127479])
```

[Back to Symbol](#symbol)

### equals (Symbol)

Checks that two symbols are the same.

<!-- skip -->
```typescript
function (symbol: Symbol) equals(value: Symbol): Boolean
```

```typescript
from vex import Boolean
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// Boolean.False
variable same: Boolean = flag.equals(value = Symbol(value = "🇧🇪"))
```

[Back to Symbol](#symbol)

### codes (Symbol)

Gives the Unicode code points the symbol is made of.

<!-- skip -->
```typescript
function (symbol: Symbol) codes(): List<Integer>
```

```typescript
from vex import Integer
from vex import List
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// [127467, 127479]
variable codes: List<Integer> = flag.codes()
```

[Back to Symbol](#symbol)

### to_string (Symbol)

Gives the symbol as a text.

<!-- skip -->
```typescript
function (symbol: Symbol) to_string(): String
```

```typescript
from vex import String
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// "🇫🇷"
variable text: String = flag.to_string()
```

[Back to Symbol](#symbol)

[Back to Standard library](#standard-library)

## Bytes

Bytes are raw data, like the content of a file, an image or the body of an HTTP request: a sequence of bytes, each a number from 0 to 255. They never change: `append` gives new bytes.

They are written `Bytes(value = [104, 105])`, with numbers written directly in the code. The compiler checks each one: `Bytes(value = [256])` does not compile. To make bytes from a value, use [to_bytes](#to_bytes-string) on a String or [on an Integer](#to_bytes-integer), or [Bytes.from_integers](#from_integers-bytes). To read bytes written as a text, use [parse_hex](#parse_hex-string) or [parse_base64](#parse_base64-string).

```typescript
from vex import Bytes

variable greeting: Bytes = Bytes(value = [104, 105])
```

Bytes may not be a text, so they do not go inside `"${...}"`: write them with [to_hex](#to_hex-bytes) or [to_base64](#to_base64-bytes), or read them as a text with [to_string](#to_string-bytes), which can fail. They cannot be the keys of a Map or the values of a Set yet.

The messages of a protocol mix numbers, texts and lengths in the same bytes. Here, a message starts with a letter, then says its length on 4 bytes, like those of PostgreSQL:

```typescript
from vex import ByteOrder
from vex import Bytes
from vex import Integer
from vex import IntegerFormat
from vex import Maybe

variable message: Bytes = Bytes(value = [82, 0, 0, 0, 8, 0, 0, 0, 0])

// Maybe.Some(value = 8)
variable length: Maybe<Integer> = message.integer_at(index = 1, format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)

// Maybe.Some, with the 4 bytes that follow
variable content: Maybe<Bytes> = message.slice(start = 5, length = 4)
```

- [from_integers (Bytes)](#from_integers-bytes)
- [length (Bytes)](#length-bytes)
- [is_empty (Bytes)](#is_empty-bytes)
- [get (Bytes)](#get-bytes)
- [integer_at (Bytes)](#integer_at-bytes)
- [slice (Bytes)](#slice-bytes)
- [position_of (Bytes)](#position_of-bytes)
- [append (Bytes)](#append-bytes)
- [xor (Bytes)](#xor-bytes)
- [equals (Bytes)](#equals-bytes)
- [to_integers (Bytes)](#to_integers-bytes)
- [to_hex (Bytes)](#to_hex-bytes)
- [to_base64 (Bytes)](#to_base64-bytes)
- [to_sha256 (Bytes)](#to_sha256-bytes)
- [to_hmac_sha256 (Bytes)](#to_hmac_sha256-bytes)
- [to_string (Bytes)](#to_string-bytes)

### from_integers (Bytes)

Makes bytes from numbers, called on the type itself. It fails with a `ConversionError` when a number is not from 0 to 255.

<!-- skip -->
```typescript
function Bytes.from_integers(integers: List<Integer>): Result<Bytes, ConversionError>
```

```typescript
from vex import Bytes
from vex import ConversionError
from vex import Result

// Result.Ok(value = Bytes(value = [104, 105]))
variable greeting: Result<Bytes, ConversionError> = Bytes.from_integers(integers = [104, 105])
```

[Back to Bytes](#bytes)

### length (Bytes)

Gives the number of bytes.

<!-- skip -->
```typescript
function (bytes: Bytes) length(): Integer
```

```typescript
from vex import Integer

// 8
variable length: Integer = "🇫🇷".to_bytes().length()
```

[Back to Bytes](#bytes)

### is_empty (Bytes)

Checks that there is no byte.

<!-- skip -->
```typescript
function (bytes: Bytes) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import Bytes

// Boolean.True
variable empty: Boolean = Bytes(value = []).is_empty()
```

[Back to Bytes](#bytes)

### get (Bytes)

Gives the byte at a position, counted from 0, or `Maybe.None` when there is none.

<!-- skip -->
```typescript
function (bytes: Bytes) get(index: Integer): Maybe<Integer>
```

```typescript
from vex import Bytes
from vex import Integer
from vex import Maybe

variable greeting: Bytes = Bytes(value = [104, 105])

// Maybe.Some(value = 105)
variable second: Maybe<Integer> = greeting.get(index = 1)
```

[Back to Bytes](#bytes)

### integer_at (Bytes)

Reads a number written on 2, 4 or 8 bytes, as an [IntegerFormat](#integerformat) and a [ByteOrder](#byteorder) say. `index` is the position of its first byte, counted from 0. It gives `Maybe.None` when its bytes are not all there. [get](#get-bytes) reads a single byte.

<!-- skip -->
```typescript
function (bytes: Bytes) integer_at(index: Integer, format: IntegerFormat, order: ByteOrder): Maybe<Integer>
```

```typescript
from vex import ByteOrder
from vex import Bytes
from vex import Integer
from vex import IntegerFormat
from vex import Maybe

variable message: Bytes = Bytes(value = [82, 0, 0, 0, 8])

// Maybe.Some(value = 8)
variable length: Maybe<Integer> = message.integer_at(index = 1, format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)

// Maybe.None: only 3 bytes are left
variable cut: Maybe<Integer> = message.integer_at(index = 2, format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)
```

[Back to Bytes](#bytes)

### slice (Bytes)

Gives a part: `length` bytes from the position `start`, counted from 0. It gives `Maybe.None` when they are not all there, never a shorter part, and when `start` or `length` is below 0. A `length` of 0 gives no bytes.

<!-- skip -->
```typescript
function (bytes: Bytes) slice(start: Integer, length: Integer): Maybe<Bytes>
```

```typescript
from vex import Bytes
from vex import Maybe

variable message: Bytes = Bytes(value = [82, 0, 0, 0, 8])

// Maybe.Some(value = Bytes(value = [0, 0, 0, 8]))
variable length: Maybe<Bytes> = message.slice(start = 1, length = 4)

// Maybe.None: there are 5 bytes
variable cut: Maybe<Bytes> = message.slice(start = 1, length = 5)
```

[Back to Bytes](#bytes)

### position_of (Bytes)

Finds one byte, or several in a row, from the position `start`. The position it gives is counted from the first byte of all, not from `start`. It gives `Maybe.None` when they are not found, and when `start` is below 0 or past the end. Empty bytes are found at `start`.

<!-- skip -->
```typescript
function (bytes: Bytes) position_of(value: Bytes, start: Integer): Maybe<Integer>
```

```typescript
from vex import Bytes
from vex import Integer
from vex import Maybe

// Two names, which end with a 0
variable names: Bytes = Bytes(value = [105, 100, 0, 97, 103, 101, 0])
variable zero: Bytes = Bytes(value = [0])

// Maybe.Some(value = 2)
variable first: Maybe<Integer> = names.position_of(value = zero, start = 0)

// Maybe.Some(value = 6)
variable second: Maybe<Integer> = names.position_of(value = zero, start = 3)
```

[Back to Bytes](#bytes)

### append (Bytes)

Gives new bytes: these ones, then the bytes of the value. When nothing else uses these ones, they grow in place, so bytes can be put together from many small parts.

<!-- skip -->
```typescript
function (bytes: Bytes) append(value: Bytes): Bytes
```

```typescript
from vex import Bytes

variable greeting: Bytes = Bytes(value = [104, 105])

// Bytes(value = [104, 105, 33])
variable shout: Bytes = greeting.append(value = Bytes(value = [33]))
```

[Back to Bytes](#bytes)

### xor (Bytes)

Combines each byte with the one at the same position in the value: a bit is 1 when only one of the two is. Doing it twice with the same value gives the first bytes again. Protocols use it to mask data or to prove a password. It fails with a `DifferentLengthsError` when the two do not have the same length.

<!-- skip -->
```typescript
function (bytes: Bytes) xor(value: Bytes): Result<Bytes, DifferentLengthsError>
```

```typescript
from vex import Bytes
from vex import DifferentLengthsError
from vex import Result

variable data: Bytes = Bytes(value = [1, 2])
variable mask: Bytes = Bytes(value = [255, 2])

// Result.Ok(value = Bytes(value = [254, 0]))
variable masked: Result<Bytes, DifferentLengthsError> = data.xor(value = mask)
```

> [!WARNING]
> `xor` alone does not encrypt anything safely.

[Back to Bytes](#bytes)

### equals (Bytes)

Checks that two values hold the same bytes, in the same order.

<!-- skip -->
```typescript
function (bytes: Bytes) equals(value: Bytes): Boolean
```

```typescript
from vex import Boolean
from vex import Bytes

variable greeting: Bytes = Bytes(value = [104, 105])

// Boolean.True
variable same: Boolean = greeting.equals(value = "hi".to_bytes())
```

It always reads the bytes to the end, even when the first one differs. So the time it takes does not help anyone to guess a secret, like the signature of [to_hmac_sha256](#to_hmac_sha256-bytes).

[Back to Bytes](#bytes)

### to_integers (Bytes)

Gives each byte as a number.

<!-- skip -->
```typescript
function (bytes: Bytes) to_integers(): List<Integer>
```

```typescript
from vex import Integer
from vex import List

// [104, 105]
variable numbers: List<Integer> = "hi".to_bytes().to_integers()
```

[Back to Bytes](#bytes)

### to_hex (Bytes)

Writes each byte as two hexadecimal digits, in lowercase. [parse_hex](#parse_hex-string) reads them.

<!-- skip -->
```typescript
function (bytes: Bytes) to_hex(): String
```

```typescript
from vex import Bytes
from vex import String

variable data: Bytes = Bytes(value = [0, 16, 255])

// "0010ff"
variable hex: String = data.to_hex()
```

[Back to Bytes](#bytes)

### to_base64 (Bytes)

Writes the bytes in base64, to put them where only a text goes, like a header, a JSON value or a URL. It takes 4 characters for 3 bytes, where [to_hex](#to_hex-bytes) takes 6. The [Base64Format](#base64format) says which form, and [parse_base64](#parse_base64-string) reads it. For a text, say how it becomes bytes first, with [to_bytes](#to_bytes-string).

<!-- skip -->
```typescript
function (bytes: Bytes) to_base64(format: Base64Format): String
```

```typescript
from vex import Base64Format
from vex import Bytes
from vex import String

variable data: Bytes = Bytes(value = [251, 255])

// "+/8="
variable standard: String = data.to_base64(format = Base64Format.Standard)

// "-_8"
variable url: String = data.to_base64(format = Base64Format.Url)
```

> [!WARNING]
> Base64 hides nothing: anyone can read it back. It does not protect a password.

[Back to Bytes](#bytes)

### to_sha256 (Bytes)

Gives the SHA-256 of the bytes: 32 bytes that stand for them. The same bytes always give the same 32, and nobody knows how to find other bytes that do. So it tells whether a file changed, or gives a name to a content. For a text, say how it becomes bytes first, with [to_bytes](#to_bytes-string).

<!-- skip -->
```typescript
function (bytes: Bytes) to_sha256(): Bytes
```

```typescript
from vex import String

// "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
variable digest: String = "abc".to_bytes().to_sha256().to_hex()
```

> [!WARNING]
> Do not store passwords this way. SHA-256 is made to be fast, so whoever gets the 32 bytes can try billions of passwords. A function made for passwords is planned: see the [Roadmap](README.md#roadmap).

[Back to Bytes](#bytes)

### to_hmac_sha256 (Bytes)

Signs the bytes with a secret key: it gives 32 bytes that only someone who knows the key can make. So they prove who sent a message, and that nobody changed it. This is an HMAC, made with [SHA-256](#to_sha256-bytes).

<!-- skip -->
```typescript
function (bytes: Bytes) to_hmac_sha256(key: Bytes): Bytes
```

```typescript
from vex import Bytes
from vex import String

variable message: Bytes = "what do ya want for nothing?".to_bytes()

// "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"
variable signature: String = message.to_hmac_sha256(key = "Jefe".to_bytes()).to_hex()
```

To check a message, sign it again with the same key, and compare the two signatures. Many services sign their webhooks this way:

```typescript
from vex import Boolean
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import Secret
from vex import String

type Webhook {
  key: Secret<Bytes>
  body: Bytes
  signature: String
}

function (webhook: Webhook) is_genuine(): Result<Boolean, ConversionError> {
  variable received: Bytes = try webhook.signature.parse_hex()

  return Result.Ok(value = webhook.body.to_hmac_sha256(key = webhook.key.reveal()).equals(value = received))
}
```

> [!WARNING]
> Compare the signatures as `Bytes`, like above, and not as texts. [equals on a String](#equals-string) stops at the first difference. Someone who measures the time it takes can guess a signature, symbol after symbol.

[Back to Bytes](#bytes)

### to_string (Bytes)

Reads the bytes as a text in UTF-8. It fails with a `ConversionError` when they are not valid UTF-8, or when one of them is 0, which no text holds.

<!-- skip -->
```typescript
function (bytes: Bytes) to_string(): Result<String, ConversionError>
```

```typescript
from vex import Bytes
from vex import ConversionError
from vex import Result
from vex import String

variable greeting: Bytes = Bytes(value = [104, 105])

// Result.Ok(value = "hi")
variable text: Result<String, ConversionError> = greeting.to_string()

// Result.Error(value = ConversionError), since 195 starts a symbol that is cut
variable broken: Result<String, ConversionError> = Bytes(value = [195]).to_string()
```

[Back to Bytes](#bytes)

[Back to Standard library](#standard-library)

## IntegerFormat

An [enumerable](README.md#enumerables) of the ways to write an Integer in [Bytes](#bytes), for [to_bytes](#to_bytes-integer) and [integer_at](#integer_at-bytes). A signed format holds numbers below 0 too.

| Format | Bytes | From | To |
|---|---|---|---|
| `IntegerFormat.Unsigned16` | 2 | 0 | 65,535 |
| `IntegerFormat.Signed16` | 2 | -32,768 | 32,767 |
| `IntegerFormat.Unsigned32` | 4 | 0 | 4,294,967,295 |
| `IntegerFormat.Signed32` | 4 | -2,147,483,648 | 2,147,483,647 |
| `IntegerFormat.Signed64` | 8 | the smallest Integer | the largest Integer |

There is no unsigned format on 8 bytes, since half of its numbers would not fit in an Integer.

[Back to Standard library](#standard-library)

## ByteOrder

An [enumerable](README.md#enumerables) of the orders in which the bytes of a number are written. The documentation of a protocol or of a file format says which one it uses. Vex never chooses one for you.

| Order | First byte | 258 on 2 bytes |
|---|---|---|
| `ByteOrder.BigEndian` | The one that counts most, as we write numbers. Most network protocols use it. | `1, 2` |
| `ByteOrder.LittleEndian` | The one that counts least. Many file formats use it, like ZIP and WAV. | `2, 1` |

[Back to Standard library](#standard-library)

## Base64Format

An [enumerable](README.md#enumerables) of the two forms of base64, for [to_base64](#to_base64-bytes) and [parse_base64](#parse_base64-string). Vex never chooses one for you: many texts are the same in both, so a wrong one can stay unseen for a long time.

| Form | Digits | At the end | Used by |
|---|---|---|---|
| `Base64Format.Standard` | Letters, numbers, `+` and `/` | `=`, until the length is a multiple of 4 | Emails, certificates and most headers |
| `Base64Format.Url` | Letters, numbers, `-` and `_` | Nothing: a text that ends with `=` is refused | URLs, and tokens like JWT |

[Back to Standard library](#standard-library)

## List

A list never changes: `append` gives a new list. Functions like `filter` and `map` take a [function](README.md#functions), which they call on each item, in order.

`map`, `filter`, `find`, `aggregate` and `each` also give the index of the item, counted from 0, to a function that has one more parameter. It always comes last, and a function that does not need it leaves it out.

```typescript
from vex import Integer
from vex import List
from vex import String

variable runners: List<String> = ["Ada", "Grace"]

// ["0: Ada", "1: Grace"]
variable lanes: List<String> = runners.map(with = function (runner: String, index: Integer): String {
  return "${index}: ${runner}"
})
```

Given an [async function](README.md#async-functions), these five are async too, so they are awaited. Each call starts once the one before it ended: to run them together, see [Tasks](README.md#tasks).

A list is written with its items, `["rust", "go"]`. An empty list is written with what it will hold, `List<String>()`, so its type is always in sight: `[]` does not compile. The same goes for an empty [Map](#map), `Map<String, Integer>()`, and an empty [Set](#set), `Set<String>()`.

- [length (List)](#length-list)
- [is_empty (List)](#is_empty-list)
- [get (List)](#get-list)
- [first (List)](#first-list)
- [last (List)](#last-list)
- [find (List)](#find-list)
- [append (List)](#append-list)
- [map (List)](#map-list)
- [filter (List)](#filter-list)
- [aggregate (List)](#aggregate-list)
- [each (List)](#each-list)
- [sum (List)](#sum-list)
- [join (List)](#join-list)
- [unique (List)](#unique-list)
- [to_map (List)](#to_map-list)
- [to_set (List)](#to_set-list)
- [equals (List)](#equals-list)

### length (List)

Gives the number of items.

<!-- skip -->
```typescript
function (list: List<T>) length(): Integer
```

```typescript
from vex import Integer
from vex import List
from vex import String

variable guests: List<String> = ["Ada", "Grace", "Alan"]

// 3
variable count: Integer = guests.length()
```

This does not look at the items, so it does not count as reading a list of [Results](README.md#errors-result).

[Back to List](#list)

### is_empty (List)

Gives `Boolean.True` when the list has no items.

<!-- skip -->
```typescript
function (list: List<T>) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import List
from vex import String

variable cart: List<String> = List<String>()

// Boolean.True
variable nothing_to_pay: Boolean = cart.is_empty()
```

This does not look at the items, so it does not count as reading a list of [Results](README.md#errors-result).

[Back to List](#list)

### get (List)

Gives the item at a position, counting from `0`. Since there may be no item there, it gives a [Maybe](#maybe).

<!-- skip -->
```typescript
function (list: List<T>) get(index: Integer): Maybe<T>
```

```typescript
from vex import List
from vex import Maybe
from vex import String

variable podium: List<String> = ["Ada", "Grace", "Alan"]

// Maybe.Some(value = "Grace")
variable second: Maybe<String> = podium.get(index = 1)
```

[Back to List](#list)

### first (List)

Gives the first item, if there is one.

<!-- skip -->
```typescript
function (list: List<T>) first(): Maybe<T>
```

```typescript
from vex import List
from vex import Maybe
from vex import String

variable queue: List<String> = ["Ada", "Grace"]

// Maybe.Some(value = "Ada")
variable next: Maybe<String> = queue.first()
```

[Back to List](#list)

### last (List)

Gives the last item, if there is one.

<!-- skip -->
```typescript
function (list: List<T>) last(): Maybe<T>
```

```typescript
from vex import List
from vex import Maybe
from vex import String

variable queue: List<String> = ["Ada", "Grace"]

// Maybe.Some(value = "Grace")
variable latest: Maybe<String> = queue.last()
```

[Back to List](#list)

### find (List)

Gives the first item for which the function gives `Boolean.True`, if there is one.

<!-- skip -->
```typescript
function (list: List<T>) find(with: function (item: T): Boolean): Maybe<T>
function (list: List<T>) find(with: function (item: T, index: Integer): Boolean): Maybe<T>
```

```typescript
from vex import Boolean
from vex import Integer
from vex import List
from vex import Maybe

variable scores: List<Integer> = [8, 14, 19]

// Maybe.Some(value = 14)
variable first_pass: Maybe<Integer> = scores.find(with = function (score: Integer): Boolean {
  return score.is_greater_than(value = 10)
})
```

[Back to List](#list)

### append (List)

Gives a new list, with one more item at the end.

<!-- skip -->
```typescript
function (list: List<T>) append(value: T): List<T>
```

```typescript
from vex import List
from vex import String

variable guests: List<String> = ["Ada", "Grace"]

// ["Ada", "Grace", "Alan"]
variable more_guests: List<String> = guests.append(value = "Alan")
```

A list never changes for the code that reads it, but when nothing uses the list anymore, its memory becomes the new list's, and only the item is added. So building a list of any size one item at a time is quick, in a loop written with [again](README.md#repeating) or in [aggregate](#aggregate-list). A list still used afterwards, or twice in the same expression, like in `scores.append(value = scores.length())`, is copied.

[Back to List](#list)

### map (List)

Gives a new list, made of what the function gives for each item.

<!-- skip -->
```typescript
function (list: List<T>) map(with: function (item: T): U): List<U>
function (list: List<T>) map(with: function (item: T, index: Integer): U): List<U>
```

```typescript
from vex import Integer
from vex import List
from vex import String

variable names: List<String> = ["Ada", "Grace"]

// [3, 5]
variable lengths: List<Integer> = names.map(with = function (name: String): Integer {
  return name.length()
})
```

[Back to List](#list)

### filter (List)

Gives a new list, with only the items for which the function gives `Boolean.True`.

<!-- skip -->
```typescript
function (list: List<T>) filter(with: function (item: T): Boolean): List<T>
function (list: List<T>) filter(with: function (item: T, index: Integer): Boolean): List<T>
```

```typescript
from vex import Boolean
from vex import Integer
from vex import List

variable scores: List<Integer> = [12, 18, 9]

// [12, 18]
variable passed: List<Integer> = scores.filter(with = function (score: Integer): Boolean {
  return score.is_greater_than(value = 10)
})
```

[Back to List](#list)

### aggregate (List)

Combines the items into one value. It starts from `start`, then calls the function with each item and the total so far, to get the next total.

<!-- skip -->
```typescript
function (list: List<T>) aggregate(start: U, with: function (item: T, total: U): U): U
function (list: List<T>) aggregate(start: U, with: function (item: T, total: U, index: Integer): U): U
```

```typescript
from vex import Integer
from vex import List
from vex import Result
from vex import String

variable words: List<String> = ["a", "cup", "of", "tea"]

// 9
variable letters: Integer = words.aggregate(start = 0, with = function (word: String, total: Integer): Integer {
  return match total.plus(value = word.length()) {
    Result.Ok(sum: Integer) -> sum
    Result.Error -> total
  }
})
```

When the function returns a Result, `aggregate` stops at the first error, and gives it back.

[Back to List](#list)

### each (List)

Does something for each item, like writing a line, and makes no value. It stops at the first error, and gives it back.

<!-- skip -->
```typescript
function (list: List<T>) each(with: function (item: T): Result<Nothing, E>): Result<Nothing, E>
function (list: List<T>) each(with: function (item: T, index: Integer): Result<Nothing, E>): Result<Nothing, E>
```

```typescript
from vex import List
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

variable guests: List<String> = ["Ada", "Grace"]

variable greeted: Result<Nothing, OutputError> = await guests.each(with = async function (guest: String): Result<Nothing, OutputError> {
  return await Output.log(message = "Hello ${guest}")
})
```

- The Result is read like any other, with `match` or `try`, so an error is never lost.
- The items after an error are left alone. To go on, handle the error inside the function, with a [match that stands alone](README.md#match-that-stands-alone), and return `Result.Ok`.
- The function gives a `Result<Nothing, E>`, where `E` is the error it can fail with. Any other value would be lost, so it does not compile: [map](#map-list) makes a list of such values, and [aggregate](#aggregate-list) makes one value of them.
- An empty list gives `Result.Ok`.

[Back to List](#list)

### sum (List)

Adds up a `List<Integer>`, a `List<Float>` or a `List<Decimal>`. The total can be too large, so it returns a Result.

<!-- skip -->
```typescript
function (list: List<Integer>) sum(): Result<Integer, OverflowError>
function (list: List<Float>) sum(): Result<Float, OverflowError>
function (list: List<Decimal>) sum(): Result<Decimal, OverflowError>
```

```typescript
from vex import Float
from vex import List
from vex import OverflowError
from vex import Result

variable prices: List<Float> = [2.5, 4.75]

// Result.Ok(value = 7.25)
variable total: Result<Float, OverflowError> = prices.sum()
```

[Back to List](#list)

### join (List)

Joins a `List<String>` into one text, with the separator between each item.

<!-- skip -->
```typescript
function (list: List<String>) join(separator: String): String
```

```typescript
from vex import List
from vex import String

variable ingredients: List<String> = ["flour", "eggs", "milk"]

// "flour, eggs, milk"
variable text: String = ingredients.join(separator = ", ")
```

[Back to List](#list)

### unique (List)

Gives the list without its repeats: each value once, where it first appears. The values are the ones a [Set](#set) can hold.

<!-- skip -->
```typescript
function (list: List<T>) unique(): List<T>
```

```typescript
from vex import List
from vex import String

// ["new", "sale"]
variable tags: List<String> = ["new", "sale", "new"].unique()
```

[Back to List](#list)

### to_map (List)

Makes a [Map](#map) from a list of entries, in one go. It fails with a `DuplicateKeyError` when two entries have the same key: Vex does not choose which value to keep. Entries that are exactly the same can be dropped first with [unique](#unique-list).

<!-- skip -->
```typescript
function (list: List<Entry<K, V>>) to_map(): Result<Map<K, V>, DuplicateKeyError>
```

```typescript
from vex import Entry
from vex import Integer
from vex import List
from vex import Map
from vex import Result
from vex import String

variable names: List<String> = ["Ada", "Grace", "Ada"]

// ["Ada": 3, "Grace": 5]: without unique(), "Ada" would be there twice, and to_map() would fail
variable lengths: Map<String, Integer> = match names.unique().map(with = function (name: String): Entry<String, Integer> {
  return Entry(key = name, value = name.length())
}).to_map() {
  Result.Ok(map: Map<String, Integer>) -> map
  Result.Error -> Map<String, Integer>()
}
```

[Back to List](#list)

### to_set (List)

Makes a [Set](#set) from the list, in order. It fails with a `DuplicateValueError` when a value is there twice: to drop the repeats on purpose, use [unique](#unique-list) first.

<!-- skip -->
```typescript
function (list: List<T>) to_set(): Result<Set<T>, DuplicateValueError>
```

```typescript
from vex import Result
from vex import Set
from vex import String

// "new" and "sale"
variable tags: Set<String> = match ["new", "sale", "new"].unique().to_set() {
  Result.Ok(set: Set<String>) -> set
  Result.Error -> Set<String>()
}
```

[Back to List](#list)

### equals (List)

Gives `Boolean.True` when both lists hold the same items, in the same order.

<!-- skip -->
```typescript
function (list: List<T>) equals(value: List<T>): Boolean
```

```typescript
from vex import Boolean
from vex import Integer
from vex import List

variable drawn: List<Integer> = [4, 8, 15]
variable played: List<Integer> = [4, 8, 15]

// Boolean.True
variable won: Boolean = drawn.equals(value = played)
```

[Back to List](#list)

[Back to Standard library](#standard-library)

## Map

A map gives a value for each key, like a price for each fruit. It is written between brackets, each key followed by its value:

```typescript
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]
```

- **Keys** are Integer, String, Symbol, Boolean, Decimal, or an [enumerable](README.md#enumerables) whose variants hold no values. `Decimal(value = 2.5)` and `Decimal(value = 2.50)` are the same key.
- **No key twice**: between brackets, keys are values written there, like `"apple"` or `3`, and the compiler refuses a key given twice. Keys known only when the program runs go through [to_map](#to_map-list), which gives a Result.
- **Order**: the entries stay in the order they were added.
- **Keys from outside are safe**: in a compiled program, nobody can choose keys that make a map slow, like in the JSON a client sends. A key is found by a hash (SipHash) with a secret, drawn at random once in each run of the program. The order of the entries never depends on it.
- **A map never changes**: `with` and `without` give a new map. `without` copies the map. `with` copies it only when it is still used afterwards, like [append](#append-list) does for a list, so a large map can be built one key at a time.
- **An empty map** is written with what it will hold: `Map<String, Integer>()`.
- **An entry** is a key with its value, given by [entries](#entries-map): `entry.key` and `entry.value`. It is written `Entry(key = "apple", value = 1.20)`. When its value is a [Result](README.md#errors-result) or a [Maybe](README.md#absent-values-maybe), reading the key is not enough, unless [find](#find-list) or [filter](#filter-list) chose the entry: their function has read the value.

- [length (Map)](#length-map)
- [is_empty (Map)](#is_empty-map)
- [get (Map)](#get-map)
- [has (Map)](#has-map)
- [with (Map)](#with-map)
- [without (Map)](#without-map)
- [keys (Map)](#keys-map)
- [values (Map)](#values-map)
- [entries (Map)](#entries-map)
- [equals (Map)](#equals-map)

### length (Map)

Gives how many entries it holds.

<!-- skip -->
```typescript
function (map: Map<K, V>) length(): Integer
```

```typescript
from vex import Decimal
from vex import Integer
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// 2
variable count: Integer = prices.length()
```

This does not look at the values, so it does not count as reading a map of [Results](README.md#errors-result).

[Back to Map](#map)

### is_empty (Map)

Gives `Boolean.True` when it holds no entry.

<!-- skip -->
```typescript
function (map: Map<K, V>) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// Boolean.False
variable empty: Boolean = prices.is_empty()
```

This does not look at the values, so it does not count as reading a map of [Results](README.md#errors-result).

[Back to Map](#map)

### get (Map)

Gives the value of a key, as a [Maybe](#maybe): `Maybe.None` when the map does not have the key.

<!-- skip -->
```typescript
function (map: Map<K, V>) get(key: K): Maybe<V>
```

```typescript
from vex import Decimal
from vex import Map
from vex import Maybe
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// Maybe.Some(value = Decimal(value = 1.20))
variable apple: Maybe<Decimal> = prices.get(key = "apple")

// Maybe.None
variable kiwi: Maybe<Decimal> = prices.get(key = "kiwi")
```

[Back to Map](#map)

### has (Map)

Gives `Boolean.True` when the map has the key.

<!-- skip -->
```typescript
function (map: Map<K, V>) has(key: K): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// Boolean.True
variable sells_pears: Boolean = prices.has(key = "pear")
```

This does not look at the values, so it does not count as reading a map of [Results](README.md#errors-result).

[Back to Map](#map)

### with (Map)

Gives a new map where the key has this value. A new key goes at the end; a key it already has keeps its place.

<!-- skip -->
```typescript
function (map: Map<K, V>) with(key: K, value: V): Map<K, V>
```

```typescript
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// apple at 1.20, pear at 1.90, then kiwi at 0.50
variable updated: Map<String, Decimal> = prices
  .with(key = "pear", value = Decimal(value = 1.90))
  .with(key = "kiwi", value = Decimal(value = 0.50))
```

[Back to Map](#map)

### without (Map)

Gives a new map without the key. A key it does not have changes nothing.

<!-- skip -->
```typescript
function (map: Map<K, V>) without(key: K): Map<K, V>
```

```typescript
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// pear at 2.10
variable no_apples: Map<String, Decimal> = prices.without(key = "apple")
```

[Back to Map](#map)

### keys (Map)

Gives its keys, in order.

<!-- skip -->
```typescript
function (map: Map<K, V>) keys(): List<K>
```

```typescript
from vex import Decimal
from vex import List
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// ["apple", "pear"]
variable fruits: List<String> = prices.keys()
```

This does not look at the values, so it does not count as reading a map of [Results](README.md#errors-result).

[Back to Map](#map)

### values (Map)

Gives its values, in the order of their keys.

<!-- skip -->
```typescript
function (map: Map<K, V>) values(): List<V>
```

```typescript
from vex import Decimal
from vex import List
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// [1.20, 2.10]
variable amounts: List<Decimal> = prices.values()
```

[Back to Map](#map)

### entries (Map)

Gives its entries, in order: each has a `key` and a `value`.

<!-- skip -->
```typescript
function (map: Map<K, V>) entries(): List<Entry<K, V>>
```

```typescript
from vex import Decimal
from vex import Entry
from vex import List
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

// ["apple at 1.20", "pear at 2.10"]
variable lines: List<String> = prices.entries().map(with = function (entry: Entry<String, Decimal>): String {
  return "${entry.key} at ${entry.value}"
})
```

[Back to Map](#map)

### equals (Map)

Gives `Boolean.True` when both maps have the same keys, each with an equal value. The order does not matter.

<!-- skip -->
```typescript
function (map: Map<K, V>) equals(value: Map<K, V>): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10)
]

variable same: Map<String, Decimal> = [
  "pear": Decimal(value = 2.1),
  "apple": Decimal(value = 1.2)
]

// Boolean.True
variable equal: Boolean = prices.equals(value = same)
```

[Back to Map](#map)

[Back to Standard library](#standard-library)

## Entry

A key of a [Map](#map) with its value, like `Entry(key = "apple", value = 1.20)`. [entries](#entries-map) gives those of a map, and [to_map](#to_map-list) makes a map from a list of them.

[Back to Standard library](#standard-library)

## Set

A set holds values without duplicates, like the tags of a product. It starts empty, with what it will hold, or is made from a list with [to_set](#to_set-list), which fails when a value is there twice:

```typescript
from vex import Result
from vex import Set
from vex import String

variable labels: Set<String> = Set<String>().with(value = "new")

// "new" and "sale": unique() drops the second "new", so to_set() cannot fail here
variable tags: Set<String> = match ["new", "sale", "new"].unique().to_set() {
  Result.Ok(set: Set<String>) -> set
  Result.Error -> Set<String>()
}
```

- **Values** are Integer, String, Symbol, Boolean, Decimal, or an [enumerable](README.md#enumerables) whose variants hold no values, like the keys of a [Map](#map). `Decimal(value = 2.5)` and `Decimal(value = 2.50)` are the same value.
- **Order**: the values stay in the order they were added.
- **A set never changes**: `with`, `without`, `union`, `intersection` and `difference` give a new set.
- **An empty set** is written with what it will hold: `Set<String>()`.
- **A value given twice** is never dropped without you saying so: `to_set()` gives a `DuplicateValueError`, and [unique](#unique-list) drops the repeats when that is what you want. `with` a value already there and `union` give each value once, as a set always holds it.

- [length (Set)](#length-set)
- [is_empty (Set)](#is_empty-set)
- [has (Set)](#has-set)
- [with (Set)](#with-set)
- [without (Set)](#without-set)
- [union (Set)](#union-set)
- [intersection (Set)](#intersection-set)
- [difference (Set)](#difference-set)
- [values (Set)](#values-set)
- [equals (Set)](#equals-set)

### length (Set)

Gives how many values it holds.

<!-- skip -->
```typescript
function (set: Set<T>) length(): Integer
```

```typescript
from vex import Integer
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// 2
variable count: Integer = tags.length()
```

[Back to Set](#set)

### is_empty (Set)

Gives `Boolean.True` when it holds no value.

<!-- skip -->
```typescript
function (set: Set<T>) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// Boolean.False
variable untagged: Boolean = tags.is_empty()
```

[Back to Set](#set)

### has (Set)

Gives `Boolean.True` when it holds the value.

<!-- skip -->
```typescript
function (set: Set<T>) has(value: T): Boolean
```

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// Boolean.True
variable on_sale: Boolean = tags.has(value = "sale")
```

[Back to Set](#set)

### with (Set)

Gives a new set that also holds the value, at the end. A value it already holds changes nothing.

<!-- skip -->
```typescript
function (set: Set<T>) with(value: T): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new", "sale", "gift"
variable more: Set<String> = tags.with(value = "gift")
```

[Back to Set](#set)

### without (Set)

Gives a new set without the value. A value it does not hold changes nothing.

<!-- skip -->
```typescript
function (set: Set<T>) without(value: T): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new"
variable fewer: Set<String> = tags.without(value = "sale")
```

[Back to Set](#set)

### union (Set)

Gives a new set with the values of both: its own, then the new ones of the other.

<!-- skip -->
```typescript
function (set: Set<T>) union(value: Set<T>): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new", "sale", "promo"
variable all: Set<String> = tags.union(value = Set<String>().with(value = "sale").with(value = "promo"))
```

[Back to Set](#set)

### intersection (Set)

Gives a new set with the values both hold, in its own order.

<!-- skip -->
```typescript
function (set: Set<T>) intersection(value: Set<T>): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "sale"
variable shared: Set<String> = tags.intersection(value = Set<String>().with(value = "sale").with(value = "promo"))
```

[Back to Set](#set)

### difference (Set)

Gives a new set with its values that the other does not hold.

<!-- skip -->
```typescript
function (set: Set<T>) difference(value: Set<T>): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new"
variable only_here: Set<String> = tags.difference(value = Set<String>().with(value = "sale").with(value = "promo"))
```

[Back to Set](#set)

### values (Set)

Gives its values, in order, as a [List](#list): to use `map`, `filter` and the other functions of a list.

<!-- skip -->
```typescript
function (set: Set<T>) values(): List<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// "new, sale"
variable shown: String = tags.values().join(separator = ", ")
```

[Back to Set](#set)

### equals (Set)

Gives `Boolean.True` when both sets hold the same values. The order does not matter.

<!-- skip -->
```typescript
function (set: Set<T>) equals(value: Set<T>): Boolean
```

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>().with(value = "new").with(value = "sale")

// Boolean.True
variable same: Boolean = tags.equals(value = Set<String>().with(value = "sale").with(value = "new"))
```

[Back to Set](#set)

[Back to Standard library](#standard-library)

## Maybe

A value that can be missing: `Maybe.Some` holds it, and `Maybe.None` says that there is none. A Maybe has no functions: you read it with [match](README.md#conditions). See [Absent values](README.md#absent-values-maybe).

[Back to Standard library](#standard-library)

## Result

What comes of something that can fail: `Result.Ok` holds the value, and `Result.Error` says why there is none. A Result has no functions: you read it with [match](README.md#conditions), or pass its error on with [try](README.md#error-bubbling-try). See [Errors](README.md#errors-result).

## Error

The [contract](README.md#contracts) of every error: a type that writes `implements Error` can be the error of a [Result](#result). See [Custom errors](README.md#custom-errors).

- [message (Error)](#message-error)

### message (Error)

Says what went wrong, in a sentence for whoever reads it.

<!-- skip -->
```typescript
message(): String
```

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

variable largest: Integer = 9223372036854775807

variable said: String = match largest.plus(value = 1) {
  Result.Ok -> "It fits."
  Result.Error(error: OverflowError) -> error.message()
}
```

[Back to Error](#error)

[Back to Standard library](#standard-library)

## Secret

A Secret holds a value that must not leak, of any type: `Secret(value = password)`. Make one as soon as the value is there, so the rest of the program only sees the Secret.

```typescript
from vex import Secret
from vex import String

variable key: Secret<String> = Secret(value = "blue-falcon-42")
```

- **`reveal()` is the only way to read it.** A Secret has no field, no text and no [JSON](#json) form. A type with a Secret in a field has no JSON form either, to write it or to read it.
- **A failed test does not show it**: `Assert.equal` compares what two Secrets hold, and writes `Secret(value = ...)` in its message.
- **It goes where any value goes**: a field, a list, a task or a channel. It cannot be the key of a Map or a value of a Set.
- **Its memory is filled with zeros after its last use**, in a compiled program. Freed memory keeps its content for a while otherwise, and can end in the file that a crash leaves.

> [!WARNING]
> A Secret protects from accidents, and only the value it holds:
>
> - a secret written in the code is in the file of the program, and in your repository;
> - what the program makes from a revealed value is an ordinary value, like `"${name}:${password}"`. Put it in a Secret too: `Secret(value = "${name}:${password}")`;
> - so is what the secret was taken from, like the text of a whole file when the secret is one of its lines;
> - with [`vexc --run`](README.md#run-a-program) and in the playground, the memory is not filled with zeros.

- [reveal (Secret)](#reveal-secret)
- [equals (Secret)](#equals-secret)

### reveal (Secret)

Gives the value that the Secret holds.

<!-- skip -->
```typescript
function (secret: Secret<T>) reveal(): T
```

```typescript
from vex import Secret
from vex import String

variable key: Secret<String> = Secret(value = "blue-falcon-42")

// "blue-falcon-42"
variable revealed: String = key.reveal()
```

[Back to Secret](#secret)

### equals (Secret)

Gives `Boolean.True` when both Secrets hold the same value, with no need to reveal them.

<!-- skip -->
```typescript
function (secret: Secret<T>) equals(value: Secret<T>): Boolean
```

```typescript
from vex import Boolean
from vex import Secret
from vex import String

variable key: Secret<String> = Secret(value = "blue-falcon-42")

// Boolean.False
variable accepted: Boolean = key.equals(value = Secret(value = "blue-falcon-43"))
```

It always reads both values to the end, even when they already differ. So the time it takes does not help anyone to guess the secret, symbol after symbol. This time can still tell the length of a text, how many items a list has, and which type of a [union](README.md#unions) it is.

A Secret holding a `Map` or a `Set` cannot be compared: the time to look for a key would tell which ones are there.

[Back to Secret](#secret)

## Random

Random values come from the system's secure source, the one used for passwords and keys: there is no seed to guess, and every value is as likely as the others. Each call gives a new value, so none is known while compiling.

```typescript
from vex import Integer
from vex import Random
from vex import Result

variable dice: Integer = match Random.integer(minimum = 1, maximum = 6) {
  Result.Ok(face: Integer) -> face
  Result.Error -> 1
}
```

- **A range holds both its ends**: from `1` to `6` gives each face of a die.
- **A range with no value is an error**, an `EmptyRangeError`: a backwards range is never swapped silently, and the bounds of a Decimal are never rounded. That is why `integer` and `decimal` give a Result.
- **No `await`**: drawing a value does not wait for the outside world.

- [integer (Random)](#integer-random)
- [decimal (Random)](#decimal-random)
- [boolean (Random)](#boolean-random)
- [bytes (Random)](#bytes-random)
- [pick (Random)](#pick-random)
- [shuffle (Random)](#shuffle-random)

### integer (Random)

Gives an Integer from `minimum` to `maximum`, both included. It fails with an `EmptyRangeError` when `minimum` is above `maximum`.

<!-- skip -->
```typescript
function Random.integer(minimum: Integer, maximum: Integer): Result<Integer, EmptyRangeError>
```

```typescript
from vex import EmptyRangeError
from vex import Integer
from vex import Random
from vex import Result

// 1, 2, 3, 4, 5 or 6
variable dice: Result<Integer, EmptyRangeError> = Random.integer(minimum = 1, maximum = 6)
```

[Back to Random](#random)

### decimal (Random)

Gives a Decimal with `scale` digits after the dot, from 0 to 18, from `minimum` to `maximum`, both included: with `scale = 2`, from `0` to `10` gives cents. The bounds are never rounded, so the value always lies between them: from `0.005` to `0.019` with `scale = 2` can only give `0.01`.

It fails with a `RandomDecimalError`: an `EmptyRangeError` when no value with that many digits lies between the bounds, like from `0.011` to `0.019` with `scale = 2`, or an `OverflowError` when `scale` is not from 0 to 18, or a value that large does not fit a Decimal with that many digits.

<!-- skip -->
```typescript
function Random.decimal(minimum: Decimal, maximum: Decimal, scale: Integer): Result<Decimal, RandomDecimalError>
```

```typescript
from vex import Decimal
from vex import Random
from vex import RandomDecimalError
from vex import Result

// 0.00, 0.01, ... or 10.00
variable price: Result<Decimal, RandomDecimalError> = Random.decimal(minimum = Decimal(value = 0), maximum = Decimal(value = 10), scale = 2)
```

[Back to Random](#random)

### boolean (Random)

Gives `Boolean.True` or `Boolean.False`, each half of the time.

<!-- skip -->
```typescript
function Random.boolean(): Boolean
```

```typescript
from vex import Boolean
from vex import Random

// Boolean.True or Boolean.False
variable heads: Boolean = Random.boolean()
```

[Back to Random](#random)

### bytes (Random)

Gives `length` random [bytes](#bytes), for tokens and keys. It fails with a `NegativeLengthError` when `length` is below 0. A `length` larger than the machine's memory stops the program with `vex: out of memory`: see [Where values live](README.md#where-values-live).

<!-- skip -->
```typescript
function Random.bytes(length: Integer): Result<Bytes, NegativeLengthError>
```

```typescript
from vex import Bytes
from vex import Random
from vex import Result
from vex import String

// 64 hexadecimal digits, like "9f86d081884c7d65..."
variable token: String = match Random.bytes(length = 32) {
  Result.Ok(key: Bytes) -> key.to_hex()
  Result.Error -> ""
}
```

[Back to Random](#random)

### pick (Random)

Gives one item of the list, each as likely, or `Maybe.None` when the list is empty, like [first](#first-list).

<!-- skip -->
```typescript
function Random.pick(list: List<T>): Maybe<T>
```

```typescript
from vex import Maybe
from vex import Random
from vex import String

// Maybe.Some(value = "Ada"), Maybe.Some(value = "Grace") or Maybe.Some(value = "Linus")
variable winner: Maybe<String> = Random.pick(list = ["Ada", "Grace", "Linus"])
```

[Back to Random](#random)

### shuffle (Random)

Gives the same items in a random order, every order as likely.

<!-- skip -->
```typescript
function Random.shuffle(list: List<T>): List<T>
```

```typescript
from vex import List
from vex import Random
from vex import String

// ["Grace", "Linus", "Ada"], or any other order
variable order: List<String> = Random.shuffle(list = ["Ada", "Grace", "Linus"])
```

[Back to Random](#random)

## Duration

A Duration is a length of time, like the pause between two tries: a number, `value`, of a [DurationUnit](#durationunit), `unit`. It is never negative, and holds up to about 292,000 years.

Like a type that [checks its values](README.md#check-at-instantiation-new), a Duration written in the code is checked while compiling, so it gives the Duration directly: `Duration(value = -5, unit = DurationUnit.Seconds)` does not compile. One whose number or unit is known only while the program runs gives a [Result](#result), with a `DurationError`: a `NegativeDurationError` below 0, or an `OverflowError` for a length too long.

<!-- skip -->
```typescript
type Duration {
  value: Integer
  unit: DurationUnit
}
```

```typescript
from vex import Duration
from vex import DurationError
from vex import DurationUnit
from vex import Integer
from vex import Result

variable pause: Duration = Duration(value = 10, unit = DurationUnit.Seconds)

// Known only while the program runs: the result can be an error.
variable minutes: Integer = 5
variable timeout: Result<Duration, DurationError> = Duration(value = minutes, unit = DurationUnit.Minutes)

// 10
variable seconds: Integer = pause.value
```

- **Compared like numbers**: with [equals](#equals-duration), [is_less_than](#is_less_than-duration) and [is_greater_than](#is_greater_than-duration), whatever their units: `Duration(value = 1, unit = DurationUnit.Minutes)` equals `Duration(value = 60, unit = DurationUnit.Seconds)`.
- **Added and taken away**: with [plus](#plus-duration) and [minus](#minus-duration), in the smaller of the two units, so nothing is lost.
- **Inside `"${...}"`**: `1 min 30 s`, as [to_string](#to_string-duration) writes it.
- **No limit**: [Duration.forever()](#forever-duration) is the longest one.
- **No unit for days**: on the day the clocks change, a day has 23 or 25 hours. Days, weeks, months and years are a [Period](#period).

- [forever (Duration)](#forever-duration)
- [to_microseconds (Duration)](#to_microseconds-duration)
- [equals (Duration)](#equals-duration)
- [is_less_than (Duration)](#is_less_than-duration)
- [is_greater_than (Duration)](#is_greater_than-duration)
- [plus (Duration)](#plus-duration)
- [minus (Duration)](#minus-duration)
- [to_string (Duration)](#to_string-duration)

### forever (Duration)

Gives the longest duration there is, about 292,000 years. As a limit, it means that there is none: a `within` that waits forever then shows in the code.

<!-- skip -->
```typescript
function Duration.forever(): Duration
```

```typescript
from vex import Channel
from vex import Duration
from vex import Integer
from vex import Result
from vex import String
from vex import TimeoutError

type Room {
  name: String
}

// Waits for people as long as the program runs.
async function (room: Room) next(inbox: Channel<Integer>): Result<Integer, TimeoutError> {
  return await inbox.receive(within = Duration.forever())
}
```

[Back to Duration](#duration)

### to_microseconds (Duration)

Gives the number of microseconds, the smallest unit, so nothing is ever dropped.

<!-- skip -->
```typescript
function (duration: Duration) to_microseconds(): Integer
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer

// 90000000
variable microseconds: Integer = Duration(value = 90, unit = DurationUnit.Seconds).to_microseconds()
```

[Back to Duration](#duration)

### equals (Duration)

Tells whether two durations are as long.

<!-- skip -->
```typescript
function (duration: Duration) equals(value: Duration): Boolean
```

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit

// Boolean.True
variable same: Boolean = Duration(value = 1, unit = DurationUnit.Hours).equals(value = Duration(value = 60, unit = DurationUnit.Minutes))
```

[Back to Duration](#duration)

### is_less_than (Duration)

Tells whether the duration is shorter than `value`.

<!-- skip -->
```typescript
function (duration: Duration) is_less_than(value: Duration): Boolean
```

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit

// Boolean.True
variable quick: Boolean = Duration(value = 800, unit = DurationUnit.Milliseconds).is_less_than(value = Duration(value = 1, unit = DurationUnit.Seconds))
```

[Back to Duration](#duration)

### is_greater_than (Duration)

Tells whether the duration is longer than `value`.

<!-- skip -->
```typescript
function (duration: Duration) is_greater_than(value: Duration): Boolean
```

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit

// Boolean.False
variable slow: Boolean = Duration(value = 2, unit = DurationUnit.Seconds).is_greater_than(value = Duration(value = 1, unit = DurationUnit.Minutes))
```

[Back to Duration](#duration)

### plus (Duration)

Adds a duration. The result has the smaller of the two units, so nothing is lost. It fails with an `OverflowError` over 292,000 years.

<!-- skip -->
```typescript
function (duration: Duration) plus(value: Duration): Result<Duration, OverflowError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import OverflowError
from vex import Result

variable meeting: Duration = Duration(value = 1, unit = DurationUnit.Hours)

// Result.Ok(value = Duration(value = 90, unit = DurationUnit.Minutes))
variable longer: Result<Duration, OverflowError> = meeting.plus(value = Duration(value = 30, unit = DurationUnit.Minutes))
```

> [!TIP]
> To double a duration, add it to itself: `pause.plus(value = pause)`.

[Back to Duration](#duration)

### minus (Duration)

Takes a duration away. The result has the smaller of the two units, so nothing is lost. A duration is never negative: it fails with a `NegativeDurationError` when `value` is longer.

<!-- skip -->
```typescript
function (duration: Duration) minus(value: Duration): Result<Duration, NegativeDurationError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import NegativeDurationError
from vex import Result

variable limit: Duration = Duration(value = 2, unit = DurationUnit.Seconds)

// Result.Ok(value = Duration(value = 1750, unit = DurationUnit.Milliseconds))
variable left: Result<Duration, NegativeDurationError> = limit.minus(value = Duration(value = 250, unit = DurationUnit.Milliseconds))
```

[Back to Duration](#duration)

### to_string (Duration)

Gives the duration as people read it: `250 ms`, `1 min 30 s`, `2 h 0 min 5 s`. It goes from the largest unit there is to the smallest, and nothing is rounded. A duration of 0 is `0 s`. Inside `"${...}"`, it is called for you.

The text tells the length, and not how it was written: `Duration(value = 90, unit = DurationUnit.Seconds)` gives `1 min 30 s`. For a number of one unit, use [to_microseconds](#to_microseconds-duration).

<!-- skip -->
```typescript
function (duration: Duration) to_string(): String
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import String

// "1 s 500 ms"
variable text: String = Duration(value = 1500, unit = DurationUnit.Milliseconds).to_string()
```

[Back to Duration](#duration)

[Back to Standard library](#standard-library)

## DurationUnit

An enumerable of the units of a [Duration](#duration): `DurationUnit.Microseconds`, `Milliseconds`, `Seconds`, `Minutes` and `Hours`.

[Back to Standard library](#standard-library)

## Clock

Clock gives the program the time. [now](#now-clock) says what time it is. [stopwatch](#stopwatch-clock) measures how long something takes. [sleep](#sleep-clock) pauses the task that calls it for a [Duration](#duration), and the other tasks go on meanwhile, so the program never blocks.

```typescript
platform console

from vex import Boolean
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result

async function (seconds: Integer) countdown(): Result<Nothing, OutputError> {
  try await Output.log(message = "${seconds}")
  await Clock.sleep(duration = Duration(value = 1, unit = DurationUnit.Seconds))

  return match seconds.minus(value = 1) {
    Result.Ok(next: Integer) -> match next.is_greater_than(value = 0) {
      Boolean.True -> {
        return again await next.countdown()
      }
      Boolean.False -> await Output.log(message = "liftoff")
    }
    Result.Error -> Result.Ok
  }
}

return match await 3.countdown() {
  Result.Ok -> 0
  Result.Error -> 1
}
```

A task sleeping 500 milliseconds goes on after 500 milliseconds or a little more, never sooner, once the tasks running then have waited, or given the others [a turn](README.md#tasks).

Clock's functions cannot fail, so none of them gives a Result or needs `try`.

> [!NOTE]
> A sleep of **0** waits for nothing, but still lets the other tasks go first.

> [!NOTE]
> In the playground, the page stays responsive while a program sleeps, and Stop ends it.

- [now (Clock)](#now-clock)
- [sleep (Clock)](#sleep-clock)
- [stopwatch (Clock)](#stopwatch-clock)

### now (Clock)

Gives the [Instant](#instant) the clock of the computer shows, in microseconds. This clock can be corrected at any time, even backwards: two calls can give the same instant, or an earlier one. Like [Random](#random), it changes at each run, so a `new` checked while compiling cannot use it.

To measure how long something takes, use a [stopwatch](#stopwatch-clock) instead: it does not follow this clock, so a correction changes nothing.

<!-- skip -->
```typescript
function Clock.now(): Instant
```

```typescript
from vex import Clock
from vex import Instant
from vex import String

variable now: Instant = Clock.now()

// Like 2026-12-28T09:30:00.123456Z
variable text: String = now.to_string()
```

[Back to Clock](#clock)

### sleep (Clock)

Waits for `duration`, while the other tasks go on.

<!-- skip -->
```typescript
async function Clock.sleep(duration: Duration): Nothing
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit

await Clock.sleep(duration = Duration(value = 250, unit = DurationUnit.Milliseconds))
```

[Back to Clock](#clock)

### stopwatch (Clock)

Starts a [Stopwatch](#stopwatch), which tells how long ago it started. Like [now](#now-clock), it changes at each run, so a `new` checked while compiling cannot use it.

<!-- skip -->
```typescript
function Clock.stopwatch(): Stopwatch
```

```typescript
from vex import Clock
from vex import Stopwatch

variable stopwatch: Stopwatch = Clock.stopwatch()
```

[Back to Clock](#clock)

[Back to Standard library](#standard-library)

## Stopwatch

A Stopwatch measures how long something takes. [Clock.stopwatch](#stopwatch-clock) makes one, already started, and [elapsed](#elapsed-stopwatch) reads it.

A Stopwatch never goes back, as it does not follow the clock of the computer, which can be corrected at any time, even backwards. So it is right where two calls to [Clock.now](#now-clock) can be wrong.

Each call to `stopwatch.elapsed()` gives the time since the stopwatch started.

> [!NOTE]
> A Stopwatch cannot be compared, has no text and no JSON form: its `elapsed()` has a text.

> [!WARNING]
> While the computer is **suspended**, a stopwatch goes on with macOS, and not with Linux.

- [elapsed (Stopwatch)](#elapsed-stopwatch)

### elapsed (Stopwatch)

Gives the [Duration](#duration) since the stopwatch started, in microseconds.

<!-- skip -->
```typescript
function (stopwatch: Stopwatch) elapsed(): Duration
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Stopwatch

variable stopwatch: Stopwatch = Clock.stopwatch()

await Clock.sleep(duration = Duration(value = 20, unit = DurationUnit.Milliseconds))

// At least 20 milliseconds
variable took: Duration = stopwatch.elapsed()
```

[Back to Stopwatch](#stopwatch)

[Back to Standard library](#standard-library)

## Instant

An Instant is a point in time, the same everywhere. [Clock.now](#now-clock) gives one, a text too with [to_instant](#to_instant-string), and so does a [DateTime](#datetime) with its timezone. It goes from 0001-01-02 to 9999-12-30, one day less than a [Date](#date) at each end, so what it shows is a date in every timezone. See [Dates and times](README.md#dates-and-times).

- [to_date_time (Instant)](#to_date_time-instant)
- [plus (Instant)](#plus-instant)
- [minus (Instant)](#minus-instant)
- [duration_since (Instant)](#duration_since-instant)
- [is_before (Instant)](#is_before-instant)
- [is_after (Instant)](#is_after-instant)
- [equals (Instant)](#equals-instant)
- [to_string (Instant)](#to_string-instant)
- [to_instant (String)](#to_instant-string)

### to_date_time (Instant)

Gives what a calendar and a clock show in a [Timezone](#timezone), at this instant.

<!-- skip -->
```typescript
function (instant: Instant) to_date_time(timezone: Timezone): DateTime
```

```typescript
from vex import Clock
from vex import DateTime
from vex import Timezone

// What clocks show in New York now
variable shown: DateTime = Clock.now().to_date_time(timezone = Timezone.AmericaNewYork)
```

[Back to Instant](#instant)

### plus (Instant)

Gives the instant a [Duration](#duration) later. It fails with an `OverflowError` after the year 9999.

<!-- skip -->
```typescript
function (instant: Instant) plus(value: Duration): Result<Instant, OverflowError>
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Instant
from vex import OverflowError
from vex import Result

// In half an hour
variable session_end: Result<Instant, OverflowError> = Clock.now().plus(value = Duration(value = 30, unit = DurationUnit.Minutes))
```

[Back to Instant](#instant)

### minus (Instant)

Gives the instant a [Duration](#duration) earlier. It fails with an `OverflowError` before the year 1.

<!-- skip -->
```typescript
function (instant: Instant) minus(value: Duration): Result<Instant, OverflowError>
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Instant
from vex import OverflowError
from vex import Result

// An hour ago
variable start: Result<Instant, OverflowError> = Clock.now().minus(value = Duration(value = 1, unit = DurationUnit.Hours))
```

[Back to Instant](#instant)

### duration_since (Instant)

Gives the [Duration](#duration) from `value` to this instant, in microseconds. It fails with a `NegativeDurationError` when `value` is later. To measure how long something takes, use a [Stopwatch](#stopwatch), which a correction of the clock does not change.

<!-- skip -->
```typescript
function (instant: Instant) duration_since(value: Instant): Result<Duration, NegativeDurationError>
```

```typescript
from vex import Clock
from vex import Duration
from vex import DurationUnit
from vex import Instant
from vex import NegativeDurationError
from vex import Result

variable start: Instant = Clock.now()

await Clock.sleep(duration = Duration(value = 20, unit = DurationUnit.Milliseconds))

// A little more than 20 milliseconds, unless the clock was corrected meanwhile
variable elapsed: Result<Duration, NegativeDurationError> = Clock.now().duration_since(value = start)
```

[Back to Instant](#instant)

### is_before (Instant)

Tells whether the instant is earlier than `value`.

<!-- skip -->
```typescript
function (instant: Instant) is_before(value: Instant): Boolean
```

```typescript
from vex import Boolean
from vex import Clock
from vex import Instant

type Session {
  end: Instant
}

function (session: Session) is_open(): Boolean {
  return Clock.now().is_before(value = session.end)
}
```

[Back to Instant](#instant)

### is_after (Instant)

Tells whether the instant is later than `value`.

<!-- skip -->
```typescript
function (instant: Instant) is_after(value: Instant): Boolean
```

```typescript
from vex import Boolean
from vex import Clock
from vex import Instant

type Session {
  end: Instant
}

function (session: Session) is_over(): Boolean {
  return Clock.now().is_after(value = session.end)
}
```

[Back to Instant](#instant)

### equals (Instant)

Tells whether both are the same instant.

<!-- skip -->
```typescript
function (instant: Instant) equals(value: Instant): Boolean
```

```typescript
from vex import Boolean
from vex import Clock
from vex import Instant

variable now: Instant = Clock.now()

// Boolean.True
variable same: Boolean = now.equals(value = now)
```

[Back to Instant](#instant)

### to_string (Instant)

Gives the ISO 8601 text, with a `Z`: it is the time of UTC. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (instant: Instant) to_string(): String
```

```typescript
from vex import Clock
from vex import String

// Like 2026-12-28T09:30:00.123456Z
variable text: String = Clock.now().to_string()
```

[Back to Instant](#instant)

### to_instant (String)

Reads an ISO 8601 text that ends with `Z`, or says how far it is from UTC, like `+01:00`. With neither, it is a `ConversionError`: it could be anywhere.

<!-- skip -->
```typescript
function (text: String) to_instant(): Result<Instant, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Instant
from vex import Result
from vex import String

// Both are the same instant.
variable utc: Instant = "2026-12-28T09:30:00Z".to_instant()
variable paris: Instant = "2026-12-28T10:30:00+01:00".to_instant()

// Result.Error(value = ConversionError())
variable typed: String = "2026-12-28T09:30:00"
variable nowhere: Result<Instant, ConversionError> = typed.to_instant()
```

[Back to Instant](#instant)

[Back to Standard library](#standard-library)

## DateTime

A DateTime is a [Date](#date) and a [Time](#time), with no timezone: what a calendar and a clock show in one place. It is not a point in time until [to_instant](#to_instant-datetime) says where.

<!-- skip -->
```typescript
type DateTime {
  date: Date
  time: Time
}
```

```typescript
from vex import Date
from vex import DateTime
from vex import Integer
from vex import Month
from vex import Time

variable appointment: DateTime = DateTime(
  date = Date(year = 2026, month = Month.December, day = 28),
  time = Time(hour = 9, minute = 30, second = 0)
)

// 9
variable hour: Integer = appointment.time.hour
```

It has no `is_before`: on the night when 2:30 comes twice, it could be wrong. Compare the instants.


- [to_instant (DateTime)](#to_instant-datetime)
- [to_string (DateTime)](#to_string-datetime)
- [to_date_time (String)](#to_date_time-string)

### to_instant (DateTime)

Gives the [Instant](#instant) when clocks show this in a [Timezone](#timezone). It fails with a `LocalTimeError` when they never do, or do it twice: see [When the clocks change](README.md#when-the-clocks-change).

<!-- skip -->
```typescript
function (date_time: DateTime) to_instant(timezone: Timezone): Result<Instant, LocalTimeError>
```

```typescript
from vex import Date
from vex import DateTime
from vex import Instant
from vex import LocalTimeError
from vex import Month
from vex import Result
from vex import Time
from vex import Timezone

variable noon: DateTime = DateTime(
  date = Date(year = 2026, month = Month.July, day = 14),
  time = Time(hour = 12, minute = 0, second = 0)
)

// 2026-07-14T10:00:00Z
variable in_paris: Result<Instant, LocalTimeError> = noon.to_instant(timezone = Timezone.EuropeParis)
```

[Back to DateTime](#datetime)

### to_string (DateTime)

Gives the ISO 8601 text. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (date_time: DateTime) to_string(): String
```

```typescript
from vex import Clock
from vex import String
from vex import Timezone

// Like 2026-12-28T10:30:00.123456
variable text: String = Clock.now().to_date_time(timezone = Timezone.EuropeParis).to_string()
```

[Back to DateTime](#datetime)

### to_date_time (String)

Reads an ISO 8601 text with no timezone. Any other text is a `ConversionError`, also one that ends with `Z`: it is an [Instant](#instant).

<!-- skip -->
```typescript
function (text: String) to_date_time(): Result<DateTime, ConversionError>
```

```typescript
from vex import ConversionError
from vex import DateTime
from vex import Result
from vex import String

variable appointment: DateTime = "2026-12-28T09:30:00".to_date_time()

// Result.Error(value = ConversionError())
variable typed: String = "2026-12-28 09:30"
variable other: Result<DateTime, ConversionError> = typed.to_date_time()
```

[Back to DateTime](#datetime)

[Back to Standard library](#standard-library)

## Date

A Date is a day of the calendar, with no hour and no timezone. The year goes from 1 to 9999, the month is a [Month](#month), and the day is a number.

Like a type that [checks its values](README.md#check-at-instantiation-new), a Date written in the code is checked while compiling, so it gives the Date directly: 30 February does not compile. One with a number known only while the program runs gives a [Result](#result), with an `InvalidDateError`.

<!-- skip -->
```typescript
type Date {
  year: Integer
  month: Month
  day: Integer
}
```

```typescript
from vex import Date
from vex import Integer
from vex import InvalidDateError
from vex import Month
from vex import Result

variable release: Date = Date(year = 2026, month = Month.December, day = 28)

// Known only while the program runs: the result can be an error.
variable year: Integer = 2027
variable leap_day: Result<Date, InvalidDateError> = Date(year = year, month = Month.February, day = 29)

// 28
variable day: Integer = release.day
```

Dates are compared with `equals`, [is_before](#is_before-date) and [is_after](#is_after-date).


- [weekday (Date)](#weekday-date)
- [plus (Date)](#plus-date)
- [minus (Date)](#minus-date)
- [is_before (Date)](#is_before-date)
- [is_after (Date)](#is_after-date)
- [to_string (Date)](#to_string-date)
- [to_date (String)](#to_date-string)

### weekday (Date)

Gives the day of the week.

<!-- skip -->
```typescript
function (date: Date) weekday(): Weekday
```

```typescript
from vex import Date
from vex import Month
from vex import Weekday

// Weekday.Monday
variable weekday: Weekday = Date(year = 2026, month = Month.December, day = 28).weekday()
```

[Back to Date](#date)

### plus (Date)

Gives the date a [Period](#period) later. It fails with a `PeriodError`: a `MissingDayError` when the month has no such day, or an `OverflowError` after the year 9999. See [Days, months and years](README.md#days-months-and-years).

<!-- skip -->
```typescript
function (date: Date) plus(value: Period): Result<Date, PeriodError>
```

```typescript
from vex import Date
from vex import Month
from vex import Period
from vex import PeriodError
from vex import PeriodUnit
from vex import Result

variable sent: Date = Date(year = 2026, month = Month.December, day = 28)

// 2027-01-11
variable due: Result<Date, PeriodError> = sent.plus(value = Period(value = 2, unit = PeriodUnit.Weeks))
```

[Back to Date](#date)

### minus (Date)

Gives the date a [Period](#period) earlier. It fails like [plus](#plus-date), with an `OverflowError` before the year 1.

<!-- skip -->
```typescript
function (date: Date) minus(value: Period): Result<Date, PeriodError>
```

```typescript
from vex import Date
from vex import Month
from vex import Period
from vex import PeriodError
from vex import PeriodUnit
from vex import Result

variable due: Date = Date(year = 2027, month = Month.January, day = 1)

// 2026-12-31
variable day_before: Result<Date, PeriodError> = due.minus(value = Period(value = 1, unit = PeriodUnit.Days))
```

[Back to Date](#date)

### is_before (Date)

Tells whether the date is earlier than `value`.

<!-- skip -->
```typescript
function (date: Date) is_before(value: Date): Boolean
```

```typescript
from vex import Boolean
from vex import Date
from vex import Month

variable release: Date = Date(year = 2026, month = Month.December, day = 28)

// Boolean.True
variable is_old: Boolean = release.is_before(value = Date(year = 2027, month = Month.January, day = 1))
```

[Back to Date](#date)

### is_after (Date)

Tells whether the date is later than `value`.

<!-- skip -->
```typescript
function (date: Date) is_after(value: Date): Boolean
```

```typescript
from vex import Boolean
from vex import Date
from vex import Month

variable release: Date = Date(year = 2026, month = Month.December, day = 28)

// Boolean.False
variable is_recent: Boolean = release.is_after(value = Date(year = 2027, month = Month.January, day = 1))
```

[Back to Date](#date)

### to_string (Date)

Gives the ISO 8601 text. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (date: Date) to_string(): String
```

```typescript
from vex import Date
from vex import Month
from vex import String

// 2026-12-28
variable text: String = Date(year = 2026, month = Month.December, day = 28).to_string()
```

[Back to Date](#date)

### to_date (String)

Reads an ISO 8601 text: four digits for the year, two for the month and the day. Any other text is a `ConversionError`, and so is a date that does not exist.

<!-- skip -->
```typescript
function (text: String) to_date(): Result<Date, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Date
from vex import Result
from vex import String

variable birthday: Date = "1990-02-28".to_date()

// Result.Error(value = ConversionError())
variable typed: String = "1990-02-30"
variable missing: Result<Date, ConversionError> = typed.to_date()
```

[Back to Date](#date)

[Back to Standard library](#standard-library)

## Time

A Time is what a clock shows, with no date and no timezone: an hour from 0 to 23, a minute and a second from 0 to 59, and a microsecond from 0 to 999,999. Leap seconds are not there, like in most systems: `23:59:60` is refused.

A Time written in the code is checked while compiling, like a [Date](#date). One with a number known only while the program runs gives a [Result](#result), with an `InvalidTimeError`.

<!-- skip -->
```typescript
type Time {
  hour: Integer
  minute: Integer
  second: Integer
  microsecond: Integer = 0
}
```

```typescript
from vex import Integer
from vex import Time

// Its microsecond is 0
variable opening: Time = Time(hour = 9, minute = 30, second = 0)

// 30
variable minute: Integer = opening.minute
```

Times are compared with `equals`, [is_before](#is_before-time) and [is_after](#is_after-time).


- [is_before (Time)](#is_before-time)
- [is_after (Time)](#is_after-time)
- [to_string (Time)](#to_string-time)
- [to_time (String)](#to_time-string)

### is_before (Time)

Tells whether the time is earlier in the day than `value`.

<!-- skip -->
```typescript
function (time: Time) is_before(value: Time): Boolean
```

```typescript
from vex import Boolean
from vex import Time

variable opening: Time = Time(hour = 9, minute = 30, second = 0)

// Boolean.True
variable in_the_morning: Boolean = opening.is_before(value = Time(hour = 12, minute = 0, second = 0))
```

[Back to Time](#time)

### is_after (Time)

Tells whether the time is later in the day than `value`.

<!-- skip -->
```typescript
function (time: Time) is_after(value: Time): Boolean
```

```typescript
from vex import Boolean
from vex import Time

variable closing: Time = Time(hour = 19, minute = 0, second = 0)

// Boolean.True
variable in_the_afternoon: Boolean = closing.is_after(value = Time(hour = 12, minute = 0, second = 0))
```

[Back to Time](#time)

### to_string (Time)

Gives the ISO 8601 text, with microseconds only when there are some. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (time: Time) to_string(): String
```

```typescript
from vex import String
from vex import Time

// 09:30:00
variable text: String = Time(hour = 9, minute = 30, second = 0).to_string()
```

[Back to Time](#time)

### to_time (String)

Reads an ISO 8601 text, with its seconds, and one to six digits after them or none. Any other text is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_time(): Result<Time, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Result
from vex import String
from vex import Time

variable opening: Time = "09:30:00".to_time()

// 09:30:00.250000
variable precise: Time = "09:30:00.25".to_time()

// Result.Error(value = ConversionError())
variable typed: String = "9:30"
variable closing: Result<Time, ConversionError> = typed.to_time()
```

[Back to Time](#time)

[Back to Standard library](#standard-library)

## Period

A Period is a number of days, weeks, months or years, to move a [Date](#date) with [plus](#plus-date) and [minus](#minus-date). It is never negative: `Period(value = -1, unit = PeriodUnit.Days)` does not compile. One with a number known only while the program runs gives a [Result](#result), with a `NegativePeriodError`.

<!-- skip -->
```typescript
type Period {
  value: Integer
  unit: PeriodUnit
}
```

```typescript
from vex import Integer
from vex import NegativePeriodError
from vex import Period
from vex import PeriodUnit
from vex import Result

variable trial: Period = Period(value = 14, unit = PeriodUnit.Days)

// Known only while the program runs: the result can be an error.
variable months: Integer = 3
variable engagement: Result<Period, NegativePeriodError> = Period(value = months, unit = PeriodUnit.Months)
```

Two periods are equal when they have the same number and the same unit: 7 days do not equal 1 week, and a month has no number of days to compare.


[Back to Standard library](#standard-library)

## PeriodUnit

An enumerable of the units of a [Period](#period): `PeriodUnit.Days`, `Weeks`, `Months` and `Years`.

[Back to Standard library](#standard-library)

## Month

An enumerable of the months, from `Month.January` to `Month.December`, so a wrong one does not compile.

- [to_number (Month)](#to_number-month)
- [to_month (Integer)](#to_month-integer)

### to_number (Month)

Gives the number of the month, from 1 to 12.

<!-- skip -->
```typescript
function (month: Month) to_number(): Integer
```

```typescript
from vex import Integer
from vex import Month

// 12
variable number: Integer = Month.December.to_number()
```

[Back to Month](#month)

### to_month (Integer)

Gives the month of a number, or a `ConversionError` when it is not from 1 to 12.

<!-- skip -->
```typescript
function (number: Integer) to_month(): Result<Month, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Integer
from vex import Month
from vex import Result

variable typed: Integer = 12

// Result.Ok(value = Month.December)
variable month: Result<Month, ConversionError> = typed.to_month()
```

[Back to Month](#month)

[Back to Standard library](#standard-library)

## Weekday

An enumerable of the days of the week, from `Weekday.Monday` to `Weekday.Sunday`. A [Date](#date) gives its own with [weekday](#weekday-date).

[Back to Standard library](#standard-library)

## Timezone

An enumerable of the places of the [IANA database](https://www.iana.org/time-zones), which says what their clocks did since the 19th century, and the rules they follow now. A variant is the name of the place without `/`, `_` and `-`: `Europe/Paris` is `Timezone.EuropeParis`, and `America/New_York` is `Timezone.AmericaNewYork`.

- **`Timezone.Utc` is the only one that is not a place.** Names like `Etc/GMT+1`, `EST` and `Japan` are left out.
- **The rules can change**, when a country decides so. They come with `vexc`, from version 2026f of the database: a newer `vexc` brings the new ones, once the program is compiled again.

- [name (Timezone)](#name-timezone)
- [to_timezone (String)](#to_timezone-string)

### name (Timezone)

Gives the name in the IANA database, to show it or to give it to another program.

<!-- skip -->
```typescript
function (timezone: Timezone) name(): String
```

```typescript
from vex import String
from vex import Timezone

// America/New_York
variable name: String = Timezone.AmericaNewYork.name()
```

[Back to Timezone](#timezone)

### to_timezone (String)

Reads a name of the IANA database, written exactly the same way. Any other text is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_timezone(): Result<Timezone, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Result
from vex import String
from vex import Timezone

variable name: String = "Europe/Paris"

// Result.Ok(value = Timezone.EuropeParis)
variable timezone: Result<Timezone, ConversionError> = name.to_timezone()
```

[Back to Timezone](#timezone)

[Back to Standard library](#standard-library)

## Task

A function that runs while the program goes on, started with `spawn`. `await` gives what the function gave: see [Tasks](README.md#tasks).

- [all (Task)](#all-task)

### all (Task)

Waits for every task of a list, and gives what each one gave, in the order of the list.

<!-- skip -->
```typescript
async function (tasks: List<Task<T>>) all(): List<T>
```

[Back to Task](#task)

[Back to Standard library](#standard-library)

## Channel

A Channel is the receiving end of a channel, which carries values from task to task: see [Channels](README.md#channels). `Channel<T>(capacity = ...)` makes one, holding up to that many values not received yet, a number written in the code, at least 1. It is only the type of a variable, or of a parameter of a function with a name.

```typescript
from vex import Channel
from vex import String

variable inbox: Channel<String> = Channel<String>(capacity = 16)
```

- [receive (Channel)](#receive-channel)
- [sender (Channel)](#sender-channel)

### receive (Channel)

Waits for the oldest value sent, up to `within`, and takes it out of the channel. Fails with a `TimeoutError` once no value came within that time, and leaves the channel as it was: see [Timeouts](README.md#timeouts).

<!-- skip -->
```typescript
async function (channel: Channel<T>) receive(within: Duration = Duration(value = 30, unit = DurationUnit.Seconds)): Result<T, TimeoutError>
```

```typescript
from vex import Channel
from vex import Duration
from vex import DurationUnit
from vex import Nothing
from vex import Result
from vex import Sender
from vex import String
from vex import TimeoutError

variable inbox: Channel<String> = Channel<String>(capacity = 16)
variable to_inbox: Sender<String> = inbox.sender()
variable sent: Result<Nothing, TimeoutError> = await to_inbox.send(value = "hello", within = Duration(value = 1, unit = DurationUnit.Seconds))

// Result.Ok(value = "hello")
variable first: Result<String, TimeoutError> = await inbox.receive(within = Duration(value = 1, unit = DurationUnit.Seconds))

// A second later: a TimeoutError, "Nothing was received within 1000 milliseconds."
variable second: Result<String, TimeoutError> = await inbox.receive(within = Duration(value = 1, unit = DurationUnit.Seconds))
```

[Back to Channel](#channel)

### sender (Channel)

Gives a [Sender](#sender) of the channel, to give the tasks that send to it.

<!-- skip -->
```typescript
function (channel: Channel<T>) sender(): Sender<T>
```

```typescript
from vex import Channel
from vex import Sender
from vex import String

variable inbox: Channel<String> = Channel<String>(capacity = 16)
variable to_inbox: Sender<String> = inbox.sender()
```

[Back to Channel](#channel)

[Back to Standard library](#standard-library)

## Sender

A Sender sends values to a channel, from [sender (Channel)](#sender-channel). It is a value like any other: it goes in a field, a list or a message, and in anonymous functions. See [Channels](README.md#channels).

- [send (Sender)](#send-sender)

### send (Sender)

Puts a value in the channel, after the ones sent before. When the channel is full, it waits until a value was received, up to `within`. Fails with a `TimeoutError` once the channel stayed full that long: the value is then freed, not sent, and the channel stays as it was. See [Timeouts](README.md#timeouts).

<!-- skip -->
```typescript
async function (sender: Sender<T>) send(value: T, within: Duration = Duration(value = 30, unit = DurationUnit.Seconds)): Result<Nothing, TimeoutError>
```

```typescript
from vex import Channel
from vex import Duration
from vex import DurationUnit
from vex import Nothing
from vex import Result
from vex import Sender
from vex import String
from vex import TimeoutError

variable inbox: Channel<String> = Channel<String>(capacity = 16)
variable to_inbox: Sender<String> = inbox.sender()

// Result.Ok: the channel had room
variable sent: Result<Nothing, TimeoutError> = await to_inbox.send(value = "hello", within = Duration(value = 1, unit = DurationUnit.Seconds))
```

[Back to Sender](#sender)

[Back to Standard library](#standard-library)

## Path

A Path says where a file or a folder is, like `src/main.vex`. [File](#file), [Directory](#directory) and [Sqlite](#sqlite) take a Path, never a String, so a path is checked once, when it is made.

It is made from its segments, what is between two `/`. When they are all written in the code, the path is checked while compiling, so it cannot fail: there is at least one segment, and none is empty or has a `/`.

```typescript
from vex import Path

variable ignored: Path = Path(segments = ["src", ".gitignore"])
```

With a segment known only while the program runs, it gives a Result. Such a value is the name of a file or a folder: an `InvalidPathError` says that it has a `/`, or is empty, `.` or `..`. So a name that a user chose never leads out of the folder that your code says.

```typescript
from vex import InvalidPathError
from vex import Path
from vex import Result
from vex import String

variable name: String = "ada"

// Result.Ok(value = Path(segments = ["photos", "ada.png"]))
variable photo: Result<Path, InvalidPathError> = Path(segments = ["photos", "${name}.png"])
```

Whether a file or a folder is there is not checked then: only when a [File](#file) or a [Directory](#directory) uses the path.

This path starts from the folder the program runs from (its working directory). [Path.absolute](#absolute-path) makes one that starts from `/`. `.` and `..` can be written in the code, like in `Path(segments = ["..", "shared"])`: they are given to the system as they are.

A Path goes inside `"${...}"`.

> [!WARNING]
> A link inside a folder can lead out of it, and a Path does not know it.

- [absolute (Path)](#absolute-path)
- [root (Path)](#root-path)
- [to_path (String)](#to_path-string)
- [join (Path)](#join-path)
- [equals (Path)](#equals-path)
- [to_string (Path)](#to_string-path)

### absolute (Path)

Makes a path that starts from `/`, called on the type itself. Its segments follow the rules of `Path(segments = ...)`: it gives a Path when they are all written in the code, and a Result otherwise.

<!-- skip -->
```typescript
function Path.absolute(segments: List<String>): Path
```

```typescript
from vex import Path

// /etc/hosts
variable hosts: Path = Path.absolute(segments = ["etc", "hosts"])
```

[Back to Path](#path)

### root (Path)

Gives the path `/`, which has no segment.

<!-- skip -->
```typescript
function Path.root(): Path
```

```typescript
from vex import Path
from vex import String

// "/"
variable text: String = Path.root().to_string()
```

[Back to Path](#path)

### to_path (String)

Makes a path from a whole text, like a setting. It fails with an `InvalidPathError` when the text is empty, has an empty segment, like `a//b`, or ends with `/`. One written in the code gives the path itself.

<!-- skip -->
```typescript
function (text: String) to_path(): Result<Path, InvalidPathError>
```

```typescript
from vex import InvalidPathError
from vex import Path
from vex import Result
from vex import String

variable setting: String = "/var/log/invoices"

// Result.Ok(value = Path.absolute(segments = ["var", "log", "invoices"]))
variable logs: Result<Path, InvalidPathError> = setting.to_path()

variable wrong: String = "logs//invoices"

// Result.Error(value = InvalidPathError())
variable doubled: Result<Path, InvalidPathError> = wrong.to_path()
```

> [!WARNING]
> The text can lead anywhere, with a `/` or a `..`. Never put a value that you do not trust inside it: give it as a segment, like `Path(segments = ["photos", name])`.

[Back to Path](#path)

### join (Path)

Gives the path with one more segment at its end. It fails with an `InvalidPathError` when the segment is a value that is empty, has a `/`, or is `.` or `..`. To add several segments, join each one.

<!-- skip -->
```typescript
function (path: Path) join(segment: String): Result<Path, InvalidPathError>
```

```typescript
from vex import InvalidPathError
from vex import Path
from vex import Result

variable folder: Path = Path(segments = ["invoices"])

// Result.Ok(value = Path(segments = ["invoices", "2026.csv"]))
variable invoice: Result<Path, InvalidPathError> = folder.join(segment = "2026.csv")
```

[Back to Path](#path)

### equals (Path)

Checks that two paths are written the same. It does not look at the disk: `a/../b` and `b` are different paths.

<!-- skip -->
```typescript
function (path: Path) equals(value: Path): Boolean
```

```typescript
from vex import Boolean
from vex import Path

// Boolean.True
variable same: Boolean = Path(segments = ["src", "main.vex"]).equals(value = Path(segments = ["src", "main.vex"]))
```

[Back to Path](#path)

### to_string (Path)

Gives the path as a text.

<!-- skip -->
```typescript
function (path: Path) to_string(): String
```

```typescript
from vex import Path
from vex import String

// "src/main.vex"
variable text: String = Path(segments = ["src", "main.vex"]).to_string()
```

[Back to Path](#path)

## File

A File names a file by its [Path](#path): `File(path = Path(segments = ["notes.txt"]))`. Making one reads nothing, so it never fails: each function says what it does with the file, when it is called.

Each function reading or changing the disk is async: it is called with `await`, like [Output.log](#log-output). Each one that can fail gives a Result whose error is a union of only what can happen to it, like `FileContentError` for [content](#content-file), so a match lists every case and no more. See [File and folder errors](README.md#file-and-folder-errors).

```typescript
platform console

from vex import File
from vex import FileContentError
from vex import Output
from vex import Path
from vex import Result
from vex import String

variable notes: File = File(path = Path(segments = ["notes.txt"]))

variable text: String = match await notes.content() {
  Result.Ok(content: String) -> content
  Result.Error(error: FileContentError) -> error.message()
}

return match await Output.log(message = text) {
  Result.Ok -> 0
  Result.Error -> 1
}
```

Writing has three functions, and none does what another does: [create](#create-file) makes a new file, [overwrite](#overwrite-file) replaces the text of one that exists, and [append](#append-file) adds to the end of one that exists. Each has one for [Bytes](#bytes), which writes them as they are: [create_from_bytes](#create_from_bytes-file), [overwrite_from_bytes](#overwrite_from_bytes-file) and [append_bytes](#append_bytes-file). [copy](#copy-file) and [move](#move-file) never replace a file either.

- [path (File)](#path-file)
- [content (File)](#content-file)
- [bytes (File)](#bytes-file)
- [create (File)](#create-file)
- [create_from_bytes (File)](#create_from_bytes-file)
- [overwrite (File)](#overwrite-file)
- [overwrite_from_bytes (File)](#overwrite_from_bytes-file)
- [append (File)](#append-file)
- [append_bytes (File)](#append_bytes-file)
- [exists (File)](#exists-file)
- [copy (File)](#copy-file)
- [move (File)](#move-file)
- [size (File)](#size-file)
- [delete (File)](#delete-file)
- [lines (File)](#lines-file)
- [writer (File)](#writer-file)

### path (File)

Gives the path of the file.

<!-- skip -->
```typescript
function (file: File) path(): Path
```

```typescript
from vex import File
from vex import Path

// Path(segments = ["notes.txt"])
variable path: Path = File(path = Path(segments = ["notes.txt"])).path()
```

[Back to File](#file)

### content (File)

Reads the whole file as a text. It fails with a `NotUtf8TextError` when the file is not a UTF-8 text, or holds a byte 0: read it with [bytes](#bytes-file) instead.

<!-- skip -->
```typescript
async function (file: File) content(): Result<String, FileContentError>
```

`FileContentError` is `FileNotFoundError`, `NotAFileError`, `NotUtf8TextError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileContentError
from vex import Path
from vex import Result
from vex import String

variable notes: Result<String, FileContentError> = await File(path = Path(segments = ["notes.txt"])).content()
```

[Back to File](#file)

### bytes (File)

Reads the whole file as [Bytes](#bytes), whatever it holds.

<!-- skip -->
```typescript
async function (file: File) bytes(): Result<Bytes, FileReadError>
```

`FileReadError` is `FileNotFoundError`, `NotAFileError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import Bytes
from vex import File
from vex import FileReadError
from vex import Path
from vex import Result

variable logo: Result<Bytes, FileReadError> = await File(path = Path(segments = ["logo.png"])).bytes()
```

[Back to File](#file)

### create (File)

Makes a new file holding the text. It fails with a `FileAlreadyExistsError` when a file is already there, and never replaces it: use [overwrite](#overwrite-file) for that. The folder that holds it must exist: see [create (Directory)](#create-directory). A file that could not be written whole, like on a full disk, is removed, so `create` can be called again.

<!-- skip -->
```typescript
async function (file: File) create(content: String): Result<Nothing, FileCreateError>
```

`FileCreateError` is `FileAlreadyExistsError`, `NotAFileError` (a folder is there), `ParentDirectoryNotFoundError`, `AccessDeniedError`, `DiskFullError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileCreateError
from vex import Nothing
from vex import Path
from vex import Result

variable created: Result<Nothing, FileCreateError> = await File(path = Path(segments = ["notes.txt"])).create(content = "Buy bread.")
```

[Back to File](#file)

### create_from_bytes (File)

Makes a new file holding the [Bytes](#bytes), whatever they are: an image, or a file that a server received. It follows the rules of [create](#create-file), and fails with the same errors: it never replaces a file.

<!-- skip -->
```typescript
async function (file: File) create_from_bytes(bytes: Bytes): Result<Nothing, FileCreateError>
```

```typescript
from vex import File
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import Path
from vex import Result

type Profile {
  photo: Path
}

// Saves the photo that an HttpServer received.
async function (profile: Profile) save(request: HttpRequest): HttpResponse {
  variable photo: File = File(path = profile.photo)

  return match await photo.create_from_bytes(bytes = request.body()) {
    Result.Ok -> HttpResponse.text(status = HttpStatus.Created, content = "Saved.")
    Result.Error -> HttpResponse.text(status = HttpStatus.InternalServerError, content = "Not saved.")
  }
}
```

[Back to File](#file)

### overwrite (File)

Replaces the text of a file that exists. It fails with a `FileNotFoundError` when there is no file: use [create](#create-file) for that. When it fails, the file still holds its old text.

The text goes to a new file next to the old one, which then takes its name. So the file holds either text, whole, even when the program is stopped in the middle:

- The disk needs room for both texts at once.
- The new file has the permissions and the owner of the old one. Through a link, the file it leads to is replaced, not the link.
- Another program that has the file open goes on with the old text, until it opens the file again.
- A program killed in the middle can leave a file with a name like `.vex-1234-0.tmp` in the folder. It can be deleted.

Sometimes the file must stay the same one, or a new one cannot be made: when a [FileWriter](#filewriter) of the program is open on it, when it has several names (hard links) or access rules beyond its permissions (ACL), or when the program may not add files to the folder, or give them the same owner. The text is then written over the old one, which is put back if that fails, and a program killed in the middle leaves a part of the text. `vexc --run` cannot see access rules: the new file loses them.

<!-- skip -->
```typescript
async function (file: File) overwrite(content: String): Result<Nothing, FileWriteError>
```

`FileWriteError` is `FileNotFoundError`, `NotAFileError`, `AccessDeniedError`, `DiskFullError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileWriteError
from vex import Nothing
from vex import Path
from vex import Result

variable saved: Result<Nothing, FileWriteError> = await File(path = Path(segments = ["notes.txt"])).overwrite(content = "Buy milk.")
```

[Back to File](#file)

### overwrite_from_bytes (File)

Replaces what a file that exists holds by the [Bytes](#bytes). It follows the rules of [overwrite](#overwrite-file), and fails with the same errors: when it fails, the file still holds what it had.

<!-- skip -->
```typescript
async function (file: File) overwrite_from_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
```

```typescript
from vex import Bytes
from vex import File
from vex import FileWriteError
from vex import Nothing
from vex import Path
from vex import Result

variable saved: Result<Nothing, FileWriteError> = await File(path = Path(segments = ["data.bin"])).overwrite_from_bytes(bytes = Bytes(value = [255, 0, 128]))
```

[Back to File](#file)

### append (File)

Adds the text at the end of a file that exists. It fails with a `FileNotFoundError` when there is no file: [create](#create-file) it first. All of the text is added or none of it: when only a part fits on the disk, that part is taken back, unless another program added something after it.

<!-- skip -->
```typescript
async function (file: File) append(content: String): Result<Nothing, FileWriteError>
```

```typescript
from vex import File
from vex import FileWriteError
from vex import Nothing
from vex import Path
from vex import Result

variable logged: Result<Nothing, FileWriteError> = await File(path = Path(segments = ["app.log"])).append(content = "Started.")
```

[Back to File](#file)

### append_bytes (File)

Adds the [Bytes](#bytes) at the end of a file that exists. It follows the rules of [append](#append-file), and fails with the same errors: all of them are added, or none.

<!-- skip -->
```typescript
async function (file: File) append_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
```

```typescript
from vex import Bytes
from vex import File
from vex import FileWriteError
from vex import Nothing
from vex import Path
from vex import Result

variable added: Result<Nothing, FileWriteError> = await File(path = Path(segments = ["data.bin"])).append_bytes(bytes = Bytes(value = [255, 0, 128]))
```

[Back to File](#file)

### exists (File)

Checks that a file is there now. A folder is not a file: `exists` gives `Boolean.False` for it. It never fails: a path the program may not look at gives `Boolean.False` too.

<!-- skip -->
```typescript
async function (file: File) exists(): Boolean
```

The file can change between this check and the next call, since another program can delete or create it meanwhile. To read a file, read it and match `FileNotFoundError`, rather than checking first: that is always right.

```typescript
from vex import Boolean
from vex import File
from vex import Path

variable configured: Boolean = await File(path = Path(segments = ["config.json"])).exists()
```

[Back to File](#file)

### copy (File)

Copies the file to a new one. It fails with a `FileAlreadyExistsError` when the destination exists, and never replaces it. The copy has the permissions of the file, so a script can still be executed. A copy that fails halfway is removed.

<!-- skip -->
```typescript
async function (file: File) copy(to: File): Result<Nothing, FileCopyError>
```

`FileCopyError` is `FileNotFoundError`, `NotAFileError`, `FileAlreadyExistsError`, `ParentDirectoryNotFoundError`, `AccessDeniedError`, `DiskFullError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileCopyError
from vex import Nothing
from vex import Path
from vex import Result

variable backup: Result<Nothing, FileCopyError> = await File(path = Path(segments = ["notes.txt"])).copy(to = File(path = Path(segments = ["notes.backup.txt"])))
```

[Back to File](#file)

### move (File)

Moves or renames the file. It fails with a `FileAlreadyExistsError` when the destination exists, and never replaces it. To another disk, the file is copied, then deleted, which the program does not see.

<!-- skip -->
```typescript
async function (file: File) move(to: File): Result<Nothing, FileMoveError>
```

`FileMoveError` holds the same errors as `FileCopyError`.

```typescript
from vex import File
from vex import FileMoveError
from vex import Nothing
from vex import Path
from vex import Result

variable archived: Result<Nothing, FileMoveError> = await File(path = Path(segments = ["notes.txt"])).move(to = File(path = Path(segments = ["archive", "notes.txt"])))
```

[Back to File](#file)

### size (File)

Gives the size of the file, as a [FileSize](#filesize).

<!-- skip -->
```typescript
async function (file: File) size(): Result<FileSize, FileReadError>
```

```typescript
from vex import File
from vex import FileReadError
from vex import FileSize
from vex import Path
from vex import Result

variable size: Result<FileSize, FileReadError> = await File(path = Path(segments = ["video.mp4"])).size()
```

[Back to File](#file)

### delete (File)

Deletes the file. A folder is not deleted with it: see [delete (Directory)](#delete-directory).

<!-- skip -->
```typescript
async function (file: File) delete(): Result<Nothing, FileDeleteError>
```

`FileDeleteError` is `FileNotFoundError`, `NotAFileError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileDeleteError
from vex import Nothing
from vex import Path
from vex import Result

variable deleted: Result<Nothing, FileDeleteError> = await File(path = Path(segments = ["notes.txt"])).delete()
```

[Back to File](#file)

### lines (File)

Gives a [LineReader](#linereader) at the start of the file, to read it a line at a time, in constant memory. It reads nothing yet, so it never fails: each [next](#next-linereader) does.

<!-- skip -->
```typescript
function (file: File) lines(): LineReader
```

```typescript
from vex import File
from vex import LineReader
from vex import Path

variable reader: LineReader = File(path = Path(segments = ["access.log"])).lines()
```

[Back to File](#file)

### writer (File)

Opens a file that exists to add lines or [Bytes](#bytes) at its end, one after the other: see [FileWriter](#filewriter). It fails with a `FileNotFoundError` when there is no file: [create](#create-file) it first. The file stays open until the writer's last use, then it is closed. When the program [overwrites](#overwrite-file) the file meanwhile, the next lines come after the new text.

<!-- skip -->
```typescript
async function (file: File) writer(): Result<FileWriter, FileOpenError>
```

`FileOpenError` is `FileNotFoundError`, `NotAFileError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import File
from vex import FileOpenError
from vex import FileWriter
from vex import Path
from vex import Result

variable log: Result<FileWriter, FileOpenError> = await File(path = Path(segments = ["app.log"])).writer()
```

[Back to File](#file)

## Directory

A Directory names a folder by its [Path](#path): `Directory(path = Path(segments = ["invoices"]))`. Like a [File](#file), making one never fails, and each function reading or changing the disk is called with `await`.

- [path (Directory)](#path-directory)
- [files (Directory)](#files-directory)
- [exists (Directory)](#exists-directory)
- [create (Directory)](#create-directory)
- [delete (Directory)](#delete-directory)

### path (Directory)

Gives the path of the folder.

<!-- skip -->
```typescript
function (directory: Directory) path(): Path
```

[Back to Directory](#directory)

### files (Directory)

Gives the files of the folder, sorted by path, not its folders. With `recursive = Boolean.True`, the files of the folders inside it come too, at any depth. Each file's path starts with the folder's: the files of `invoices` are like `invoices/2026.csv`.

What happens with links (`ln -s`):

- The folder itself can be a link to a folder: its files are given.
- A link to a file is a file of the folder.
- A link to a folder is left out, and `recursive = Boolean.True` does not enter it: a link to a folder that holds it would never end.
- A link that leads nowhere is given like a file. [exists](#exists-file) gives `Boolean.False` for it.

<!-- skip -->
```typescript
async function (directory: Directory) files(recursive: Boolean): Result<List<File>, DirectoryReadError>
```

`DirectoryReadError` is `DirectoryNotFoundError`, `NotADirectoryError`, `AccessDeniedError` or `UnknownFileSystemError`.

```typescript
from vex import Boolean
from vex import Directory
from vex import DirectoryReadError
from vex import File
from vex import List
from vex import Path
from vex import Result

variable invoices: Result<List<File>, DirectoryReadError> = await Directory(path = Path(segments = ["invoices"])).files(recursive = Boolean.False)
```

[Back to Directory](#directory)

### exists (Directory)

Checks that a folder is there now. A file is not a folder. Like [exists (File)](#exists-file), it never fails, and the folder can change right after.

<!-- skip -->
```typescript
async function (directory: Directory) exists(): Boolean
```

[Back to Directory](#directory)

### create (Directory)

Makes the folder. It fails with a `DirectoryAlreadyExistsError` when it is already there. The folders that hold it are made too only with `parents = Boolean.True`; with `Boolean.False`, a missing one is a `ParentDirectoryNotFoundError`.

<!-- skip -->
```typescript
async function (directory: Directory) create(parents: Boolean): Result<Nothing, DirectoryCreateError>
```

`DirectoryCreateError` is `DirectoryAlreadyExistsError`, `NotADirectoryError` (a file is there, or holds the place of a folder above it), `ParentDirectoryNotFoundError`, `AccessDeniedError`, `DiskFullError` or `UnknownFileSystemError`.

```typescript
from vex import Boolean
from vex import Directory
from vex import DirectoryCreateError
from vex import Nothing
from vex import Path
from vex import Result

variable created: Result<Nothing, DirectoryCreateError> = await Directory(path = Path(segments = ["invoices", "2026"])).create(parents = Boolean.True)
```

[Back to Directory](#directory)

### delete (Directory)

Deletes the folder, only when it is empty: otherwise it fails with a `DirectoryNotEmptyError`.

<!-- skip -->
```typescript
async function (directory: Directory) delete(): Result<Nothing, DirectoryDeleteError>
```

`DirectoryDeleteError` is `DirectoryNotFoundError`, `NotADirectoryError`, `DirectoryNotEmptyError`, `AccessDeniedError` or `UnknownFileSystemError`.

[Back to Directory](#directory)

## FileSize

A number of bytes, like the size of a file or the largest body an [HttpServer](#httpserver) accepts: a number, `value`, of a [FileSizeUnit](#filesizeunit), `unit`. It is never negative. [size (File)](#size-file) gives one in `FileSizeUnit.Bytes`.

<!-- skip -->
```typescript
type FileSize {
  value: Integer
  unit: FileSizeUnit
}
```

Like a [Duration](#duration), a FileSize written in the code is checked while compiling. One whose number or unit is known only while the program runs gives a [Result](#result), with a `FileSizeError`: a `NegativeFileSizeError` below 0, or an `OverflowError` over 9223372036854775807 bytes.

```typescript
from vex import FileSize
from vex import FileSizeError
from vex import FileSizeUnit
from vex import Integer
from vex import Result

variable largest: FileSize = FileSize(value = 2, unit = FileSizeUnit.MegaBytes)

// Known only while the program runs: the result can be an error.
variable megabytes: Integer = 5
variable quota: Result<FileSize, FileSizeError> = FileSize(value = megabytes, unit = FileSizeUnit.MegaBytes)
```

- [byte_count (FileSize)](#byte_count-filesize)
- [to_string (FileSize)](#to_string-filesize)

### byte_count (FileSize)

Gives the exact number of bytes, whatever the unit: 2000000 for 2 megabytes.

<!-- skip -->
```typescript
function (size: FileSize) byte_count(): Integer
```

[Back to FileSize](#filesize)

### to_string (FileSize)

Gives the size as people read it, by powers of 1000, like macOS does: `512 bytes`, `1 KB` (1000 bytes), `1.5 MB`, up to `EB`. It is rounded to one digit after the dot, half up, and a size that rounds to 1000 of a unit is written with the next one: `1 MB` rather than `1000 KB`. Inside `"${...}"`, it is called for you. For the exact size, use [byte_count](#byte_count-filesize).

<!-- skip -->
```typescript
function (size: FileSize) to_string(): String
```

```typescript
from vex import File
from vex import FileSize
from vex import Path
from vex import Result
from vex import String

// "1.2 MB" for 1234567 bytes
variable shown: String = match await File(path = Path(segments = ["video.mp4"])).size() {
  Result.Ok(size: FileSize) -> size.to_string()
  Result.Error -> "unknown size"
}
```

[Back to FileSize](#filesize)

## FileSizeUnit

An enumerable of the units of a [FileSize](#filesize), by powers of 1000: `FileSizeUnit.Bytes`, `KiloBytes` (1000 bytes), `MegaBytes` (1000 kilobytes), `GigaBytes` and `TeraBytes`.

[Back to Standard library](#standard-library)

## LineReader

A LineReader reads a file a line at a time, from [lines (File)](#lines-file), so a file of any size is read in constant memory. It says where its next line starts, and never changes: [next](#next-linereader) gives the line, with a new LineReader for the lines after it. A file is read to its end with a function that calls itself with `again`, as a loop (see [Repeating](README.md#repeating)):

```typescript
platform console

from vex import File
from vex import FileContentError
from vex import Integer
from vex import Line
from vex import LineReader
from vex import Maybe
from vex import Output
from vex import OverflowError
from vex import Path
from vex import Result

union CountError {
  FileContentError
  OverflowError
}

type Counting {
  reader: LineReader
}

async function (counting: Counting) count(total: Integer): Result<Integer, CountError> {
  return match try await counting.reader.next() {
    Maybe.Some(value: Line) -> {
      variable next: Integer = try total.plus(value = 1)

      return again await Counting(reader = value.next()).count(total = next)
    }
    Maybe.None -> Result.Ok(value = total)
  }
}

return match await Counting(reader = File(path = Path(segments = ["access.log"])).lines()).count(total = 0) {
  Result.Ok(total: Integer) -> match await Output.log(message = "${total} lines") {
    Result.Ok -> 0
    Result.Error -> 1
  }
  Result.Error -> 1
}
```

Only `\n` ends a line, and it is not part of the line's text. A `\r` before it, as in files written on Windows, stays in the text. A last line without a `\n` is a line too, and an empty file has no lines.

- [next (LineReader)](#next-linereader)

### next (LineReader)

Reads the next line: `Maybe.Some` with the [Line](#line), or `Maybe.None` at the end of the file. It fails with a `NotUtf8TextError` when the line is not a UTF-8 text. The file is read 64 KB at a time, so it is not opened again for each line, and it never stays open between two calls. What your program writes, moves or deletes meanwhile is seen at once, and so are the lines any program adds at the end. A line that another program rewrites in place may still be read as it was, when it is in the 64 KB already read.

<!-- skip -->
```typescript
async function (reader: LineReader) next(): Result<Maybe<Line>, FileContentError>
```

[Back to LineReader](#linereader)

## Line

A line of a file, from [next (LineReader)](#next-linereader). Like every built-in name, `Line` cannot name a type of yours.

- [text (Line)](#text-line)
- [next (Line)](#next-line)

### text (Line)

Gives the text of the line, without its `\n`.

<!-- skip -->
```typescript
function (line: Line) text(): String
```

[Back to Line](#line)

### next (Line)

Gives the [LineReader](#linereader) of the lines after this one.

<!-- skip -->
```typescript
function (line: Line) next(): LineReader
```

[Back to Line](#line)

## FileWriter

A FileWriter adds lines, or [Bytes](#bytes), at the end of a file, from [writer (File)](#writer-file). It keeps the file open while it is used, and closes it after its last use: nothing to close by hand.

- [append_line (FileWriter)](#append_line-filewriter)
- [append_bytes (FileWriter)](#append_bytes-filewriter)

### append_line (FileWriter)

Adds the text and a `\n` at the end of the file. All of the line is added or none of it, like with [append](#append-file): on a full disk, a line that failed leaves nothing, and the next ones can still be added.

<!-- skip -->
```typescript
async function (writer: FileWriter) append_line(line: String): Result<Nothing, FileWriteError>
```

```typescript
platform console

from vex import File
from vex import FileOpenError
from vex import FileWriteError
from vex import FileWriter
from vex import Nothing
from vex import Path
from vex import Result
from vex import String

union LogError {
  FileOpenError
  FileWriteError
}

async function (name: String) log(): Result<Nothing, LogError> {
  variable writer: FileWriter = try await File(path = Path(segments = ["app.log"])).writer()

  try await writer.append_line(line = "Started.")

  return await writer.append_line(line = "Ready.")
}

return match await "app".log() {
  Result.Ok -> 0
  Result.Error -> 1
}
```

[Back to FileWriter](#filewriter)

### append_bytes (FileWriter)

Adds the [Bytes](#bytes) at the end of the file as they are, with no `\n` after them. All of them are added or none, like with [append_line](#append_line-filewriter).

<!-- skip -->
```typescript
async function (writer: FileWriter) append_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
```

```typescript
from vex import Bytes
from vex import File
from vex import FileOpenError
from vex import FileWriteError
from vex import FileWriter
from vex import Nothing
from vex import Path
from vex import Result
from vex import String

union RecordError {
  FileOpenError
  FileWriteError
}

// Adds what each sensor measured.
async function (name: String) record(): Result<Nothing, RecordError> {
  variable writer: FileWriter = try await File(path = Path(segments = ["measures.bin"])).writer()

  try await writer.append_bytes(bytes = Bytes(value = [0, 18]))

  return await writer.append_bytes(bytes = Bytes(value = [255, 7]))
}
```

[Back to FileWriter](#filewriter)

[Back to Standard library](#standard-library)

## Output

Output prints to the console. Writing waits for the outside world, so it is called with `await`.

- [log (Output)](#log-output)

### log (Output)

Writes the text, then a line break. It fails with an [OutputError](README.md#outputerror), like when the program reading the output stopped early.

<!-- skip -->
```typescript
async function Output.log(message: String): Result<Nothing, OutputError>
```

```typescript
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result

variable printed: Result<Nothing, OutputError> = await Output.log(message = "Hello world")
```

[Back to Output](#output)

[Back to Standard library](#standard-library)

## Input

Input reads the console's input a line at a time: what the user types, a line each time they press Enter, or what is piped into the program, like `cat names.txt | ./main`. Reading waits for the line, so it is called with `await`.

```typescript
platform console

from vex import Input
from vex import InputError
from vex import Maybe
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

union GreetError {
  InputError
  OutputError
}

async function (question: String) ask(): Result<Nothing, GreetError> {
  try await Output.log(message = question)

  variable name: String = match try await Input.line() {
    Maybe.Some(value: String) -> value
    Maybe.None -> "stranger"
  }

  return await Output.log(message = "Hello ${name}")
}

return match await "What is your name?".ask() {
  Result.Ok -> 0
  Result.Error -> 1
}
```

- **A line has no `\n`**: only `\n` ends a line, and it is not part of the text. A `\r` before it, as typed on Windows, stays in the text, like in [LineReader](#linereader). A last line without a `\n` is a line too.
- **The end of the input is `Maybe.None`**, not an error: the user pressed Ctrl-D (Ctrl-Z then Enter on Windows), or everything piped in was read. Reading again after the end gives `Maybe.None` again.
- **The question is written first**, with [Output.log](#log-output): reading writes nothing.
- **Reading waits for 1 minute**, or up to the limit you give, then fails with a `TimeoutError`: see [line](#line-input).
- **In the playground**, each line is typed in the field that shows under the program's output while it waits, and Enter gives it. End input ends the input. The field disappears once the limit is over, and keeps what was typed for the next read.

To read every line, call [Input.line](#line-input) in a function that calls itself with `again`, or go through an [InputReader](#inputreader) from [Input.lines](#lines-input), like the lines of a file.

- [line (Input)](#line-input)
- [lines (Input)](#lines-input)

### line (Input)

Reads the next line of the input, waiting for it up to `within`: `Maybe.Some` with its text, or `Maybe.None` once the input ended. It fails with an [InputError](README.md#inputerror), which is a `TimeoutError` once no line came within that time.

<!-- skip -->
```typescript
async function Input.line(within: Duration = Duration(value = 1, unit = DurationUnit.Minutes)): Result<Maybe<String>, InputError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Input
from vex import InputError
from vex import Maybe
from vex import Result
from vex import String

variable answer: Result<Maybe<String>, InputError> = await Input.line(within = Duration(value = 10, unit = DurationUnit.Seconds))

// When nobody answers: No line was typed within 10000 milliseconds.
variable shown: String = match answer {
  Result.Ok(line: Maybe<String>) -> match line {
    Maybe.Some(text: String) -> text
    Maybe.None -> "the input ended"
  }
  Result.Error(error: InputError) -> error.message()
}
```

- **1 minute when it is left out**: `within` has a [default value](README.md#default-values), so a program that nobody answers ends. A program that waits as long as it runs, like one that reads the lines another program writes from time to time, says so with `within = `[`Duration.forever()`](#forever-duration).
- **Nothing typed is lost**: the start of a line that came before the limit stays for the next read. A line that comes at the same moment as the limit wins.
- **A limit of 0** takes a line that is already there. Otherwise it lets the tasks ready to run go first, then gives up.

[Back to Input](#input)

### lines (Input)

Gives an [InputReader](#inputreader) of the lines not read yet. It reads nothing yet, so it never fails: each [next](#next-inputreader) does.

<!-- skip -->
```typescript
function Input.lines(): InputReader
```

```typescript
from vex import Input
from vex import InputReader

variable reader: InputReader = Input.lines()
```

[Back to Input](#input)

## InputReader

An InputReader reads the console's input a line at a time, from [Input.lines](#lines-input), and looks like a [LineReader](#linereader): [next](#next-inputreader) gives the line, with a new InputReader for the lines after it. The input can be read only once, so a reader reads its line at its first `next()` and keeps it: calling `next()` again on the same reader gives the same line, and an InputReader never changes. Each reader no longer used is freed, so a loop over any number of lines runs in constant memory.

```typescript
platform console

from vex import Input
from vex import InputError
from vex import InputLine
from vex import InputReader
from vex import Integer
from vex import Maybe
from vex import Output
from vex import OverflowError
from vex import Result

union CountError {
  InputError
  OverflowError
}

type Counting {
  reader: InputReader
}

async function (counting: Counting) count(total: Integer): Result<Integer, CountError> {
  return match try await counting.reader.next() {
    Maybe.Some(value: InputLine) -> {
      variable next: Integer = try total.plus(value = 1)

      return again await Counting(reader = value.next()).count(total = next)
    }
    Maybe.None -> Result.Ok(value = total)
  }
}

return match await Counting(reader = Input.lines()).count(total = 0) {
  Result.Ok(total: Integer) -> match await Output.log(message = "${total} lines") {
    Result.Ok -> 0
    Result.Error -> 1
  }
  Result.Error -> 1
}
```

[Input.line](#line-input) and readers read from the same input: a reader not read yet reads the next line not read by anything else.

- [next (InputReader)](#next-inputreader)

### next (InputReader)

Reads the next line, waiting for it up to `within`, like [Input.line](#line-input): `Maybe.Some` with the [InputLine](#inputline), or `Maybe.None` once the input ended. It fails with an [InputError](README.md#inputerror).

<!-- skip -->
```typescript
async function (reader: InputReader) next(within: Duration = Duration(value = 1, unit = DurationUnit.Minutes)): Result<Maybe<InputLine>, InputError>
```

On the same reader, it gives the same answer each time, at once. Only a `TimeoutError` is not kept: the same reader can try again.

[Back to InputReader](#inputreader)

## InputLine

A line of the console's input, from [next (InputReader)](#next-inputreader).

- [text (InputLine)](#text-inputline)
- [next (InputLine)](#next-inputline)

### text (InputLine)

Gives the text of the line, without its `\n`.

<!-- skip -->
```typescript
function (line: InputLine) text(): String
```

[Back to InputLine](#inputline)

### next (InputLine)

Gives the [InputReader](#inputreader) of the lines after this one.

<!-- skip -->
```typescript
function (line: InputLine) next(): InputReader
```

[Back to InputLine](#inputline)

[Back to Standard library](#standard-library)

## HttpServer

An HttpServer holds a server's settings: see [HTTP server](README.md#http-server). `HttpServer(port = ..., origins = ...)` makes one, and listens on every address of the machine once [served](#serve-httpserver). The other settings have a [default value](README.md#default-values). `max_body_size` is a [FileSize](#filesize), and the two limits of time are [Durations](#duration). A port written in the code is checked when compiling, from 1 to 65535. `max_connections` is a number written in the code, at least 1: a server that holds that many [makes new ones wait](README.md#http-server). `origins` lists the sites whose pages can send something to the server, each one a [Url](#url), and `open_to_every_site` the paths that every site can use, each one a [UrlPath](#urlpath) written in the code: see [Requests from other sites](README.md#requests-from-other-sites).

<!-- skip -->
```typescript
type HttpServer {
  port: Port
  origins: List<Url>
  open_to_every_site: List<UrlPath> = List<UrlPath>()
  max_connections: Integer = 1000
  max_body_size: FileSize = FileSize(value = 1, unit = FileSizeUnit.MegaBytes)
  header_timeout: Duration = Duration(value = 30, unit = DurationUnit.Seconds)
  stop_timeout: Duration = Duration(value = 30, unit = DurationUnit.Seconds)
}
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpServer
from vex import Port

variable server: HttpServer = HttpServer(port = Port(value = 8080), origins = ["http://localhost:8080".to_url()], max_connections = 1000, max_body_size = FileSize(value = 1, unit = FileSizeUnit.MegaBytes), header_timeout = Duration(value = 10, unit = DurationUnit.Seconds), stop_timeout = Duration(value = 5, unit = DurationUnit.Seconds))
```

- [serve (HttpServer)](#serve-httpserver)

### serve (HttpServer)

Listens on the port, then answers each request with `handler`, a task per connection, until `until` stops it: [Stop.on_signal()](#on_signal-stop) or a [Stop()](#stop). Once stopped, it lets the requests in progress finish for up to `stop_timeout`, and cancels the rest. Gives `Result.Ok` once stopped by a `Stop()`, or a `ServeError` when it cannot start: see [HTTP errors](README.md#http-errors).

<!-- skip -->
```typescript
async function (server: HttpServer) serve(until: Stop, handler: async function (request: HttpRequest): HttpResponse): Result<Nothing, ServeError>
```

```typescript
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpServer
from vex import HttpStatus
from vex import Nothing
from vex import Port
from vex import Result
from vex import ServeError
from vex import Stop

variable server: HttpServer = HttpServer(port = Port(value = 8080), origins = ["http://localhost:8080".to_url()])

variable served: Result<Nothing, ServeError> = await server.serve(until = Stop.on_signal(), handler = async function (request: HttpRequest): HttpResponse {
  return HttpResponse.text(status = HttpStatus.Ok, content = "hello")
})
```

[Back to HttpServer](#httpserver)

[Back to Standard library](#standard-library)

## HttpRequest

An HttpRequest is a request a server got, given to its handler, or one to [send](#send-httprequest), made with `HttpRequest(method =, url =, body =)`. The URL is a [Url](#url) that starts with `http://` or `https://`, and `path()` and `query()` read it. A fourth argument, `tls`, says which certificates it trusts with `https://`. It may be left out, and is then `Tls.system()`: see [TLS](README.md#tls).

```typescript
from vex import HttpMethod
from vex import HttpRequest

variable request: HttpRequest = HttpRequest(method = HttpMethod.Post, url = "http://localhost:8080/books?page=2".to_url(), body = "Dune".to_bytes())
```

- [method (HttpRequest)](#method-httprequest)
- [path (HttpRequest)](#path-httprequest)
- [query (HttpRequest)](#query-httprequest)
- [headers (HttpRequest)](#headers-httprequest)
- [body (HttpRequest)](#body-httprequest)
- [text (HttpRequest)](#text-httprequest)
- [json (HttpRequest)](#json-httprequest)
- [form (HttpRequest)](#form-httprequest)
- [with_header (HttpRequest)](#with_header-httprequest)
- [with_redirects (HttpRequest)](#with_redirects-httprequest)
- [send (HttpRequest)](#send-httprequest)

### method (HttpRequest)

Gives the request's [HttpMethod](#httpmethod).

<!-- skip -->
```typescript
function (request: HttpRequest) method(): HttpMethod
```

[Back to HttpRequest](#httprequest)

### path (HttpRequest)

Gives the path, without the query, as a [UrlPath](#urlpath): `/books/42?page=2` gives the segments `books` and `42`. They are plain texts, so `/caf%C3%A9` gives `café`.

<!-- skip -->
```typescript
function (request: HttpRequest) path(): UrlPath
```

The first segments say which page it is, and the next one can be an id:

```typescript
from vex import Boolean
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import Maybe
from vex import String
from vex import UrlPath

type Library {
  name: String
}

function (library: Library) nothing(): HttpResponse {
  return HttpResponse.text(status = HttpStatus.NotFound, content = "${library.name} has nothing here.")
}

// /books/42 is the book 42, and /books/AC%2FDC the book AC/DC.
function (library: Library) answer(request: HttpRequest): HttpResponse {
  variable path: UrlPath = request.path()

  return match path.segments().get(index = 1) {
    Maybe.Some(id: String) -> match path.equals(value = UrlPath(segments = ["books", id])) {
      Boolean.True -> HttpResponse.text(status = HttpStatus.Ok, content = "The book ${id}.")
      Boolean.False -> library.nothing()
    }
    Maybe.None -> library.nothing()
  }
}
```

The whole path is compared, so `/books/42/reviews` is not the book `42`.

[Back to HttpRequest](#httprequest)

### query (HttpRequest)

Gives the query's keys and values, decoded, with `+` as a space. A key given twice is answered with a 400 by the server, before the handler, so each key has one value. For a request that your program makes, a name that comes twice gives an empty map here: [query (Url)](#query-url) tells it as an error.

<!-- skip -->
```typescript
function (request: HttpRequest) query(): Map<String, String>
```

```typescript
from vex import Bytes
from vex import HttpMethod
from vex import HttpRequest
from vex import Maybe
from vex import String

variable request: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "http://localhost:8080/books?page=2".to_url(), body = Bytes(value = []))

// "2"
variable page: String = match request.query().get(key = "page") {
  Maybe.Some(value: String) -> value
  Maybe.None -> "1"
}
```

[Back to HttpRequest](#httprequest)

### headers (HttpRequest)

Gives the headers, their names in lowercase.

<!-- skip -->
```typescript
function (request: HttpRequest) headers(): Map<String, String>
```

[Back to HttpRequest](#httprequest)

### body (HttpRequest)

Gives the body, as [Bytes](#bytes), decoded already when it came in chunks.

<!-- skip -->
```typescript
function (request: HttpRequest) body(): Bytes
```

[Back to HttpRequest](#httprequest)

### text (HttpRequest)

Gives the body as a text, or a `NotUtf8TextError` when it is not UTF-8 or holds a byte 0.

<!-- skip -->
```typescript
function (request: HttpRequest) text(): Result<String, NotUtf8TextError>
```

[Back to HttpRequest](#httprequest)

### json (HttpRequest)

Reads the body as JSON into the type written after the function's name, like [parse_json](#parse_json-string) reads a text: see [JSON](#json). It fails with a [JsonBodyError](README.md#jsonerror).

The body is only read when its content type says it is JSON: `application/json`, `text/json`, or any type ending with `+json`, like `application/scim+json`. Its case does not matter, nor its parameters, like `; charset=utf-8`. Any other, or none, is a `JsonContentTypeError`, which a server can answer with `HttpStatus.UnsupportedMediaType`. This is also a protection: a page of another site can make its visitor's browser send your server a text with their cookies, but not say it is JSON without your server agreeing first.

<!-- skip -->
```typescript
function (request: HttpRequest) json<T>(): Result<T, JsonBodyError>
```

```typescript
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import Integer
from vex import JsonBodyError
from vex import Result
from vex import String

type Book {
  title: String
  year: Integer
}

type Library {
  name: String
}

// Answers with the book it was sent, or says what is wrong with it.
function (library: Library) add(request: HttpRequest): HttpResponse {
  return match request.json<Book>() {
    Result.Ok(book: Book) -> HttpResponse.json(status = HttpStatus.Created, content = book)
    Result.Error(error: JsonBodyError) -> HttpResponse.text(status = HttpStatus.BadRequest, content = error.message())
  }
}
```

[Back to HttpRequest](#httprequest)

### form (HttpRequest)

Reads the body as a form into the type written after the function's name, with the files it sends: see [Forms](README.md#forms). It fails with a [FormError](README.md#form-errors).

The body is only read when its content type is `multipart/form-data`, or `application/x-www-form-urlencoded` for a form without files. Any other, or none, is a `FormContentTypeError`.

<!-- skip -->
```typescript
function (request: HttpRequest) form<T>(): Result<T, FormError>
```

```typescript
from vex import FormError
from vex import HttpRequest
from vex import HttpResponse
from vex import HttpStatus
from vex import Integer
from vex import Maybe
from vex import Result
from vex import String

type Book {
  title: String
  year: Maybe<Integer>
}

type Library {
  name: String
}

// Answers with the book it was sent, or says what is wrong with it.
function (library: Library) add(request: HttpRequest): HttpResponse {
  return match request.form<Book>() {
    Result.Ok(book: Book) -> HttpResponse.json(status = HttpStatus.Created, content = book)
    Result.Error(error: FormError) -> HttpResponse.text(status = HttpStatus.BadRequest, content = error.message())
  }
}
```

[Back to HttpRequest](#httprequest)

### with_header (HttpRequest)

Gives the request with one header more, or with a new value for that header. `name` is an [HttpHeader](#httpheader), so a misspelled name does not compile. Fails with an `InvalidHeaderError` when the value holds a line break or another control character.

A request has no content type of its own: to send JSON, give it one, with `HttpHeader.ContentType` and `"application/json"`.

<!-- skip -->
```typescript
function (request: HttpRequest) with_header(name: HttpHeader, value: String): Result<HttpRequest, InvalidHeaderError>
```

```typescript
from vex import Bytes
from vex import HttpHeader
from vex import HttpMethod
from vex import HttpRequest
from vex import InvalidHeaderError
from vex import Result

variable request: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "http://localhost:8080/books".to_url(), body = Bytes(value = []))

// Result.Ok, with the header accept: application/json.
variable asking: Result<HttpRequest, InvalidHeaderError> = request.with_header(name = HttpHeader.Accept, value = "application/json")
```

[Back to HttpRequest](#httprequest)

### with_redirects (HttpRequest)

Gives the request, which now follows the redirects of the server when it is [sent](#send-httprequest): at most `maximum`, one after the other. Without it, a redirect is the response, with a status like `HttpStatus.Found`, and its header `location` says where it leads.

`maximum` is a number written in the code, from 1.

<!-- skip -->
```typescript
function (request: HttpRequest) with_redirects(maximum: Integer): HttpRequest
```

```typescript
from vex import Bytes
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpError
from vex import HttpMethod
from vex import HttpRequest
from vex import HttpResponse
from vex import Result

variable request: HttpRequest = HttpRequest(method = HttpMethod.Get, url = "http://example.com/books".to_url(), body = Bytes(value = []))

// The response of the last server, or a RedirectError after more than 5 redirects.
variable answer: Result<HttpResponse, HttpError> = await request.with_redirects(maximum = 5).send(
  within = Duration(value = 5, unit = DurationUnit.Seconds),
  max_body_size = FileSize(value = 1, unit = FileSizeUnit.MegaBytes)
)
```

What is sent next depends on the status:

| Status | What is sent |
|---|---|
| 301, 302 | The same request, when it is a `GET` or a `HEAD`. |
| 303 | A `GET`, without the body, nor the headers that describe it, like `content-type`. A `HEAD` stays a `HEAD`. |
| 307, 308 | The same request, with its body. |

`within` covers the whole way, and the certificates trusted stay the same.

Following never changes in silence what you wrote, nor sends it where you did not ask. When it would, `send` gives a `RedirectError`, whose message says why:

- **a 301 or a 302 for another method**, like a `POST`: some clients send it again, others make it a `GET`;
- **from `https://` to `http://`**;
- **to another server, with a header `authorization` or `cookie`**: they are for the first one only. Another server is another host, another port, or `https://` instead of `http://`;
- **a redirect that does not say where it leads**, or leads to something that is not the URL of a web page.

[Back to HttpRequest](#httprequest)

### send (HttpRequest)

Sends the request, and gives the response once it came whole, up to `within`, with a body of at most `max_body_size`. Fails with an `HttpError`: see [HTTP errors](README.md#http-errors).

<!-- skip -->
```typescript
async function (request: HttpRequest) send(within: Duration, max_body_size: FileSize): Result<HttpResponse, HttpError>
```

```typescript
from vex import Bytes
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpError
from vex import HttpMethod
from vex import HttpRequest
from vex import HttpResponse
from vex import Result

// A ConnectionRefusedError, when nothing listens on port 8080.
variable answer: Result<HttpResponse, HttpError> = await HttpRequest(method = HttpMethod.Get, url = "http://localhost:8080/books".to_url(), body = Bytes(value = [])).send(
  within = Duration(value = 5, unit = DurationUnit.Seconds),
  max_body_size = FileSize(value = 1, unit = FileSizeUnit.MegaBytes)
)
```

[Back to HttpRequest](#httprequest)

[Back to Standard library](#standard-library)

## HttpResponse

An HttpResponse is what a handler gives, or what [send](#send-httprequest) got.

- [text (HttpResponse, static)](#text-httpresponse-static)
- [html (HttpResponse, static)](#html-httpresponse-static)
- [json (HttpResponse, static)](#json-httpresponse-static)
- [bytes (HttpResponse, static)](#bytes-httpresponse-static)
- [websocket (HttpResponse, static)](#websocket-httpresponse-static)
- [status (HttpResponse)](#status-httpresponse)
- [headers (HttpResponse)](#headers-httpresponse)
- [body (HttpResponse)](#body-httpresponse)
- [text (HttpResponse)](#text-httpresponse)
- [json (HttpResponse)](#json-httpresponse)
- [with_header (HttpResponse)](#with_header-httpresponse)

### text (HttpResponse, static)

Makes a response with a text, of the content type `text/plain; charset=utf-8`.

<!-- skip -->
```typescript
function HttpResponse.text(status: HttpStatus, content: String): HttpResponse
```

```typescript
from vex import HttpResponse
from vex import HttpStatus

variable response: HttpResponse = HttpResponse.text(status = HttpStatus.NotFound, content = "No book has this number.")
```

[Back to HttpResponse](#httpresponse)

### html (HttpResponse, static)

Makes a response with a page, of the content type `text/html; charset=utf-8`. The text is sent as it is: nothing in it is escaped, so a value that a visitor wrote, put in the page, can add tags and scripts of its own.

<!-- skip -->
```typescript
function HttpResponse.html(status: HttpStatus, content: String): HttpResponse
```

```typescript
from vex import HttpResponse
from vex import HttpStatus

variable response: HttpResponse = HttpResponse.html(status = HttpStatus.Ok, content = "<h1>Welcome</h1>")
```

[Back to HttpResponse](#httpresponse)

### json (HttpResponse, static)

Makes a response with a value written as JSON, like [to_json](#to_json) does, of the content type `application/json`. A value that JSON cannot hold does not compile.

<!-- skip -->
```typescript
function HttpResponse.json(status: HttpStatus, content: T): HttpResponse
```

```typescript
from vex import HttpResponse
from vex import HttpStatus
from vex import Integer
from vex import String

type Book {
  title: String
  pages: Integer
}

// {"title":"Dune","pages":412}
variable response: HttpResponse = HttpResponse.json(status = HttpStatus.Ok, content = Book(title = "Dune", pages = 412))
```

[Back to HttpResponse](#httpresponse)

### bytes (HttpResponse, static)

Makes a response with bytes, of the content type given: a type and a subtype, like `image/png`, then any parameters after a `;`. One written in the code is checked when compiling; one known only while running that is not valid makes the server answer a 500 instead.

<!-- skip -->
```typescript
function HttpResponse.bytes(status: HttpStatus, content: Bytes, content_type: String): HttpResponse
```

```typescript
from vex import Bytes
from vex import HttpResponse
from vex import HttpStatus

variable response: HttpResponse = HttpResponse.bytes(status = HttpStatus.Ok, content = Bytes(value = [137, 80, 78, 71]), content_type = "image/png")
```

[Back to HttpResponse](#httpresponse)

### websocket (HttpResponse, static)

Makes a response that opens a [WebSocket](README.md#websockets), once the request asked for one. `handler` gets the [socket](#websocket), and ends with the [WebSocketClose](#websocketclose) to send. `max_message_size` is the [size](#filesize) of the largest message received, and a side silent for `ping_every` is asked whether it is still there. A `max_message_size` of 0 or a `ping_every` of 0 written in the code does not compile. The sites whose pages can connect are the `origins` of the [HttpServer](#httpserver).

Its [status](#status-httpresponse) is `HttpStatus.UpgradeRequired`, what a request that asks for no WebSocket gets. A header given with [with_header](#with_header-httpresponse), like `set-cookie`, is sent when the WebSocket opens.

<!-- skip -->
```typescript
function HttpResponse.websocket(max_message_size: FileSize, ping_every: Duration, handler: async function (socket: WebSocket): WebSocketClose): HttpResponse
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import HttpResponse
from vex import Nothing
from vex import Result
from vex import WebSocket
from vex import WebSocketClose

// Says hello, then closes, even when the hello could not be sent.
variable response: HttpResponse = HttpResponse.websocket(max_message_size = FileSize(value = 1, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds), handler = async function (socket: WebSocket): WebSocketClose {
  match await socket.send(text = "hello", within = Duration(value = 5, unit = DurationUnit.Seconds)) {
    Result.Ok -> Nothing
    Result.Error -> Nothing
  }

  return WebSocketClose(code = 1000, reason = "bye")
})
```

[Back to HttpResponse](#httpresponse)

### status (HttpResponse)

Gives the response's [HttpStatus](#httpstatus).

<!-- skip -->
```typescript
function (response: HttpResponse) status(): HttpStatus
```

[Back to HttpResponse](#httpresponse)

### headers (HttpResponse)

Gives the headers, their names in lowercase. A response a handler made holds the headers it was given, and the content type; one that [send](#send-httprequest) got holds every header the server wrote.

<!-- skip -->
```typescript
function (response: HttpResponse) headers(): Map<String, String>
```

[Back to HttpResponse](#httpresponse)

### body (HttpResponse)

Gives the body, as [Bytes](#bytes).

<!-- skip -->
```typescript
function (response: HttpResponse) body(): Bytes
```

[Back to HttpResponse](#httpresponse)

### text (HttpResponse)

Gives the body as a text, or a `NotUtf8TextError` when it is not UTF-8 or holds a byte 0.

<!-- skip -->
```typescript
function (response: HttpResponse) text(): Result<String, NotUtf8TextError>
```

[Back to HttpResponse](#httpresponse)

### json (HttpResponse)

Reads the body as JSON into the type written after the function's name, like [json (HttpRequest)](#json-httprequest), and only when its content type says it is JSON. For a service that sends JSON under another content type, read the [text](#text-httpresponse), then use [parse_json](#parse_json-string). The status is not looked at: a 404 whose body is JSON is read too, so check [status](#status-httpresponse) first when it matters.

<!-- skip -->
```typescript
function (response: HttpResponse) json<T>(): Result<T, JsonBodyError>
```

```typescript
from vex import HttpResponse
from vex import HttpStatus
from vex import Integer
from vex import JsonBodyError
from vex import List
from vex import Result

variable response: HttpResponse = HttpResponse.json(status = HttpStatus.Ok, content = [1, 2, 3])

// Result.Ok(value = [1, 2, 3])
variable numbers: Result<List<Integer>, JsonBodyError> = response.json<List<Integer>>()
```

[Back to HttpResponse](#httpresponse)

### with_header (HttpResponse)

Gives the response with one header more, or with a new value for that header, like `HttpHeader.ContentType`. Fails with an `InvalidHeaderError` like [with_header (HttpRequest)](#with_header-httprequest).

<!-- skip -->
```typescript
function (response: HttpResponse) with_header(name: HttpHeader, value: String): Result<HttpResponse, InvalidHeaderError>
```

```typescript
from vex import HttpHeader
from vex import HttpResponse
from vex import HttpStatus
from vex import InvalidHeaderError
from vex import Result

variable response: HttpResponse = HttpResponse.text(status = HttpStatus.Ok, content = "hello")

// Result.Ok, with the header cache-control: no-store.
variable fresh: Result<HttpResponse, InvalidHeaderError> = response.with_header(name = HttpHeader.CacheControl, value = "no-store")
```

[Back to HttpResponse](#httpresponse)

[Back to Standard library](#standard-library)

## HttpMethod

An enumerable of the methods: `HttpMethod.Get`, `Head`, `Post`, `Put`, `Patch`, `Delete` and `Options`. The server answers another method with a 501.

[Back to Standard library](#standard-library)

## HttpStatus

An enumerable of the status codes that end a request, all those of the [official list](https://www.iana.org/assignments/http-status-codes/http-status-codes.xhtml): `Ok` (200), `Created` (201), `Accepted` (202), `NonAuthoritativeInformation` (203), `NoContent` (204), `ResetContent` (205), `PartialContent` (206), `MultiStatus` (207), `AlreadyReported` (208), `ImUsed` (226), `MultipleChoices` (300), `MovedPermanently` (301), `Found` (302), `SeeOther` (303), `NotModified` (304), `UseProxy` (305), `TemporaryRedirect` (307), `PermanentRedirect` (308), `BadRequest` (400), `Unauthorized` (401), `PaymentRequired` (402), `Forbidden` (403), `NotFound` (404), `MethodNotAllowed` (405), `NotAcceptable` (406), `ProxyAuthenticationRequired` (407), `RequestTimeout` (408), `Conflict` (409), `Gone` (410), `LengthRequired` (411), `PreconditionFailed` (412), `ContentTooLarge` (413), `UriTooLong` (414), `UnsupportedMediaType` (415), `RangeNotSatisfiable` (416), `ExpectationFailed` (417), `ImATeapot` (418), `MisdirectedRequest` (421), `UnprocessableContent` (422), `Locked` (423), `FailedDependency` (424), `TooEarly` (425), `UpgradeRequired` (426), `PreconditionRequired` (428), `TooManyRequests` (429), `RequestHeaderFieldsTooLarge` (431), `UnavailableForLegalReasons` (451), `InternalServerError` (500), `NotImplemented` (501), `BadGateway` (502), `ServiceUnavailable` (503), `GatewayTimeout` (504), `HttpVersionNotSupported` (505), `VariantAlsoNegotiates` (506), `InsufficientStorage` (507), `LoopDetected` (508), `NotExtended` (510) and `NetworkAuthenticationRequired` (511).

A server can answer with a code that is not in this list, like 299 or 520. A response that [send](#send-httprequest) got with such a code has the first status of its class, as [the HTTP standard](https://www.rfc-editor.org/rfc/rfc9110#section-15) asks: `Ok` (200) for 200 to 299, `MultipleChoices` (300) for 300 to 399, `BadRequest` (400) for 400 to 499, and `InternalServerError` (500) for 500 to 599. Its [code](#code-httpstatus) is then the one of this status, not the one the server wrote.

- [code (HttpStatus)](#code-httpstatus)

### code (HttpStatus)

Gives the status's number.

<!-- skip -->
```typescript
function (status: HttpStatus) code(): Integer
```

```typescript
from vex import HttpStatus
from vex import Integer

// 404
variable code: Integer = HttpStatus.NotFound.code()
```

[Back to HttpStatus](#httpstatus)

[Back to Standard library](#standard-library)

## HttpHeader

An enumerable of the headers a program can give with [with_header](#with_header-httprequest): `Accept` (`accept`), `AcceptLanguage` (`accept-language`), `AccessControlAllowCredentials` (`access-control-allow-credentials`), `AccessControlAllowHeaders` (`access-control-allow-headers`), `AccessControlAllowMethods` (`access-control-allow-methods`), `AccessControlAllowOrigin` (`access-control-allow-origin`), `AccessControlExposeHeaders` (`access-control-expose-headers`), `AccessControlMaxAge` (`access-control-max-age`), `Allow` (`allow`), `Authorization` (`authorization`), `CacheControl` (`cache-control`), `ContentDisposition` (`content-disposition`), `ContentEncoding` (`content-encoding`), `ContentLanguage` (`content-language`), `ContentSecurityPolicy` (`content-security-policy`), `ContentType` (`content-type`), `Cookie` (`cookie`), `ETag` (`etag`), `Expires` (`expires`), `IfMatch` (`if-match`), `IfModifiedSince` (`if-modified-since`), `IfNoneMatch` (`if-none-match`), `LastModified` (`last-modified`), `Link` (`link`), `Location` (`location`), `Origin` (`origin`), `Referer` (`referer`), `ReferrerPolicy` (`referrer-policy`), `RetryAfter` (`retry-after`), `SetCookie` (`set-cookie`), `StrictTransportSecurity` (`strict-transport-security`), `UserAgent` (`user-agent`), `Vary` (`vary`), `WwwAuthenticate` (`www-authenticate`), `XContentTypeOptions` (`x-content-type-options`) and `XFrameOptions` (`x-frame-options`).

Those that the server or the client writes itself, like `content-length` and `connection`, are not there. Headers with another name come later.

[Back to Standard library](#standard-library)

## FormFile

A file sent by a [form](README.md#forms):

- `sent_name`: its name, as the client wrote it. Browsers write a `"` in it as `%22`, and nothing tells it from a real `%22`, so it stays;
- `sent_type`: the type the client says it has, like `image/png`, or `Maybe.None` when it says none;
- `content`: its [Bytes](README.md#raw-bytes).

The name and the type can lie: do not use the name as a path, nor trust the type.

A program can make one, to test a function that takes it:

```typescript
from vex import FormFile
from vex import Maybe

variable photo: FormFile = FormFile(sent_name = "photo.png", sent_type = Maybe.Some(value = "image/png"), content = "not a real photo".to_bytes())
```

[Back to Standard library](#standard-library)

## WebSocket

A WebSocket is an open connection carrying messages both ways, given to the handler of [HttpResponse.websocket](#websocket-httpresponse-static) on a server, or of [open](#open-websocketrequest) on a client: see [WebSockets](README.md#websockets). It can be given to functions and to spawned tasks, and used by several at once.

- [receive (WebSocket)](#receive-websocket)
- [send (WebSocket)](#send-websocket)
- [send_bytes (WebSocket)](#send_bytes-websocket)
- [close (WebSocket)](#close-websocket)

### receive (WebSocket)

Waits for the next message, up to `within`. Fails with a [WebSocketError](README.md#websocket-errors): a `TimeoutError` once no message came within that time, which leaves the socket usable, or the error saying why the socket is closed.

<!-- skip -->
```typescript
async function (socket: WebSocket) receive(within: Duration = Duration(value = 1, unit = DurationUnit.Hours)): Result<WebSocketMessage, WebSocketError>
```

[Back to WebSocket](#websocket)

### send (WebSocket)

Sends a text, and waits until the system took it, up to `within`. Messages of several tasks are sent one after the other, never mixed. Fails with a [WebSocketError](README.md#websocket-errors): a `TimeoutError` once the time is over, which cuts the connection, or the error saying why the socket is closed. `Result.Ok` does not say that the other side read the message.

<!-- skip -->
```typescript
async function (socket: WebSocket) send(text: String, within: Duration): Result<Nothing, WebSocketError>
```

[Back to WebSocket](#websocket)

### send_bytes (WebSocket)

Sends [Bytes](#bytes), like [send](#send-websocket) does a text.

<!-- skip -->
```typescript
async function (socket: WebSocket) send_bytes(bytes: Bytes, within: Duration): Result<Nothing, WebSocketError>
```

[Back to WebSocket](#websocket)

### close (WebSocket)

Closes the socket, with a code and a reason like those of a [WebSocketClose](#websocketclose), without waiting for the other side to answer. A message not received yet is dropped, and every task waiting on the socket gets a `WebSocketClosedError`. Closing a closed socket does nothing. The other side has 5 seconds to answer, then the connection ends anyway.

<!-- skip -->
```typescript
async function (socket: WebSocket) close(code: Integer, reason: String): Nothing
```

[Back to WebSocket](#websocket)

[Back to Standard library](#standard-library)

## WebSocketMessage

What [receive](#receive-websocket) gives: a [union](README.md#unions) of `WebSocketText`, with a field `text`, a [String](#string), and `WebSocketBytes`, with a field `bytes`, [Bytes](#bytes). All three are imported from `vex`. A text holding a byte 0, which no String holds, closes the socket like one that is not UTF-8.

```typescript
from vex import Integer
from vex import WebSocketBytes
from vex import WebSocketMessage
from vex import WebSocketText

variable message: WebSocketMessage = WebSocketText(text = "hello")

// 5
variable size: Integer = match message {
  WebSocketText -> message.text.to_bytes().length()
  WebSocketBytes -> message.bytes.length()
}
```

[Back to Standard library](#standard-library)

## WebSocketText

A text that came through a [WebSocket](#websocket), in its field `text`. It is one of the two types of [WebSocketMessage](#websocketmessage).

[Back to Standard library](#standard-library)

## WebSocketBytes

Raw data that came through a [WebSocket](#websocket), in its field `bytes`. It is one of the two types of [WebSocketMessage](#websocketmessage).

[Back to Standard library](#standard-library)

## WebSocketClose

What the handler of a [WebSocket](README.md#websockets) returns: `WebSocketClose(code =, reason =)`, the code and the reason sent to the other side. The code is written in the code of the program, and checked when compiling:

- 1000 for a normal end, 1001 when leaving, 1008 for a rule of yours that was broken, 1011 for an error of the program;
- 1002, 1003, 1007, 1009, 1010, 1012, 1013 and 1014, with the meaning the protocol gives them;
- 3000 to 3999 for libraries, and 4000 to 4999 for your own.

The reason is a short text for the other side, up to 123 bytes. A longer one written in the code does not compile; one known only while running is cut, between two symbols.

```typescript
from vex import WebSocketClose

variable full: WebSocketClose = WebSocketClose(code = 4001, reason = "The room is full.")
```

[Back to Standard library](#standard-library)

## WebSocketRequest

Where a client opens a [WebSocket](README.md#websockets), a [Url](#url) that starts with `ws://` or `wss://`, and the settings of that socket: `max_message_size`, a [FileSize](#filesize), for the messages it receives, and `ping_every`, how long the server may stay silent before it is asked whether it is still there. Both are checked when compiling, once written in the code. A fourth field, `tls`, says which certificates it trusts with `wss://`. It may be left out, and is then `Tls.system()`: see [TLS](README.md#tls).

```typescript
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import WebSocketRequest

variable request: WebSocketRequest = WebSocketRequest(url = "ws://localhost:8080/chat".to_url(), max_message_size = FileSize(value = 64, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds))
```

- [open (WebSocketRequest)](#open-websocketrequest)

### open (WebSocketRequest)

Connects to the server, up to `within`, then runs `handler` with the open socket, and gives what it returned, of any type `T`, once the socket is closed. A socket still open then is closed with the code 1000, and the server has 5 seconds to answer. Fails with a `WebSocketConnectError` when no socket was opened: see [WebSocket errors](README.md#websocket-errors).

<!-- skip -->
```typescript
async function (request: WebSocketRequest) open(within: Duration, handler: async function (socket: WebSocket): T): Result<T, WebSocketConnectError>
```

```typescript
from vex import Boolean
from vex import Duration
from vex import DurationUnit
from vex import FileSize
from vex import FileSizeUnit
from vex import Result
from vex import WebSocket
from vex import WebSocketConnectError
from vex import WebSocketRequest

variable request: WebSocketRequest = WebSocketRequest(url = "ws://localhost:8080/chat".to_url(), max_message_size = FileSize(value = 64, unit = FileSizeUnit.KiloBytes), ping_every = Duration(value = 30, unit = DurationUnit.Seconds))

// Whether the text was sent, or a ConnectionRefusedError when nothing listens on port 8080.
variable sent: Result<Boolean, WebSocketConnectError> = await request.open(within = Duration(value = 5, unit = DurationUnit.Seconds), handler = async function (socket: WebSocket): Boolean {
  return match await socket.send(text = "hello", within = Duration(value = 5, unit = DurationUnit.Seconds)) {
    Result.Ok -> Boolean.True
    Result.Error -> Boolean.False
  }
})
```

[Back to WebSocketRequest](#websocketrequest)

[Back to Standard library](#standard-library)

## WebSocketRoom

The [WebSockets](README.md#websockets) that hear each other: see [Rooms](README.md#rooms). `WebSocketRoom(capacity =)` makes an empty one. The capacity is how many texts can wait in the room for the sockets that read slowly, all of them together: a number written in the code, at least 1. A room goes anywhere, like in a field, in an anonymous function or to a spawned task: it is always the same room.

```typescript
from vex import WebSocketRoom

variable room: WebSocketRoom = WebSocketRoom(capacity = 64)
```

- [join (WebSocketRoom)](#join-websocketroom)
- [broadcast (WebSocketRoom)](#broadcast-websocketroom)

### join (WebSocketRoom)

Puts the socket in the room until it closes, and gives each text it sends to `on_message`. When that gives a [WebSocketClose](#websocketclose), the socket leaves the room, and `join` gives it, for the handler to return. Fails with a [WebSocketError](README.md#websocket-errors) saying why the socket closed, like when the person left. The parameter of `on_message` is always named `text`.

<!-- skip -->
```typescript
async function (room: WebSocketRoom) join(socket: WebSocket, on_message: async function (text: String): Maybe<WebSocketClose>): Result<WebSocketClose, WebSocketError>
```

[Back to WebSocketRoom](#websocketroom)

### broadcast (WebSocketRoom)

Sends a text to every socket in the room, but those of `except`: `List<WebSocket>()` leaves out nobody. It waits for no one, and does nothing in an empty room. A socket that cannot take the text yet gets it later. When `capacity` texts wait already, the sockets still waiting for the oldest one are cut first.

<!-- skip -->
```typescript
async function (room: WebSocketRoom) broadcast(text: String, except: List<WebSocket>): Nothing
```

[Back to WebSocketRoom](#websocketroom)

[Back to Standard library](#standard-library)

## Stop

A Stop says when an [HTTP server](README.md#http-server) stops. `Stop()` makes one that a program fires with [now](#now-stop), like a test does.

```typescript
from vex import Stop

variable stop: Stop = Stop()
```

- [on_signal (Stop)](#on_signal-stop)
- [now (Stop)](#now-stop)

### on_signal (Stop)

Gives a Stop fired by Ctrl-C, SIGTERM or SIGHUP. Once its servers stopped, the program stops by that signal: see [Tasks](README.md#tasks).

<!-- skip -->
```typescript
function Stop.on_signal(): Stop
```

[Back to Stop](#stop)

### now (Stop)

Fires the Stop: each server it stops stops accepting, and lets the requests in progress finish for up to its `stop_timeout`, then its `serve` gives `Result.Ok`. `now` itself does not wait: await the `serve` for that.

<!-- skip -->
```typescript
async function (stop: Stop) now(): Nothing
```

[Back to Stop](#stop)

[Back to Standard library](#standard-library)

## Tls

Which certificates a program trusts, to open a safe connection: see [TLS](README.md#tls). A `Tls` goes anywhere, like in a field or to a spawned task, and any number of connections can share it.

- [system (Tls)](#system-tls)
- [trusting (Tls)](#trusting-tls)

> [!NOTE]
> A Tls cannot be compared, and has no text and no JSON form.

### system (Tls)

Trusts the certificates that the computer trusts, where OpenSSL finds them. They are read once, at the first connection.

<!-- skip -->
```typescript
function Tls.system(): Tls
```

```typescript
from vex import Tls

variable tls: Tls = Tls.system()
```

- **On Linux**, the package `ca-certificates` gives them. Many small containers do not have it.
- **On a Mac**, they come with the OpenSSL of Homebrew.
- The variables `SSL_CERT_FILE` and `SSL_CERT_DIR` say where to find others, as for every program that uses OpenSSL.

[Back to Tls](#tls)

### trusting (Tls)

Trusts only the certificates of a text, and not those of the computer. The text is in the PEM form, the usual one, with one certificate or more. Fails with an `InvalidCertificateError` when the text has no certificate, when one of them is damaged, or when it holds something else, like a private key.

<!-- skip -->
```typescript
function Tls.trusting(certificates: String): Result<Tls, InvalidCertificateError>
```

```typescript
from vex import InvalidCertificateError
from vex import Result
from vex import Tls

// Result.Error: "There is no certificate in the text: one starts with -----BEGIN CERTIFICATE-----."
variable tls: Result<Tls, InvalidCertificateError> = Tls.trusting(certificates = "db.example.com")
```

- **Each certificate is trusted for itself**, whoever signed it: that of an authority, for every server it signs, or that of one server.
- **What is written between the certificates is left out**: files often have comments there.

[Back to Tls](#tls)

[Back to Standard library](#standard-library)

## Port

Where a program listens or connects on a computer: a number from 1 to 65535. An [HttpServer](#httpserver), a [Tcp](#tcp) and a [PostgreSqlConnection](#postgresqlconnection) take one.

<!-- skip -->
```typescript
type Port {
  value: Integer
}
```

Like a type that [checks its values](README.md#check-at-instantiation-new), a Port written in the code is checked while compiling, so it gives the Port directly: `Port(value = 70000)` does not compile. One with a number known only while running gives a Result, with an `InvalidPortError` when it is not a port:

```typescript
from vex import ConversionError
from vex import Integer
from vex import InvalidPortError
from vex import Port
from vex import Result
from vex import String

union PortTextError {
  ConversionError
  InvalidPortError
}

variable web: Port = Port(value = 443)

function (text: String) read_port(): Result<Port, PortTextError> {
  variable number: Integer = try text.to_integer()

  return Port(value = number)
}
```

- **An Integer is never converted**: `port = 8080` does not compile, and the message says to write `port = Port(value = 8080)`.
- **Port 0 is refused.** For the computer, it means "any free port", and the program would not know which one it got.
- **It says nothing about what listens there**, nor whether your program may use it: see `PortInUseError` and `PortPermissionError` in [HTTP errors](README.md#http-errors).
- **In JSON, it is a number.** In a database, it is not the type of a column: read an `Integer`, then make the `Port`.

- [to_string (Port)](#to_string-port)

### to_string (Port)

Gives the number as a text. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (port: Port) to_string(): String
```

```typescript
from vex import Port
from vex import String

variable port: Port = Port(value = 8080)

// http://localhost:8080
variable address: String = "http://localhost:${port}"
```

[Back to Port](#port)

[Back to Standard library](#standard-library)

## Url

Where a request goes, where to connect, or the site of a page: see [URLs](README.md#urls). An [HttpRequest](#httprequest), a [WebSocketRequest](#websocketrequest), the `origins` of an [HttpServer](#httpserver), a [Tcp](#tcp) and a [PostgreSqlConnection](#postgresqlconnection) take one.

It is made from its parts, or read from a whole text with [to_url](#to_url-string). These are arguments, not fields: a Url keeps its text, and the functions below read it.

<!-- skip -->
```typescript
type Url {
  scheme: UrlScheme
  base: String
  domain: Maybe<Domain> = Maybe.None
  port: Maybe<Port> = Maybe.None
  path: UrlPath = UrlPath.root()
  query: Map<String, String> = Map<String, String>()
}
```

```typescript
from vex import Domain
from vex import InvalidUrlError
from vex import Maybe
from vex import Result
from vex import String
from vex import Url
from vex import UrlPath
from vex import UrlScheme

// https://example.com/books?page=2
variable books: Url = Url(
  scheme = UrlScheme.Https,
  base = "example",
  domain = Maybe.Some(value = Domain.Com),
  path = UrlPath(segments = ["books"]),
  query = ["page": "2"]
)

// The same, from its text
variable same: Url = "https://example.com/books?page=2".to_url()

// Known only when the program runs: a Result.
function (host: String) site(): Result<Url, InvalidUrlError> {
  return Url(scheme = UrlScheme.Https, base = host)
}
```

- **It gives the Url directly when everything is written in the code**, and a Result otherwise, like a type that [checks its values](README.md#check-at-instantiation-new).
- **`base` is only a host**: a scheme, a port, a path or a `@` inside is an `InvalidUrlError`, so it never changes the rest of the URL. An IPv6 address is written without its brackets, like `::1`.
- **`domain`, `port`, `path` and `query` can be left out.** The URL then says nothing of them, but a `tcp://` always has a port.
- **The path is a [UrlPath](#urlpath)**, and the query is written like by [with_query](#with_query-url).

- [scheme (Url)](#scheme-url)
- [host (Url)](#host-url)
- [port (Url)](#port-url)
- [path (Url)](#path-url)
- [query (Url)](#query-url)
- [with_port (Url)](#with_port-url)
- [with_path (Url)](#with_path-url)
- [with_query (Url)](#with_query-url)
- [to_string (Url)](#to_string-url)

### scheme (Url)

Gives how the URL starts, a [UrlScheme](#urlscheme).

<!-- skip -->
```typescript
function (url: Url) scheme(): UrlScheme
```

```typescript
from vex import UrlScheme

// UrlScheme.Https
variable scheme: UrlScheme = "https://example.com/books".to_url().scheme()
```

[Back to Url](#url)

### host (Url)

Gives the name or the address of the server, as it is written, with its base and its domain together. An IPv6 address comes without its brackets.

<!-- skip -->
```typescript
function (url: Url) host(): String
```

```typescript
from vex import String

// "example.com"
variable host: String = "https://example.com:8443/books".to_url().host()

// "::1"
variable address: String = "http://[::1]:8080".to_url().host()
```

[Back to Url](#url)

### port (Url)

Gives the [Port](#port) of the URL. When it says none, it is the one that every client uses then: 80 for `http://` and `ws://`, 443 for `https://` and `wss://`.

<!-- skip -->
```typescript
function (url: Url) port(): Port
```

```typescript
from vex import Port

// 443
variable port: Port = "https://example.com/books".to_url().port()
```

[Back to Url](#url)

### path (Url)

Gives the path, as a [UrlPath](#urlpath). A URL with no path gives `/`.

A path is always written the same way there, so `/a:b` and `/a%3Ab` are equal. The text of the URL does not change.

<!-- skip -->
```typescript
function (url: Url) path(): UrlPath
```

```typescript
from vex import List
from vex import String
from vex import UrlPath

// /books/Dune%20Messiah
variable path: UrlPath = "https://example.com/books/Dune%20Messiah?page=2".to_url().path()

// ["books", "Dune Messiah"]
variable segments: List<String> = path.segments()
```

[Back to Url](#url)

### query (Url)

Gives the parameters after the `?`, with what `%` stands for. A `+` is a space there. A parameter without a `=` has an empty text. Fails with a `DuplicateKeyError` when a name comes twice, since a [Map](#map) holds it once.

<!-- skip -->
```typescript
function (url: Url) query(): Result<Map<String, String>, DuplicateKeyError>
```

```typescript
from vex import DuplicateKeyError
from vex import Map
from vex import Result
from vex import String

// Result.Ok, with ["title": "Dune Messiah", "page": "2"]
variable query: Result<Map<String, String>, DuplicateKeyError> = "https://example.com/books?title=Dune%20Messiah&page=2".to_url().query()
```

[Back to Url](#url)

### with_port (Url)

Gives the same URL with this [Port](#port), always written, also when it is 80 or 443.

<!-- skip -->
```typescript
function (url: Url) with_port(port: Port): Url
```

```typescript
from vex import Port
from vex import Url

// https://example.com:8443/books
variable books: Url = "https://example.com/books".to_url().with_port(port = Port(value = 8443))
```

[Back to Url](#url)

### with_path (Url)

Gives the same URL with another path, which replaces the first one. It takes a [UrlPath](#urlpath), so a value stays one segment. [UrlPath.root()](#root-urlpath-static) writes no path.

<!-- skip -->
```typescript
function (url: Url) with_path(path: UrlPath): Url
```

```typescript
from vex import String
from vex import Url
from vex import UrlPath

variable title: String = "AC/DC"

// https://example.com/books/AC%2FDC
variable book: Url = "https://example.com".to_url().with_path(path = UrlPath(segments = ["books", title]))

// https://example.com
variable home: Url = book.with_path(path = UrlPath.root())
```

[Back to Url](#url)

### with_query (Url)

Gives the same URL with other parameters, which replace the first ones. The names and the values are written with `%`, so a `&` or a `=` stays inside its value. An empty map leaves no parameter.

<!-- skip -->
```typescript
function (url: Url) with_query(values: Map<String, String>): Url
```

```typescript
from vex import Url

// https://example.com/books?title=Dune%20Messiah&page=2
variable search: Url = "https://example.com/books".to_url().with_query(values = ["title": "Dune Messiah", "page": "2"])
```

[Back to Url](#url)

### to_string (Url)

Gives the text of the URL, as it was written. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (url: Url) to_string(): String
```

```typescript
from vex import String
from vex import Url

variable books: Url = "https://example.com/books".to_url()

// Read https://example.com/books
variable line: String = "Read ${books}"
```

[Back to Url](#url)

[Back to Standard library](#standard-library)

## UrlPath

The path of a URL, like `/books/new`: what comes after the host, and before the `?`. It is made from its segments, which are what is between two `/`. A segment always stays one: its spaces, its accents and its `/` are written with `%`.

<!-- skip -->
```typescript
type UrlPath {
  segments: List<String>
}
```

So a link made with a value leads where the code says, whatever the value is:

```typescript
from vex import String
from vex import UrlPath

function (title: String) link(): String {
  variable path: UrlPath = UrlPath(segments = ["books", title])

  return "<a href='${path}'>Read it</a>"
}

// <a href='/books/AC%2FDC'>Read it</a>
variable link: String = "AC/DC".link()
```

- **Making one never fails**, so there is no [Result](README.md#results) to handle. The path `/` is [UrlPath.root()](#root-urlpath-static).
- **A mistake written in the code does not compile**, and the message says what to write:
  - `["books/new"]`, since a segment has no `/`: write `["books", "new"]`;
  - `["books", "", "new"]`, which has nothing between two `/`;
  - `["books", ".."]`, which would not lead to the folder above;
  - `["caf%C3%A9"]`, which would be written twice: write `["café"]`.
- **The same text in a variable compiles**, and is written with `%`. This is how to write a name that has a `/`, like `AC/DC`.
- **An empty text at the end of the list** gives a path that ends with `/`: `["books", ""]` is `/books/`, which is not the same path as `/books`. So look at an id that comes from a user: when it is empty, `["books", id]` gives `/books/`.
- **`..` can still lead to the folder above.** In a value, it is written `%2E%2E`, but many servers read that as `..` too.
- **Two paths are equal when their segments are.** `/a%2Fb` has one segment and `/a/b` has two, so they are not equal.
- **It is not a [Path](#path)**, which is for files.
- **It has no form in JSON, and is not the type of a column** in a database: write its `to_string()`.
- **It is used wherever a path goes**: [request.path()](#path-httprequest) and [url.path()](#path-url) give one, and [with_path](#with_path-url) and the [open_to_every_site](README.md#requests-from-other-sites) of a server take one.

- [root (UrlPath, static)](#root-urlpath-static)
- [segments (UrlPath)](#segments-urlpath)
- [starts_with (UrlPath)](#starts_with-urlpath)
- [to_string (UrlPath)](#to_string-urlpath)

### root (UrlPath, static)

Gives the path `/`, which has no segment. An empty list written in the code does not compile, since nobody sees `/` in it. A list that is empty while running gives this path too.

<!-- skip -->
```typescript
function UrlPath.root(): UrlPath
```

```typescript
from vex import UrlPath

// /
variable home: UrlPath = UrlPath.root()
```

[Back to UrlPath](#urlpath)

### segments (UrlPath)

Gives what is between the `/`, as plain texts: a space is a space, and no longer `%20`. The path `/` gives an empty list, and a path that ends with `/` gives an empty text at the end.

<!-- skip -->
```typescript
function (path: UrlPath) segments(): List<String>
```

```typescript
from vex import List
from vex import String
from vex import UrlPath

variable title: String = "AC/DC"
variable path: UrlPath = UrlPath(segments = ["books", title])

// ["books", "AC/DC"]
variable segments: List<String> = path.segments()
```

[Back to UrlPath](#urlpath)

### starts_with (UrlPath)

Gives `Boolean.True` when the first segments are those of the other path. It compares whole segments: `/books/42` starts with `/books`, but `/bookshop` does not. Every path starts with `/`.

<!-- skip -->
```typescript
function (path: UrlPath) starts_with(value: UrlPath): Boolean
```

```typescript
from vex import Boolean
from vex import UrlPath

variable books: UrlPath = UrlPath(segments = ["books"])

// Boolean.True
variable is_below: Boolean = UrlPath(segments = ["books", "42"]).starts_with(value = books)

// Boolean.False
variable is_shop: Boolean = UrlPath(segments = ["bookshop"]).starts_with(value = books)
```

[Back to UrlPath](#urlpath)

### to_string (UrlPath)

Gives the path as it is in a URL, with what is written with `%`. It has no space, no line break and no quote, so it goes in a link, in a header or in a log as it is. Inside `"${...}"`, it is called for you.

<!-- skip -->
```typescript
function (path: UrlPath) to_string(): String
```

```typescript
from vex import String
from vex import UrlPath

// "/books/Dune%20Messiah"
variable text: String = UrlPath(segments = ["books", "Dune Messiah"]).to_string()
```

[Back to UrlPath](#urlpath)

[Back to Standard library](#standard-library)

## UrlScheme

How a [Url](#url) starts.

<!-- skip -->
```typescript
enumerable UrlScheme {
  Http
  Https
  Ws
  Wss
  Tcp
  PostgreSql
}
```

| Variant | Starts with | Taken by | Port left out |
|---|---|---|---|
| `Http` | `http://` | [HttpRequest](#httprequest), and `origins` | 80 |
| `Https` | `https://` | [HttpRequest](#httprequest), and `origins` | 443 |
| `Ws` | `ws://` | [WebSocketRequest](#websocketrequest) | 80 |
| `Wss` | `wss://` | [WebSocketRequest](#websocketrequest) | 443 |
| `Tcp` | `tcp://` | [Tcp](#tcp) | an error |
| `PostgreSql` | `postgresql://` | [PostgreSqlConnection](#postgresqlconnection) | 5432 |

`tcp://` and `postgresql://` do not say whether TLS is used: [secure](#secure-tcpconnection) and the field `tls` do.

```typescript
from vex import Boolean
from vex import UrlScheme

// Whether the scheme alone says that nobody on the way can read what is sent.
function (scheme: UrlScheme) is_safe(): Boolean {
  return match scheme {
    UrlScheme.Https
    UrlScheme.Wss -> Boolean.True
    UrlScheme.Http
    UrlScheme.Ws
    UrlScheme.Tcp
    UrlScheme.PostgreSql -> Boolean.False
  }
}

// Boolean.True
variable safe: Boolean = "https://example.com".to_url().scheme().is_safe()
```

[Back to Standard library](#standard-library)

## Domain

What a host ends with, like `Domain.Com` for `example.com`. An enumerable with the 1,435 domains of the [list of IANA](https://data.iana.org/TLD/tlds-alpha-by-domain.txt). A variant is the domain with a capital and without `-`: `fr` is `Domain.Fr`, and `xn--fiqs8s` is `Domain.Xnfiqs8s`.

```typescript
from vex import Domain
from vex import Maybe
from vex import Url
from vex import UrlScheme

// https://example.co.uk
variable shop: Url = Url(scheme = UrlScheme.Https, base = "example.co", domain = Maybe.Some(value = Domain.Uk))
```

- **The list comes with `vexc`**, from 31 December 2026. A newer `vexc` brings the new domains, and keeps those that IANA removes.
- **[to_url](#to_url-string) takes any domain**, so a new one can be used before `vexc` knows it.

[Back to Standard library](#standard-library)

## Tcp

A place to connect to, from its [Url](#url): `Tcp(url = "tcp://localhost:6379".to_url())`. The host is a name or an address, and the port is always there. It only says where: nothing is opened before [connect](#connect-tcp). See [Tcp](README.md#tcp).

- [connect (Tcp)](#connect-tcp)

### connect (Tcp)

Opens a connection. When the host has several addresses, they are tried one after the other. Fails with a [TcpConnectError](README.md#tcp-errors).

<!-- skip -->
```typescript
async function (tcp: Tcp) connect(within: Duration): Result<TcpConnection, TcpConnectError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Result
from vex import Tcp
from vex import TcpConnectError
from vex import TcpConnection

variable opened: Result<TcpConnection, TcpConnectError> = await Tcp(url = "tcp://localhost:6379".to_url()).connect(within = Duration(value = 5, unit = DurationUnit.Seconds))
```

[Back to Tcp](#tcp)

[Back to Standard library](#standard-library)

## TcpConnection

An open connection, given by [connect](#connect-tcp). It can go anywhere, like in a field or to a spawned task, and closes after its last use. See [Tcp](README.md#tcp).

- [send (TcpConnection)](#send-tcpconnection)
- [receive (TcpConnection)](#receive-tcpconnection)
- [receive_exactly (TcpConnection)](#receive_exactly-tcpconnection)
- [receive_until (TcpConnection)](#receive_until-tcpconnection)
- [secure (TcpConnection)](#secure-tcpconnection)

> [!NOTE]
> A TcpConnection cannot be compared, and has no text and no JSON form.

### send (TcpConnection)

Sends the bytes, and ends once the system took them all: the other side may not have read them yet. When several tasks send, each one waits for its turn. Fails with a [TcpError](README.md#tcp-errors). Past `within`, the connection is cut.

<!-- skip -->
```typescript
async function (connection: TcpConnection) send(bytes: Bytes, within: Duration): Result<Nothing, TcpError>
```

[Back to TcpConnection](#tcpconnection)

### receive (TcpConnection)

Gives what came, as soon as something did: at least one byte, and at most 64 KB. Gives `Maybe.None` once the other side ended the connection. Fails with a [TcpError](README.md#tcp-errors).

<!-- skip -->
```typescript
async function (connection: TcpConnection) receive(within: Duration): Result<Maybe<Bytes>, TcpError>
```

This reads everything until the end:

```typescript
from vex import Bytes
from vex import Duration
from vex import DurationUnit
from vex import Maybe
from vex import Result
from vex import TcpConnection
from vex import TcpError

type Reader {
  connection: TcpConnection
}

async function (reader: Reader) all(before: Bytes): Result<Bytes, TcpError> {
  variable came: Maybe<Bytes> = try await reader.connection.receive(within = Duration(value = 5, unit = DurationUnit.Seconds))

  return match came {
    Maybe.Some(bytes: Bytes) -> {
      return again await reader.all(before = before.append(value = bytes))
    }
    Maybe.None -> Result.Ok(value = before)
  }
}
```

[Back to TcpConnection](#tcpconnection)

### receive_exactly (TcpConnection)

Waits for `length` bytes, and gives them. What comes after them stays for the next call. Fails with a [TcpError](README.md#tcp-errors), and what came stays for the next call too.

<!-- skip -->
```typescript
async function (connection: TcpConnection) receive_exactly(length: Integer, within: Duration): Result<Bytes, TcpError>
```

[Back to TcpConnection](#tcpconnection)

### receive_until (TcpConnection)

Waits for a byte, from 0 to 255, and gives everything up to it, this byte included. `10` ends a line, for example. What comes after it stays for the next call. Fails with a [TcpError](README.md#tcp-errors), and what came stays for the next call too. When the byte is not in the first `max_size` bytes, it is a `ResponseTooLargeError`, so a server cannot fill the memory.

<!-- skip -->
```typescript
async function (connection: TcpConnection) receive_until(byte: Integer, within: Duration, max_size: FileSize): Result<Bytes, TcpError>
```

[Back to TcpConnection](#tcpconnection)

### secure (TcpConnection)

Starts [TLS](README.md#tls), and gives the connection to use from there. The certificate must be for the host of the [Tcp](#tcp). Fails with a [TlsError](README.md#tls-errors).

<!-- skip -->
```typescript
async function (connection: TcpConnection) secure(tls: Tls, within: Duration): Result<TcpConnection, TlsError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Result
from vex import Tcp
from vex import TcpConnectError
from vex import TcpConnection
from vex import Tls
from vex import TlsError

union OpenError {
  TcpConnectError
  TlsError
}

type Mail {
  server: Tcp
}

async function (mail: Mail) open(): Result<TcpConnection, OpenError> {
  variable limit: Duration = Duration(value = 5, unit = DurationUnit.Seconds)
  variable plain: TcpConnection = try await mail.server.connect(within = limit)

  return Result.Ok(value = try await plain.secure(tls = Tls.system(), within = limit))
}
```

- **The first connection cannot be used any more**: each call on it gives an error.
- **When TLS does not start, the connection is closed**, so nothing goes on in plain text by mistake.
- **Bytes that came before TLS and were not received are refused**: anybody on the way could have added them.
- **While another task sends or receives**, it gives a `ConnectionBusyError`, and the connection stays as it was.

[Back to TcpConnection](#tcpconnection)

[Back to Standard library](#standard-library)

## JSON

A JSON text is read into your own types, and a value is written back as JSON, with nothing in between: `text.parse_json<Book>()` reads, `book.to_json()` writes. The body of an HTTP request or response is read the same way, with [`request.json<Book>()`](#json-httprequest) and [`response.json<Book>()`](#json-httpresponse). The compiler writes the reading and the writing of each type itself, from its fields, so a type that JSON cannot hold does not compile, and reading never guesses.

```typescript
from vex import Decimal
from vex import Integer
from vex import JsonError
from vex import List
from vex import Maybe
from vex import Result
from vex import String

type Author {
  first_name: String json "firstName"
  born: Maybe<Integer>
}

type Book {
  title: String
  price: Decimal
  authors: List<Author>
}

variable text: String = """
  {"title": "Dune", "price": 9.99, "authors": [{"firstName": "Frank", "born": 1920}]}
  """

variable title: String = match text.parse_json<Book>() {
  Result.Ok(book: Book) -> book.title
  Result.Error(error: JsonError) -> error.message()
}
```

Each type has one JSON form, the same for reading and writing:

| Type | In JSON | Example |
|---|---|---|
| `String` | A text. | `"Dune"` |
| `Integer` | A number without a fraction or an exponent, from -9223372036854775808 to 9223372036854775807. | `1965` |
| [Port](#port) | A number from 1 to 65535. | `8080` |
| [Url](#url) | Its text. | `"https://example.com/books"` |
| `Float` | Any number. It is written with the fewest digits that read back as the same Float, always with a dot or an exponent. | `4.5`, `2.0`, `1e+300` |
| `Decimal` | Any number, read from its digits as written, so nothing is rounded: `9.90` keeps its two digits after the dot, and `1.5e2` is `150`. At most 18 digits after the dot. | `9.90` |
| `Boolean` | `true` or `false`. | `true` |
| [Date](#date), [Time](#time), [DateTime](#datetime), [Instant](#instant) | Their ISO 8601 text. | `"2026-12-28"` |
| An [enumerable](README.md#enumerables) | The name of its variant, as a text. | `"Published"` |
| `List<T>` | A list. | `["sf", "classic"]` |
| `Maybe<T>` | `null` for `Maybe.None`, otherwise its value. | `null` |
| `Map<String, T>` | An object, its keys in the map's order. | `{"2025": 120}` |
| A [type](README.md#custom-types) | An object of its fields, in the order they are declared. | `{"title": "Dune"}` |

What reading and writing do, so nothing is hidden:

- **A field's key is its name**: `title` is `"title"`. To use another key, write it after the field's type: `first_name: String json "firstName"`. It is the key for both reading and writing, and two fields never share one. A type that has no JSON form, like one with a function in a field, takes none: nothing would use it.
- **A missing field** is an error, a `JsonMissingFieldError`, unless the field is a `Maybe`: then a missing field and `null` both give `Maybe.None`.
- **A key with no field is left out**: it is read, so it must be JSON, then ignored. A service that adds a field to what it sends does not break the program.
- **A key is once per object**: an object read into a type or a `Map` with the same key twice gives a `JsonDuplicateKeyError`, instead of keeping one of the two values. The objects of keys left out are not checked.
- **Texts**: every escape of JSON is read, `\u00e9` and the surrogate pairs of `\ud83d\ude00` too. `\u0000` is refused, since a Vex text never holds the byte 0. Writing escapes `"`, `\` and the control characters, and writes every other character as it is.
- **512 levels at most**: values nested deeper are a `JsonSyntaxError`, so no text can exhaust the program's stack.
- **Written without spaces**: `to_json()` writes no spaces and no line breaks.

Unions of types have no JSON form yet, and neither do `Map`s whose keys are not texts, a `Maybe` holding a `Maybe`, `Bytes`, `Symbol`, `Duration`, `FileSize`, `Period`, files, functions and errors. A [Secret](#secret) has none on purpose: JSON would show what it hides. A type parameter has none either: JSON needs the type itself, so generic code cannot read or write its `T`. The compiler says which field is the reason, like:

<!-- skip -->
```
Shelf has no JSON form: the field "image" of Cover is a Bytes.
```

- [parse_json (String)](#parse_json-string)
- [to_json](#to_json)

### parse_json (String)

Reads the text as JSON into the type written after the function's name. It fails with a [JsonError](README.md#jsonerror), which says where: `$` is the whole text, `.title` a key, `[2]` the place of an item in its list, like `$.authors[2].born`.

<!-- skip -->
```typescript
function (text: String) parse_json<T>(): Result<T, JsonError>
```

```typescript
from vex import Integer
from vex import JsonError
from vex import List
from vex import Result
from vex import String

variable text: String = "[1, 2, 3.5]"

// "The number 3.5 at $[2] is not an Integer: it has a fraction or an exponent."
variable message: String = match text.parse_json<List<Integer>>() {
  Result.Ok -> "read"
  Result.Error(error: JsonError) -> error.message()
}
```

[Back to JSON](#json)

### to_json

Writes the value as JSON. Every type with a JSON form has it, built in.

<!-- skip -->
```typescript
function (value: T) to_json(): String
```

```typescript
from vex import Decimal
from vex import List
from vex import String

type Product {
  name: String
  unit_price: Decimal json "unitPrice"
  tags: List<String>
}

variable tea: Product = Product(name = "Tea", unit_price = Decimal(value = 4.50), tags = ["green"])

// {"name":"Tea","unitPrice":4.50,"tags":["green"]}
variable text: String = tea.to_json()
```

[Back to JSON](#json)

[Back to Standard library](#standard-library)

[Back to Documentation](README.md#documentation)

[Back to summary](README.md#summary)

## SqlTable

A table of a database, whose columns are the fields of a type: `SqlTable<Book>`. See [SQL queries](README.md#sql-queries).

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")
```

`books.pages` is the [column](#sqlcolumn) of the field `pages`. A column holds a `String`, an `Integer`, a `Float`, a `Decimal`, a `Boolean`, `Bytes`, a `Date`, a `Time`, a `DateTime` or an `Instant`, or a `Maybe` of one of them when it can be missing.

- [where (SqlTable)](#where-sqltable)
- [order_by (SqlTable)](#order_by-sqltable)
- [select (SqlTable)](#select-sqltable)
- [insert (SqlTable)](#insert-sqltable)
- [delete_all (SqlTable)](#delete_all-sqltable)

### where (SqlTable)

Keeps the rows that match the [condition](#sqlcondition).

<!-- skip -->
```typescript
function (table: SqlTable<Table>) where(condition: SqlCondition<Table>): SqlFilter<Table>
```

[Back to SqlTable](#sqltable)

### order_by (SqlTable)

Puts the rows in the order of a column. Those where it is missing come last.

<!-- skip -->
```typescript
function (table: SqlTable<Table>) order_by(column: SqlColumn<Table, Field, Value>, direction: SqlDirection): SqlOrder<Table>
```

[Back to SqlTable](#sqltable)

### select (SqlTable)

Ends the query: it reads the columns that are the fields of `Row`. `Row` is found from where the query goes, and each of its fields must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (table: SqlTable<Table>) select<Row>(): SqlQuery<Row>
```

It takes no column: `variable titles: SqlQuery<BookTitle> = books.select()` reads those of `BookTitle`.

[Back to SqlTable](#sqltable)

### insert (SqlTable)

Adds a row. Its fields are the columns written: each one must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (table: SqlTable<Table>) insert<Row>(row: Row): SqlChange<Table>
```

A field that is a `Maybe.None` writes a `null`. A column that is not in the row gets what the database gives it.

[Back to SqlTable](#sqltable)

### delete_all (SqlTable)

Deletes every row. To delete some of them, start with a `where`: see [delete](#delete-sqlfilter).

<!-- skip -->
```typescript
function (table: SqlTable<Table>) delete_all(): SqlChange<Table>
```

[Back to SqlTable](#sqltable)

## SqlColumn

A column of a [table](#sqltable), like `books.pages`. Its functions give [conditions](#sqlcondition), and not a `Boolean`: the database compares the rows, not your program.

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlColumn
from vex import SqlCondition
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

variable title: SqlColumn<Book, String, String> = books.title

// "title" = $1
variable dune: SqlCondition<Book> = title.is(value = "Dune")

// "subtitle" is distinct from $1
variable ready: SqlCondition<Book> = books.subtitle.is_not(value = Maybe.Some(value = "Draft"))

// "pages" between $1 and $2
variable medium: SqlCondition<Book> = books.pages.is_between(minimum = 100, maximum = 300)
```

In `SqlColumn<Table, Field, Value>`, `Field` is the type of the field, and `Value` is what the column is compared with. They are the same, except when the column can be missing: `books.subtitle` is a `SqlColumn<Book, Maybe<String>, String>`.

- [is (SqlColumn)](#is-sqlcolumn)
- [is_not (SqlColumn)](#is_not-sqlcolumn)
- [is_less_than (SqlColumn)](#is_less_than-sqlcolumn)
- [is_greater_than (SqlColumn)](#is_greater_than-sqlcolumn)
- [is_between (SqlColumn)](#is_between-sqlcolumn)
- [contains (SqlColumn)](#contains-sqlcolumn)
- [starts_with (SqlColumn)](#starts_with-sqlcolumn)

### is (SqlColumn)

Finds the rows with this value.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is(value: Field): SqlCondition<Table>
```

With `Maybe.None`, it finds those where the column is missing: `"subtitle" is null`.

[Back to SqlColumn](#sqlcolumn)

### is_not (SqlColumn)

Finds the rows with another value, and those where the column is missing.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is_not(value: Field): SqlCondition<Table>
```

With `Maybe.None`, it finds those where the column is there: `"subtitle" is not null`.

[Back to SqlColumn](#sqlcolumn)

### is_less_than (SqlColumn)

Finds the rows with a smaller value. A row where the column is missing is not found.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is_less_than(value: Value): SqlCondition<Table>
```

[Back to SqlColumn](#sqlcolumn)

### is_greater_than (SqlColumn)

Finds the rows with a larger value. A row where the column is missing is not found.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is_greater_than(value: Value): SqlCondition<Table>
```

[Back to SqlColumn](#sqlcolumn)

### is_between (SqlColumn)

Finds the rows with a value between two others, both included. A row where the column is missing is not found.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) is_between(minimum: Value, maximum: Value): SqlCondition<Table>
```

[Back to SqlColumn](#sqlcolumn)

### contains (SqlColumn)

Finds the rows whose text has this one inside. Only for a column that holds a `String`.

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) contains(value: String): SqlCondition<Table>
```

It writes a `like`, where `%` and `_` usually stand for any text and any character. Here, those of the value are plain characters, so `contains(value = "100%")` finds `100%`.

`Dune` is not found when it looks for `dune`: uppercase and lowercase letters are different, in PostgreSQL and in SQLite.

[Back to SqlColumn](#sqlcolumn)

### starts_with (SqlColumn)

Finds the rows whose text starts with this one. The rest is like [contains](#contains-sqlcolumn).

<!-- skip -->
```typescript
function (column: SqlColumn<Table, Field, Value>) starts_with(value: String): SqlCondition<Table>
```

[Back to SqlColumn](#sqlcolumn)

## SqlCondition

Which rows of a table a query reads or changes. A [column](#sqlcolumn) gives one.

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlCondition
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

// ("pages" < $1 or "title" = $2)
variable kept: SqlCondition<Book> = books.pages.is_less_than(value = 200).or(value = books.title.is(value = "Dune"))
```

A `SqlCondition<Book>` is only for a `SqlTable<Book>`: with another table, the program does not compile.

- [and (SqlCondition)](#and-sqlcondition)
- [or (SqlCondition)](#or-sqlcondition)

### and (SqlCondition)

Finds the rows that match both conditions.

<!-- skip -->
```typescript
function (condition: SqlCondition<Table>) and(value: SqlCondition<Table>): SqlCondition<Table>
```

[Back to SqlCondition](#sqlcondition)

### or (SqlCondition)

Finds the rows that match one of the conditions, or both.

<!-- skip -->
```typescript
function (condition: SqlCondition<Table>) or(value: SqlCondition<Table>): SqlCondition<Table>
```

Each `and` and `or` is written between parentheses, so they are read in the order of your code.

[Back to SqlCondition](#sqlcondition)

## SqlFilter

The rows of a table that a `where` keeps. A [table](#sqltable) gives one.

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlChange
from vex import SqlFilter
from vex import SqlQuery
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

variable long_books: SqlFilter<Book> = books.where(condition = books.pages.is_greater_than(value = 500))

// select "title", "subtitle", "pages" from "books" where "pages" > $1
variable read: SqlQuery<Book> = long_books.select()

// delete from "books" where "pages" > $1
variable removed: SqlChange<Book> = long_books.delete()
```

- [where (SqlFilter)](#where-sqlfilter)
- [order_by (SqlFilter)](#order_by-sqlfilter)
- [select (SqlFilter)](#select-sqlfilter)
- [set (SqlFilter)](#set-sqlfilter)
- [delete (SqlFilter)](#delete-sqlfilter)

### where (SqlFilter)

Keeps the rows that also match this condition.

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) where(condition: SqlCondition<Table>): SqlFilter<Table>
```

[Back to SqlFilter](#sqlfilter)

### order_by (SqlFilter)

Puts the rows in the order of a column. Those where it is missing come last.

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) order_by(column: SqlColumn<Table, Field, Value>, direction: SqlDirection): SqlOrder<Table>
```

[Back to SqlFilter](#sqlfilter)

### select (SqlFilter)

Ends the query: it reads the columns that are the fields of `Row`. `Row` is found from where the query goes, and each of its fields must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) select<Row>(): SqlQuery<Row>
```

[Back to SqlFilter](#sqlfilter)

### set (SqlFilter)

Says what changes in these rows: see [SqlUpdate](#sqlupdate).

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) set(column: SqlColumn<Table, Field, Value>, value: Field): SqlUpdate<Table>
```

[Back to SqlFilter](#sqlfilter)

### delete (SqlFilter)

Deletes these rows.

<!-- skip -->
```typescript
function (filter: SqlFilter<Table>) delete(): SqlChange<Table>
```

[Back to SqlFilter](#sqlfilter)

## SqlOrder

Rows of a table, in an order. `order_by` gives one.

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlDirection
from vex import SqlQuery
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

// ... order by "pages" desc, "title" asc limit $1
variable ten_longest: SqlQuery<Book> = books
  .order_by(column = books.pages, direction = SqlDirection.Descending)
  .order_by(column = books.title, direction = SqlDirection.Ascending)
  .limit(value = 10)
  .select()
```

- [order_by (SqlOrder)](#order_by-sqlorder)
- [limit (SqlOrder)](#limit-sqlorder)
- [select (SqlOrder)](#select-sqlorder)

### order_by (SqlOrder)

Puts in order the rows that the columns before leave equal.

<!-- skip -->
```typescript
function (order: SqlOrder<Table>) order_by(column: SqlColumn<Table, Field, Value>, direction: SqlDirection): SqlOrder<Table>
```

[Back to SqlOrder](#sqlorder)

### limit (SqlOrder)

Keeps so many rows, from the first one.

<!-- skip -->
```typescript
function (order: SqlOrder<Table>) limit(value: Integer): SqlLimit<Table>
```

The value is not checked by your program: PostgreSQL refuses a negative one, and SQLite then gives every row.

[Back to SqlOrder](#sqlorder)

### select (SqlOrder)

Ends the query: it reads the columns that are the fields of `Row`. `Row` is found from where the query goes, and each of its fields must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (order: SqlOrder<Table>) select<Row>(): SqlQuery<Row>
```

[Back to SqlOrder](#sqlorder)

## SqlLimit

The first rows of a table, in an order: `limit` gives one, on a [SqlOrder](#sqlorder).

- [select (SqlLimit)](#select-sqllimit)

### select (SqlLimit)

Ends the query: it reads the columns that are the fields of `Row`. `Row` is found from where the query goes, and each of its fields must be a column of the table, with the same type.

<!-- skip -->
```typescript
function (limit: SqlLimit<Table>) select<Row>(): SqlQuery<Row>
```

[Back to SqlLimit](#sqllimit)

## SqlUpdate

Rows of a table, and what changes in them. `set` gives one, on a [SqlFilter](#sqlfilter).

```typescript
from vex import Integer
from vex import Maybe
from vex import SqlChange
from vex import SqlTable
from vex import String

type Book {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

// update "books" set "pages" = $1, "subtitle" = $2 where "title" = $3
variable corrected: SqlChange<Book> = books
  .where(condition = books.title.is(value = "Dune"))
  .set(column = books.pages, value = 604)
  .set(column = books.subtitle, value = Maybe.None)
  .update()
```

- [set (SqlUpdate)](#set-sqlupdate)
- [update (SqlUpdate)](#update-sqlupdate)

### set (SqlUpdate)

Changes another column. `Maybe.None` writes a `null`.

<!-- skip -->
```typescript
function (update: SqlUpdate<Table>) set(column: SqlColumn<Table, Field, Value>, value: Field): SqlUpdate<Table>
```

[Back to SqlUpdate](#sqlupdate)

### update (SqlUpdate)

Ends the change.

<!-- skip -->
```typescript
function (update: SqlUpdate<Table>) update(): SqlChange<Table>
```

[Back to SqlUpdate](#sqlupdate)

## SqlQuery

A query that reads rows, whose columns are the fields of `Row`. A `select()` gives one, a `returning()` too, or [a text](README.md#queries-written-as-a-text).

Two queries can be compared, so a test needs no database:

```typescript
from vex import Assert
from vex import AssertionError
from vex import Integer
from vex import List
from vex import Nothing
from vex import Result
from vex import SqlQuery
from vex import SqlTable
from vex import String
from vex import Test

type Book {
  title: String
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")

variable tests: List<Test> = [
  Test(name = "long books", run = function (): Result<Nothing, AssertionError> {
    variable query: SqlQuery<Book> = books.where(condition = books.pages.is_greater_than(value = 500)).select()

    return Assert.equal(actual = query, expected = SqlQuery.from_text(
      sql = """
        select "title", "pages" from "books" where "pages" > $1
        """,
      values = [500]
    ))
  })
]

return await Test.run(tests = tests)
```

- [sql (SqlQuery)](#sql-sqlquery)
- [from_text (SqlQuery)](#from_text-sqlquery)

### sql (SqlQuery)

Gives the text of the query, where `$1`, `$2` and the next ones stand for the values. The values are not in it, so it can go in a log.

<!-- skip -->
```typescript
function (query: SqlQuery<Row>) sql(): String
```

[Back to SqlQuery](#sqlquery)

### from_text (SqlQuery)

Makes a query from a text written in the code, with its values. See [Queries written as a text](README.md#queries-written-as-a-text).

<!-- skip -->
```typescript
function SqlQuery<Row>.from_text(sql: String, values: [...]): SqlQuery<Row>
```

The values are written between `[` and `]`, and can be of different types. With none, write `values = []`.

[Back to SqlQuery](#sqlquery)

## SqlChange

A query that changes rows of a table. [insert](#insert-sqltable), [update](#update-sqlupdate), [delete](#delete-sqlfilter) and [delete_all](#delete_all-sqltable) give one, or a text. A text that changes no table of your program is a `SqlChange<Nothing>`:

```typescript
from vex import Nothing
from vex import SqlChange

variable indexed: SqlChange<Nothing> = SqlChange.from_text(sql = "create index on books (pages)", values = [])
```

- [sql (SqlChange)](#sql-sqlchange)
- [returning (SqlChange)](#returning-sqlchange)
- [from_text (SqlChange)](#from_text-sqlchange)

### sql (SqlChange)

Gives the text of the change, like [the one of a query](#sql-sqlquery).

<!-- skip -->
```typescript
function (change: SqlChange<Table>) sql(): String
```

[Back to SqlChange](#sqlchange)

### returning (SqlChange)

Reads the rows changed, once they are: the `id` that the database gave to a new row, for example. It finds the columns like [select](#select-sqltable).

<!-- skip -->
```typescript
function (change: SqlChange<Table>) returning<Row>(): SqlQuery<Row>
```

[Back to SqlChange](#sqlchange)

### from_text (SqlChange)

Makes a change from a text written in the code, with its values. See [Queries written as a text](README.md#queries-written-as-a-text).

<!-- skip -->
```typescript
function SqlChange<Table>.from_text(sql: String, values: [...]): SqlChange<Table>
```

[Back to SqlChange](#sqlchange)

## SqlDirection

The two ways to put rows in order: `SqlDirection.Ascending`, from the smallest, and `SqlDirection.Descending`, from the largest. See [SqlOrder](#sqlorder).

[Back to Standard library](#standard-library)

## SqlValue

A contract, for a type of yours that is a value of a query [written as a text](README.md#queries-written-as-a-text):

<!-- skip -->
```typescript
contract SqlValue {
  to_sql(): String
}
```

`to_sql` gives the value as a text. PostgreSQL reads it with the type of the column, and SQLite takes it as a text.

```typescript
from vex import SqlQuery
from vex import SqlValue
from vex import String

type Isbn implements SqlValue {
  digits: String
}

function (isbn: Isbn) to_sql(): String {
  return isbn.digits
}

type BookTitle {
  title: String
}

variable found: SqlQuery<BookTitle> = SqlQuery.from_text(
  sql = "select title from books where isbn = $1",
  values = [Isbn(digits = "9780441013593")]
)
```

A type of yours cannot be the field of a table yet.

[Back to Standard library](#standard-library)

## PostgreSqlConnection

A PostgreSQL database, and the connections to it that the tasks share. See [PostgreSQL](README.md#postgresql).

<!-- skip -->
```typescript
type PostgreSqlConnection {
  url: Url
  database: String
  user: String
  password: Maybe<Secret<String>>
  tls: Maybe<Tls>
  max_connections: Integer
}
```

- [query (PostgreSqlConnection)](#query-postgresqlconnection)
- [execute (PostgreSqlConnection)](#execute-postgresqlconnection)
- [transaction (PostgreSqlConnection)](#transaction-postgresqlconnection)
- [commit_all (PostgreSqlConnection)](#commit_all-postgresqlconnection)

> [!NOTE]
> A PostgreSqlConnection cannot be compared, and has no text and no JSON form. Its fields cannot be read.

### query (PostgreSqlConnection)

Runs a [query](#sqlquery), and gives its rows. The type of the rows is the one of the query.

<!-- skip -->
```typescript
async function (connection: PostgreSqlConnection) query<Row>(query: SqlQuery<Row>, within: Duration): Result<List<Row>, PostgreSqlQueryError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import List
from vex import Maybe
from vex import PostgreSqlConnection
from vex import PostgreSqlQueryError
from vex import Result
from vex import SqlQuery
from vex import String

type AuthorCount {
  author: String
  books: Integer
}

variable connection: PostgreSqlConnection = PostgreSqlConnection(
  url = "postgresql://localhost:5432".to_url(),
  database = "library",
  user = "librarian",
  password = Maybe.None,
  tls = Maybe.None,
  max_connections = 10
)
variable query: SqlQuery<AuthorCount> = SqlQuery.from_text(
  sql = "select author, count(*) as books from books group by author",
  values = []
)

variable authors: Result<List<AuthorCount>, PostgreSqlQueryError> = await connection.query(
  query = query,
  within = Duration(value = 5, unit = DurationUnit.Seconds)
)
```

[Back to PostgreSqlConnection](#postgresqlconnection)

### execute (PostgreSqlConnection)

Makes a [change](#sqlchange), and gives how many rows were inserted, updated or deleted. This is `0` for a change that is not about rows, like `create table`.

<!-- skip -->
```typescript
async function (connection: PostgreSqlConnection) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, PostgreSqlExecuteError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import Maybe
from vex import Nothing
from vex import PostgreSqlConnection
from vex import PostgreSqlExecuteError
from vex import Result
from vex import SqlChange

variable connection: PostgreSqlConnection = PostgreSqlConnection(
  url = "postgresql://localhost:5432".to_url(),
  database = "library",
  user = "librarian",
  password = Maybe.None,
  tls = Maybe.None,
  max_connections = 10
)
variable change: SqlChange<Nothing> = SqlChange.from_text(sql = "create index on books (pages)", values = [])

// Result.Ok(value = 0)
variable changed: Result<Integer, PostgreSqlExecuteError> = await connection.execute(
  change = change,
  within = Duration(value = 30, unit = DurationUnit.Seconds)
)
```

[Back to PostgreSqlConnection](#postgresqlconnection)

### transaction (PostgreSqlConnection)

Runs a [transaction](README.md#transactions). The function given ends with a `SqlCommit` or a `SqlRollback`, and `transaction` gives it back. A function that gives neither does not compile.

<!-- skip -->
```typescript
async function (connection: PostgreSqlConnection) transaction<Committed, RolledBack>(within: Duration, with: async function (transaction: PostgreSqlTransaction): Result<SqlTransactionOutcome<Committed, RolledBack>, PostgreSqlTransactionError>): Result<SqlTransactionOutcome<Committed, RolledBack>, PostgreSqlTransactionError>
```

There is an example in [Transactions](README.md#transactions).

[Back to PostgreSqlConnection](#postgresqlconnection)

### commit_all (PostgreSqlConnection)

Runs a [transaction](README.md#transactions) that commits when the function given ends with a `Result.Ok`, and gives its value. An error of the database undoes everything.

<!-- skip -->
```typescript
async function (connection: PostgreSqlConnection) commit_all<T>(within: Duration, with: async function (transaction: PostgreSqlTransaction): Result<T, PostgreSqlTransactionError>): Result<T, PostgreSqlTransactionError>
```

```typescript
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import Maybe
from vex import Nothing
from vex import PostgreSqlConnection
from vex import PostgreSqlTransaction
from vex import PostgreSqlTransactionError
from vex import Result
from vex import SqlTable
from vex import String

type Author {
  name: String
}

type Book {
  title: String
  author: String
}

variable authors: SqlTable<Author> = SqlTable(name = "authors")
variable books: SqlTable<Book> = SqlTable(name = "books")
variable limit: Duration = Duration(value = 5, unit = DurationUnit.Seconds)
variable connection: PostgreSqlConnection = PostgreSqlConnection(
  url = "postgresql://localhost:5432".to_url(),
  database = "library",
  user = "librarian",
  password = Maybe.None,
  tls = Maybe.None,
  max_connections = 10
)

// Result.Ok, or an error, and then neither row is there.
variable added: Result<Nothing, PostgreSqlTransactionError> = await connection.commit_all(
  within = Duration(value = 10, unit = DurationUnit.Seconds),
  with = async function (transaction: PostgreSqlTransaction): Result<Nothing, PostgreSqlTransactionError> {
    variable author: Integer = try await transaction.execute(change = authors.insert(row = Author(name = "Frank Herbert")), within = limit)
    variable book: Integer = try await transaction.execute(change = books.insert(row = Book(title = "Dune", author = "Frank Herbert")), within = limit)

    return Result.Ok
  }
)
```

> [!WARNING]
> A refusal by your program is not an error of the database: a `Result.Ok` that means "this book is already lent" keeps what came before it. Use [transaction](#transaction-postgresqlconnection) when your program can refuse.

[Back to PostgreSqlConnection](#postgresqlconnection)

[Back to Standard library](#standard-library)

## PostgreSqlTransaction

What the function given to [transaction](#transaction-postgresqlconnection) or [commit_all](#commit_all-postgresqlconnection) runs its queries on. See [Transactions](README.md#transactions).

- [query (PostgreSqlTransaction)](#query-postgresqltransaction)
- [execute (PostgreSqlTransaction)](#execute-postgresqltransaction)

> [!NOTE]
> A PostgreSqlTransaction is only made by a PostgreSqlConnection. It cannot be compared, and has no text and no JSON form.

### query (PostgreSqlTransaction)

Like [query](#query-postgresqlconnection) on the connection, inside the transaction. Any error ends the transaction.

<!-- skip -->
```typescript
async function (transaction: PostgreSqlTransaction) query<Row>(query: SqlQuery<Row>, within: Duration): Result<List<Row>, PostgreSqlTransactionError>
```

[Back to PostgreSqlTransaction](#postgresqltransaction)

### execute (PostgreSqlTransaction)

Like [execute](#execute-postgresqlconnection) on the connection, inside the transaction. Any error ends the transaction.

<!-- skip -->
```typescript
async function (transaction: PostgreSqlTransaction) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, PostgreSqlTransactionError>
```

[Back to PostgreSqlTransaction](#postgresqltransaction)

[Back to Standard library](#standard-library)

## Sqlite

Where a SQLite database is, by the [Path](#path) of its file. Making one does nothing, like making a [File](#file): [open](#open-sqlite) and [create](#create-sqlite) give the [SqliteConnection](#sqliteconnection) that runs the queries. See [SQLite](README.md#sqlite).

```typescript
from vex import Path
from vex import Result
from vex import Sqlite
from vex import SqliteConnection
from vex import SqliteOpenError

variable database: Sqlite = Sqlite(path = Path(segments = ["notes.db"]))
variable opened: Result<SqliteConnection, SqliteOpenError> = await database.open()
```

- [create (Sqlite)](#create-sqlite)
- [open (Sqlite)](#open-sqlite)
- [in_memory (Sqlite)](#in_memory-sqlite)

> [!NOTE]
> A Sqlite has no text and no JSON form. Its field cannot be read.

### create (Sqlite)

Makes the file, with an empty database, and opens it. It fails when the file exists.

<!-- skip -->
```typescript
async function (database: Sqlite) create(): Result<SqliteConnection, SqliteOpenError>
```

[Back to Sqlite](#sqlite)

### open (Sqlite)

Opens the file. It fails when it does not exist, so a misspelled name never makes an empty database.

<!-- skip -->
```typescript
async function (database: Sqlite) open(): Result<SqliteConnection, SqliteOpenError>
```

This opens a file, or makes it the first time:

```typescript
from vex import Boolean
from vex import File
from vex import Path
from vex import Result
from vex import Sqlite
from vex import SqliteConnection
from vex import SqliteOpenError

type Storage {
  path: Path
}

async function (storage: Storage) connection(): Result<SqliteConnection, SqliteOpenError> {
  return match await File(path = storage.path).exists() {
    Boolean.True -> await Sqlite(path = storage.path).open()
    Boolean.False -> await Sqlite(path = storage.path).create()
  }
}
```

An empty file is an empty database. Opening it twice gives two connections, which wait for each other like two programs.

[Back to Sqlite](#sqlite)

### in_memory (Sqlite)

Gives a connection to a new database that writes nothing on the disk, called on the type itself. Each call gives another one.

<!-- skip -->
```typescript
function Sqlite.in_memory(): SqliteConnection
```

It suits a [test](README.md#testing): each one gets a database of its own.

```typescript
from vex import Assert
from vex import AssertionError
from vex import Duration
from vex import DurationUnit
from vex import Integer
from vex import List
from vex import Nothing
from vex import Result
from vex import SqlChange
from vex import Sqlite
from vex import SqliteConnection
from vex import SqliteExecuteError
from vex import Test

type Shelf {
  connection: SqliteConnection
}

async function (shelf: Shelf) prepare(): Result<Integer, SqliteExecuteError> {
  variable change: SqlChange<Nothing> = SqlChange.from_text(sql = "create table books (title text not null)", values = [])

  return await shelf.connection.execute(change = change, within = Duration(value = 1, unit = DurationUnit.Seconds))
}

variable tests: List<Test> = [
  Test(name = "a new shelf", run = async function (): Result<Nothing, AssertionError> {
    return match await Shelf(connection = Sqlite.in_memory()).prepare() {
      Result.Ok(changed: Integer) -> Assert.equal(actual = changed, expected = 0)
      Result.Error(error: SqliteExecuteError) -> Assert.fail(message = error.message())
    }
  })
]

return await Test.run(tests = tests)
```

[Back to Sqlite](#sqlite)

[Back to Standard library](#standard-library)

## SqliteConnection

An open SQLite database, in a file or in memory, given by [open](#open-sqlite), [create](#create-sqlite) or [Sqlite.in_memory](#in_memory-sqlite). It can go anywhere, like in a field or to a spawned task, and its file closes after its last use: nothing to close by hand. See [SQLite](README.md#sqlite).

- [query (SqliteConnection)](#query-sqliteconnection)
- [execute (SqliteConnection)](#execute-sqliteconnection)
- [transaction (SqliteConnection)](#transaction-sqliteconnection)
- [commit_all (SqliteConnection)](#commit_all-sqliteconnection)

> [!NOTE]
> A SqliteConnection cannot be compared, and has no text and no JSON form. Its fields cannot be read.

### query (SqliteConnection)

Runs a [query](#sqlquery), and gives its rows. The type of the rows is the one of the query.

<!-- skip -->
```typescript
async function (connection: SqliteConnection) query<Row>(query: SqlQuery<Row>, within: Duration): Result<List<Row>, SqliteQueryError>
```

[Back to SqliteConnection](#sqliteconnection)

### execute (SqliteConnection)

Makes a [change](#sqlchange), and gives how many rows were inserted, updated or deleted. This is `0` for a change that is not about rows, like `create table`.

<!-- skip -->
```typescript
async function (connection: SqliteConnection) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, SqliteExecuteError>
```

A text holds one query: with several, it is an error, and none runs.

[Back to SqliteConnection](#sqliteconnection)

### transaction (SqliteConnection)

Runs a [transaction](README.md#transactions-in-sqlite). The function given ends with a `SqlCommit` or a `SqlRollback`, and `transaction` gives it back.

<!-- skip -->
```typescript
async function (connection: SqliteConnection) transaction<Committed, RolledBack>(within: Duration, with: async function (transaction: SqliteTransaction): Result<SqlTransactionOutcome<Committed, RolledBack>, SqliteTransactionError>): Result<SqlTransactionOutcome<Committed, RolledBack>, SqliteTransactionError>
```

There is an example in [Transactions](README.md#transactions), which is written the same way for PostgreSQL.

[Back to SqliteConnection](#sqliteconnection)

### commit_all (SqliteConnection)

Runs a [transaction](README.md#transactions-in-sqlite) that commits when the function given ends with a `Result.Ok`, and gives its value. An error of the database undoes everything.

<!-- skip -->
```typescript
async function (connection: SqliteConnection) commit_all<T>(within: Duration, with: async function (transaction: SqliteTransaction): Result<T, SqliteTransactionError>): Result<T, SqliteTransactionError>
```

There is an example in [Transactions in SQLite](README.md#transactions-in-sqlite).

[Back to SqliteConnection](#sqliteconnection)

[Back to Standard library](#standard-library)

## SqliteTransaction

What the function given to [transaction](#transaction-sqliteconnection) or [commit_all](#commit_all-sqliteconnection) runs its queries on. See [Transactions in SQLite](README.md#transactions-in-sqlite).

- [query (SqliteTransaction)](#query-sqlitetransaction)
- [execute (SqliteTransaction)](#execute-sqlitetransaction)

> [!NOTE]
> A SqliteTransaction is only made by a SqliteConnection. It cannot be compared, and has no text and no JSON form.

### query (SqliteTransaction)

Like [query](#query-sqliteconnection) on the connection, inside the transaction. Any error ends the transaction.

<!-- skip -->
```typescript
async function (transaction: SqliteTransaction) query<Row>(query: SqlQuery<Row>, within: Duration): Result<List<Row>, SqliteTransactionError>
```

[Back to SqliteTransaction](#sqlitetransaction)

### execute (SqliteTransaction)

Like [execute](#execute-sqliteconnection) on the connection, inside the transaction. Any error ends the transaction.

<!-- skip -->
```typescript
async function (transaction: SqliteTransaction) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, SqliteTransactionError>
```

[Back to SqliteTransaction](#sqlitetransaction)

[Back to Standard library](#standard-library)

## SqlTransactionOutcome

How a transaction ends, in [PostgreSQL](README.md#transactions) and in [SQLite](README.md#transactions-in-sqlite). Each type holds a value of yours. With nothing to say, write `SqlCommit()`, a `SqlCommit<Nothing>`.

<!-- skip -->
```typescript
union SqlTransactionOutcome<Committed, RolledBack> {
  SqlCommit<Committed>
  SqlRollback<RolledBack>
}

type SqlCommit<Committed> {
  value: Committed
}

type SqlRollback<RolledBack> {
  value: RolledBack
}
```

[Back to Standard library](#standard-library)

## SqlCommit

The end of a transaction whose changes are kept, with a value of yours: see [SqlTransactionOutcome](#sqltransactionoutcome).

[Back to Standard library](#standard-library)

## SqlRollback

The end of a transaction whose changes are all undone, with a value of yours: see [SqlTransactionOutcome](#sqltransactionoutcome).

[Back to Standard library](#standard-library)

## Test

A test of a program: `Test(name = "keeps a valid longitude", run = function ...)`. The function gives an error when the test fails. See [Testing](README.md#testing).

- [run (Test)](#run-test)

### run (Test)

Runs a list of tests, prints what each one gave, and gives the exit code of the program: 0 when they all passed.

<!-- skip -->
```typescript
async function Test.run(tests: List<Test>): Integer
```

[Back to Test](#test)

[Back to Standard library](#standard-library)

## Assert

Checks values inside a [test](#test). Each function gives an `AssertionError` when the check fails, to pass on with [try](README.md#error-bubbling-try). See [Testing](README.md#testing).

- [true (Assert)](#true-assert)
- [false (Assert)](#false-assert)
- [equal (Assert)](#equal-assert)
- [fail (Assert)](#fail-assert)

### true (Assert)

Checks that a value is `Boolean.True`.

<!-- skip -->
```typescript
function Assert.true(value: Boolean): Result<Nothing, AssertionError>
```

[Back to Assert](#assert)

### false (Assert)

Checks that a value is `Boolean.False`.

<!-- skip -->
```typescript
function Assert.false(value: Boolean): Result<Nothing, AssertionError>
```

[Back to Assert](#assert)

### equal (Assert)

Checks that two values of the same type are [equal](README.md#equality). Its error shows both.

<!-- skip -->
```typescript
function Assert.equal(actual: T, expected: T): Result<Nothing, AssertionError>
```

[Back to Assert](#assert)

### fail (Assert)

Always fails, with a message of yours: for a line that the test must never reach.

<!-- skip -->
```typescript
function Assert.fail(message: String): Result<Nothing, AssertionError>
```

[Back to Assert](#assert)

[Back to Standard library](#standard-library)
