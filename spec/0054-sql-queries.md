# 0054: Queries the compiler checks

- **Version**: later
- **Status**: outline
- **Needs**: [0009](0009-postgresql.md), [0010](0010-sqlite.md)

## Why

In 0.4, a query is a text. A misspelled column is only seen while running.

## The idea

Building a query from a `Schema` that describes the tables. A column that does not exist, or that is compared with the wrong type, does not compile. It also allows queries built while running, like a search with optional filters.

## Questions

1. **How is a `Schema` written?** Perhaps from the types that already read the rows.
2. **How is it checked against the real database?** Suggestion: a command, and a check when the program connects.
3. **Or read the SQL text itself** while compiling, since it is written in the code? People keep the language they know, but the compiler has to understand it.
