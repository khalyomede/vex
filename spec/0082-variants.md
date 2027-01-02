# 0082: `variants()`, the list of the variants

- **Version**: 0.4
- **Status**: accepted
- **Needs**: nothing
- **Related**: [0081](0081-one-variant.md), [0085](0085-mime-type.md), which can use it to read a text

## Why

Nothing lists the variants of an enumerable. To find the one that has a given text, or to fill the choices of a form, a program writes the list by hand:

```typescript
function Mime.parse(value: String): Maybe<Mime> {
  return [Mime.ApplicationJson, Mime.TextHtml].find(with = function (mime: Mime): Boolean {
    return mime.to_string().equals(value = value)
  })
}
```

A variant added later and forgotten in this list compiles, and is never found.

## What it looks like

```typescript
function Mime.parse(value: String): Maybe<Mime> {
  return Mime.variants().find(with = function (mime: Mime): Boolean {
    return mime.to_string().equals(value = value)
  })
}
```

## API

For every enumerable `T`:

<!-- skip -->
```typescript
function T.variants(): List<T>
```

## Rules

- **Every variant, once, in the order they are declared.**
- **On each enumerable**, those of the program and the built-in ones, like `HttpStatus.variants()`.
- **It costs nothing when it is not called**: the list is only in the programs that use it, like the timezones.
- **`Timezone.variants()` holds the rules of every timezone**, 140 KB, like `to_timezone()` does today.
- **It counts as written in the code**, since it always gives the same list, so it can be a default value.
- **Not on a union**: its members are types, not values.
- **A program cannot declare its own `variants` on an enumerable**, since [what a program declares is never ignored](../DECISIONS.md#types-and-functions). One that does compiles today, so the changelog has to say it.

## Compiled, `--run` and the playground

The same in all three.

## Tests

The order, an enumerable of the program and a built-in one, `length()`, `find`, `each`, an enumerable imported with another name, autocomplete and hover after `Mime.`, and a program that declares its own `variants`. The C of a program that does not call it, which must not change (`tools/checks/c_of.sh`).

## Refused

- **A function that reads a text into any enumerable**, like `text.parse_enumerable<Mime>()` (2027-01-02). `variants().find(...)` is light already: finding the last of 58 variants by its `to_string()` takes about 0.15 µs in a compiled program, measured with the list written by hand. And it shows which text is compared, the name of the variant or another one. So it stays in the code of each program.
