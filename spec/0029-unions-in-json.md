# 0029: Unions in JSON

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

Any type goes to JSON and back, except a union. Messages of a chat, or events, are often one.

## The idea

Reading and writing a union like any other type.

## Questions

1. **How does a value say its type?** `{"Circle": {"radius": 2}}`, or a key inside, `{"type": "Circle", "radius": 2}`. Many APIs use the second, with names of their own.
2. **Another name for the key and for each type**, like `json "name"` on fields? Suggestion: yes, needed to read the JSON of others.
3. **A value that is a text or a number**, depending on the case, exists in some APIs. Vex refuses `String` and `Integer` in a union today: only declared types can join. Suggestion: leave it to the [`Json` value](0031-json-value.md).
