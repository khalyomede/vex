# 0053: Any comparable value as a key

- **Version**: later
- **Status**: outline
- **Needs**: perhaps [0024](0024-generic-constraints.md)

## Why

The keys of a `Map` and the values of a `Set` are `Integer`, `String`, `Symbol`, `Boolean`, `Decimal` or enumerables. An `Isbn` cannot be one, so programs use the text inside it, and lose the type.

## The idea

Any type whose values can be compared, perhaps through a contract. `Date`, `Path` and `Bytes` are the first built-in ones to add.

## Known already

- **A type with a [`Secret`](0034-secret.md) inside is refused**: the time to look for a key tells which ones are there.

## Questions

1. **`equals` compares deeply and cannot be replaced**, so a type of plain fields needs nothing more. Is a contract useful then?
2. **A type with a `Float` or a function inside** should be refused.
