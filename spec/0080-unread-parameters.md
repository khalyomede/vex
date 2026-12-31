# 0080: Parameters that hold a `Result`

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing
- **Related**: [0079](0079-unread-results-in-lists.md), the same for lists and maps, and [0026](0026-unused-variables.md), for the parameters that hold no error

Done on 2026-12-31.

## Why

A variable that holds a `Result` or a `Maybe` must be read, and so must a value in an arm. A parameter was not looked at, so this compiled, and the error was lost:

```typescript
function (shop: Shop) label(order: Result<Integer, ConversionError>): String {
  return shop.name
}
```

The key of an entry had the same problem. `entry.key` counted as reading the entry, and nobody knew that its value was an error:

```typescript
variable first: String = match prices.entries().first() {
  Maybe.Some(entry: Entry<String, Result<Integer, ConversionError>>) -> entry.key
  Maybe.None -> "none"
}
```

## What it does

- **A parameter that holds a `Result` or a `Maybe` must be read**, also inside a list, a map, an entry or a `Secret`. The rule and the messages are those of a variable. One that is not needed is removed.
- **In a function without a name too**, like the one given to `map`. This one cannot remove its parameter, so it says what it drops, with a `match` whose arms give `Nothing`.
- **In a function that a contract asks for**, which cannot remove its parameter either. Nothing changes for the program, but the code says that the value is dropped. The message shows the short form, where both cases share an arm:

```typescript
contract Notice {
  text(order: String, discount: Maybe<Integer>): String
}

// A text message is short: it never shows the discount.
function (notice: PhoneNotice) text(order: String, discount: Maybe<Integer>): String {
  return match discount {
    Maybe.Some
    Maybe.None -> "${order} is on its way."
  }
}
```

- **`entry.key` does not read the entry**, and neither does `entry.value.length()` when the value is a list.
- **What `find` or `filter` chose can be used by its key, or counted.** Their function has a parameter, so it had to read each value. Saying which one failed stays short:

```typescript
variable wrong: List<Entry<String, Result<Integer, ConversionError>>> = prices.entries().filter(with = ...)

variable names: List<String> = wrong.map(with = function (price: Entry<String, Result<Integer, ConversionError>>): String {
  return price.key
})
```

The compiler follows this through a variable, `first()`, `last()`, `get(...)`, and the arm of a `Maybe`. Not through a function of yours, since its type does not say it.

## What it costs

`prices.entries().filter(...)` cannot choose by the key alone, since the values left out could be errors that nobody saw. Choose among the keys instead, with `prices.keys().filter(...)`, then read each value with `get`.

## What it found

Nothing: the library, the examples, the README and the 1607 tests already followed the rule.

## Added later

- **A `Result` in a field** (2026-12-31): a type can no longer keep one.
- **The `T` of a generic function** (2027-01-01), which can stand for a `Result`.
- **A parameter that only goes round** (2027-01-01), like one only given to the next round of `return again`: nothing reads it.

See [the decisions](../DECISIONS.md).
