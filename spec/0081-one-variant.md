# 0081: An enumerable or a union with one variant

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing
- **Related**: [0082](0082-variants.md), the list of the variants

Done on 2027-01-02.

## Why

An enumerable often starts with one variant, and gets the others later. This did not compile:

```typescript
enumerable Mime {
  ApplicationJson
}
```

```text
error: too_few_members
message: An enumerable needs at least two variants. With one, declare type Mime { ... }
```

A `type` is not what the program wants: the `match`, `Mime.ApplicationJson` and the signatures all change when the second variant comes. A union had the same rule: `A union needs at least two members. With one, use OutputError directly.` There, the signatures changed when a second error came.

Both were tried on 2027-01-02. No reason for this rule was written down.

## Rules

- **One variant is enough**, in an enumerable and in a union. A program can start with one driver, and add the others when it needs them, without changing its signatures.
- **None is still refused**: no value of this type could exist.
- **A `match` on it has one arm**, and a second variant added later shows every `match` to complete, as today.

## What changes

- The two checks `too_few_members` in `src/vexc.ml`, and the message for an empty one.
- The tests `y3_one_variant`, `u_one_member` and `advice_union_alone`, which expect the error.
- The grammar of Tree-sitter already reads any number of variants.

## Tests

One variant in an enumerable, a union of types, a union of errors and a generic union: matched, compared, in a list, a key of a `Map`, read from JSON and written to it. An empty enumerable and an empty union, which must not compile.
