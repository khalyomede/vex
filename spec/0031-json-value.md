# 0031: A `Json` value

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

`parse_json<T>()` needs to know the shape. Some data has none known in advance.

## The idea

`Json`, a union of `Json.Object`, `Json.List`, `Json.Text`, `Json.Number`, `Json.Boolean` and `Json.Null`, matched like any union. A field can hold one, for the only part that is unknown.

## Questions

1. **What does `Json.Number` hold?** `Integer`, `Float` and `Decimal` each lose something for some numbers. Suggestion: its text, with functions that convert it and can fail.
2. **Names with a dot**: the types of a union are types of their own today, like `Rgb`. Is `Json.Object` a new form, or a `JsonObject`?
3. **Memory**: every value has its own block, so a large text takes many times its size.
