# 0057: Unions with no name

- **Version**: 0.4
- **Status**: aborted
- **Needs**: nothing

## Why it was aborted

On 2026-12-29, nothing needed it any more:

- **The transactions** of [`PostgreSql`](0009-postgresql.md#transactions) and [`Sqlite`](0010-sqlite.md) give back a [generic union](0068-generic-unions.md), which holds the error of the program as a value.
- **[`aggregate_lines`](0056-aggregate-lines.md)** can do the same: an error of the program goes out as a value.

A list of errors written in each signature is also repeated by each function that calls it. What was refused, and why, is in [DECISIONS.md](../DECISIONS.md#enumerables-unions-contracts-and-generics).

The rest of this file is the idea as it was.

## Why

A function that takes another one gives its own errors, and those of the function it was given. It cannot name a union of them, since it does not know them.

## The idea

A union written where it is used, without declaring it.

Transactions need it in 0.4, so it comes before the databases. Three items wait for it: [`aggregate_lines`](0056-aggregate-lines.md), the transactions of [`PostgreSql`](0009-postgresql.md), and those of [`Sqlite`](0010-sqlite.md).

## Questions

1. **How is it written?** `|` between variants is refused since 2026-12-18, for declared unions. Is it still refused here?
2. **Only for errors, or everywhere?** Suggestion: only for errors at first, where the need is.
3. **Two unions with the same types in another order**: are they the same? Suggestion: yes.
