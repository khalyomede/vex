# 0005: More functions on `Bytes`

- **Version**: 0.4
- **Status**: to review
- **Needs**: nothing

## Why

A protocol or a file format mixes numbers, texts and lengths in the same bytes. Today, `Bytes` can only be read one byte at a time, and Vex has no way to put four of them together into a number.

## What it looks like

The start of a message of PostgreSQL: a letter, then a length on 4 bytes.

```typescript
variable message: Bytes = Bytes(value = [82, 0, 0, 0, 8, 0, 0, 0, 0])

// Maybe.Some(value = 8)
variable length: Maybe<Integer> = message.integer_at(index = 1, format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)

// The 4 bytes that follow
variable content: Maybe<Bytes> = message.slice(start = 5, length = 4)

// Bytes(value = [0, 0, 1, 0])
variable written: Result<Bytes, OverflowError> = Bytes.from_integer(value = 256, format = IntegerFormat.Unsigned32, order = ByteOrder.BigEndian)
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

function Bytes.from_integer(value: Integer, format: IntegerFormat, order: ByteOrder): Result<Bytes, OverflowError>
function (bytes: Bytes) integer_at(index: Integer, format: IntegerFormat, order: ByteOrder): Maybe<Integer>
function (bytes: Bytes) slice(start: Integer, length: Integer): Maybe<Bytes>
function (bytes: Bytes) position_of(value: Integer, start: Integer): Maybe<Integer>
function (bytes: Bytes) xor(value: Bytes): Maybe<Bytes>
```

## Rules

- **The order is always written.** Networks use `BigEndian`, most processors and file formats use `LittleEndian`. Neither is a default.
- **A number that does not fit is an error**: 70,000 on 2 bytes gives an `OverflowError`, and so does -1 in an unsigned format.
- **`slice` never gives less than asked.** Past the end, it is `Maybe.None`, not a shorter part.
- **`position_of` finds a byte**, like the 0 that ends a text in many protocols.
- **`xor` needs two values of the same length**, and gives `Maybe.None` otherwise.
- **No unsigned format on 8 bytes**: an `Integer` is signed, so half of its values would not fit.

## Speed

- `append` copies everything each time, so a message made of many small parts gets slow. It should grow in place when nothing else uses the bytes, as it does for a list since 0.3.
- `slice` copies its part. Sharing the memory would be faster, but would keep a large message alive for a small part of it.

## Compiled, `--run` and the playground

The same everywhere: nothing here depends on the system.

## Tests

- Each format in both orders, with its smallest and largest values, and one more than each.
- The published examples of a few protocols, not only values that Vex wrote itself.

## Questions

1. **One `integer_at` with a format, or one function for each size**, like `unsigned_32_at`? Suggestion: the format, since one function is easier to find than five.
2. **Floats on 4 and 8 bytes** too? Suggestion: when something needs them. PostgreSQL can send numbers as texts.
3. **`Bytes.from_hex(text =)`**, the other way of `to_hex()`: add it here? Suggestion: yes, it is small, and tests need it.
4. **`xor` is only here for [0007](0007-hmac.md)**. Should it stay inside `vexc`, without being public? Suggestion: public, since any protocol that proves a password needs it.
