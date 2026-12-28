# 0005: More functions on `Bytes`

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing

## Why

A protocol or a file format mixes numbers, texts and lengths in the same bytes. Before this, `Bytes` could only be read one byte at a time, and Vex had no way to put four of them together into a number.

[`PostgreSql`](0009-postgresql.md) is the first to use it: its messages start with their length, and hold numbers, values with their length in front, and names that end with a 0.

## What it looks like

The start of a message of PostgreSQL: a letter, then a length on 4 bytes.

```typescript
variable message: Bytes = Bytes(value = [82, 0, 0, 0, 8, 0, 0, 0, 0])

// Maybe.Some(value = 8)
variable length: Maybe<Integer> = message.integer_at(index = 1, format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)

// Maybe.Some, with the 4 bytes that follow
variable content: Maybe<Bytes> = message.slice(start = 5, length = 4)

// Maybe.Some(value = 1), the first 0
variable first_zero: Maybe<Integer> = message.position_of(value = Bytes(value = [0]), start = 0)

// Result.Ok(value = Bytes(value = [0, 0, 1, 0]))
variable written: Result<Bytes, ConversionError> = 256.to_bytes(format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)

// Result.Ok(value = Bytes(value = [0, 16, 255]))
variable key: Result<Bytes, ConversionError> = "0010ff".parse_hex()
```

## API

<!-- skip -->
```typescript
enumerable IntegerFormat {
  Unsigned16
  Signed16
  Unsigned32
  Signed32
  Signed64
}

enumerable ByteOrder {
  BigEndian
  LittleEndian
}

function (number: Integer) to_bytes(format: IntegerFormat, order: ByteOrder): Result<Bytes, ConversionError>
function (text: String) parse_hex(): Result<Bytes, ConversionError>

function (bytes: Bytes) integer_at(index: Integer, format: IntegerFormat, order: ByteOrder): Maybe<Integer>
function (bytes: Bytes) slice(start: Integer, length: Integer): Maybe<Bytes>
function (bytes: Bytes) position_of(value: Bytes, start: Integer): Maybe<Integer>
function (bytes: Bytes) xor(value: Bytes): Result<Bytes, DifferentLengthsError>
```

## Rules

- **The order is always written.** Networks use `BigEndian`, most processors and file formats use `LittleEndian`. Neither is a default.
- **A number that does not fit is an error**: 70,000 on 2 bytes gives a `ConversionError`, and so does -1 in an unsigned format.
- **No unsigned format on 8 bytes**: an `Integer` is signed, so half of its values would not fit.
- **No format on 1 byte**, where the order would mean nothing: `get` reads one, and `Bytes.from_integers` writes one.
- **What is not there is `Maybe.None`**, like with `get`: a number or a part that goes past the end, and a position or a length below 0.
- **`slice` never gives less than asked.** A length of 0 gives no bytes, also right at the end.
- **`position_of` finds one byte or several in a row**, like the 0 that ends a name, or the two bytes of a line break. It starts looking at `start`, but the position it gives is counted from the first byte, so it can go straight to `slice`. Bytes that are empty are found at `start`, as an empty text is by `contains`.
- **`xor` needs two values of the same length**, and gives a `DifferentLengthsError` otherwise.
- **`parse_hex` reads what `to_hex` writes, in lowercase or in capitals.** An odd number of digits, a space, a `0x` or any other character is a `ConversionError`. An empty text gives no bytes.

## Errors

Only `DifferentLengthsError` is new. `ConversionError` is what `Bytes.from_integers` gives already, and its message speaks of a number that does not fit. It now speaks of a text that is not hexadecimal too.

## What programs must adapt

`IntegerFormat`, `ByteOrder` and `DifferentLengthsError` become built-in names. `Integer` has a new function, `to_bytes`, and `String` has one too, `parse_hex`. A type or a function of a program with one of these names needs another one. `Bytes` takes no functions of the program, so its new ones break nothing.

## Speed

- **`append` must grow in place when nothing else uses the bytes**, as it does for a list since 0.3. It copied everything each time before, so a connection read until its end got slow. Measured on 2026-12-28, on a Mac:

  | | Compiled, before | Compiled, now | `--run`, before | `--run`, now |
  |---|---|---|---|---|
  | 800 parts of 64 KB | 2.6 s | 6 ms | 1.8 s | 17 ms |
  | 100,000 parts of 10 bytes | 0.76 s | 0.7 ms | 3.6 s | 18 ms |

- **`--run` and the playground too**: they have no counter of users, so several values share a block there, and `append` writes after the bytes that are used.
- **`slice` copies its part.** Sharing the memory would be faster, but would keep a large message alive for a small part of it.
- **The time of `position_of` follows the length of the bytes**, whatever it looks for: bytes chosen by somebody else cannot make it slow.

## Compiled, `--run` and the playground

The same everywhere: nothing here depends on the system.

## Tests

- Each format in both orders, with its smallest and largest values, and one more than each.
- The published examples of a few protocols, not only values that Vex wrote itself.
- `append` on bytes that something else still uses, which must not change, and many small parts within a limit of time.

## Not in this version

- **Floats on 4 and 8 bytes.** PostgreSQL sends its numbers as texts, and nothing else needs them yet. On 4 bytes, a `Float` can lose digits, so it will need a rule.
