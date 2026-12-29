# 0068: Generic unions

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing

## Why

Only a type could be generic before. A union could not have type parameters, nor hold a generic type. So a function made for any program could not give back one of several cases that each hold a value of that program.

The transactions of [`PostgreSql`](0009-postgresql.md#transactions) are the first to need it: they end with a commit or a rollback, and each can give a value of its own type.

## What it looks like

<!-- skip -->
```typescript
type SqlCommit<Committed> {
  value: Committed
}

type SqlRollback<RolledBack> {
  value: RolledBack
}

union SqlTransactionOutcome<Committed, RolledBack> {
  SqlCommit<Committed>
  SqlRollback<RolledBack>
}
```

An arm names the type alone, and reads the value in the variable, as in any [union](../README.md#unions):

<!-- skip -->
```typescript
variable outcome: SqlTransactionOutcome<Integer, String> = SqlCommit(value = 12)

variable message: String = match outcome {
  SqlCommit -> "${outcome.value} books archived."
  SqlRollback -> "Nothing changed: ${outcome.value}"
}
```

Programs can write their own, like a tree of anything:

<!-- skip -->
```typescript
type Leaf<T> {
  value: T
}

type Branch<T> {
  left: Tree<T>
  right: Tree<T>
}

union Tree<T> {
  Leaf<T>
  Branch<T>
}
```

Before, this took the two types and the union again for each kind of value.

## Rules

- **Type parameters are written as on a type**, after the name of the union, and each use says what they are: `Tree<Integer>`.
- **Each type parameter is used by at least one member.** One that none uses is refused where it is written, as for functions.
- **A member is a type, never a type parameter.** `union Either<A, B> { A  B }` is refused: an arm would have no type to name, and `A` and `B` could be the same one.
- **An arm names the type alone**, `SqlCommit ->` and not `SqlCommit<Integer> ->`. The variable already says its types.
- **A union holds a generic type once.** `Page<Book>` and `Page<User>` in the same one is refused: their arms would look the same, and `--run` could not tell them apart. Two types with their own names say more.
- **A generic union can be in another one**, like `union Garden<T> { Tree<T>  EmptyGarden }`, as for other unions.
- **A value with nothing to hold is made with nothing**: `SqlCommit()` for an `SqlCommit<Nothing>`, like `Result.Ok` for a `Result<Nothing, ...>`. Giving the field is refused, and so is reading it.
- **What they stand for is found from where the value goes**, as for a generic type. Nothing is guessed.
- **A `Tree<Rgb>` is not a `Tree<Color>`**, like a `Page<Rgb>` is not a `Page<Color>` today.
- **A union with no type parameters can hold a generic type too**, whose types are then written: `union Shelf { Page<Book>  EmptyShelf }`.
- **A union that holds itself with a larger type each time is refused**, like a type that does.
- **`equals` works as for other unions**, and there is no JSON either, until [0029](0029-unions-in-json.md).

## How it is built

- **The compiler knows a union by its name only**, in about 50 places. It needs its types too, like a generic type has.
- **Compiled, each use is a union of its own**, like each use of a generic type.
- **With `--run`, a value only knows the name of its type**, not what its type parameters are. This is why a union holds a generic type only once.

## Tests

- The transaction and the tree above, compiled and with `--run`, with nothing left in memory.
- Each refusal, with its message: a type parameter that no member uses, one that is a member, a wrong number of types, and a missing arm.
- A generic union inside a list, a `Maybe`, a `Result`, a generic type and another union.

## Not in this version

- **Generic unions of errors**: an error cannot be generic.
- **Generic enumerables**: their variants hold no value.
- **A generic union that keeps a contract**: a generic type cannot keep one before [0024](0024-generic-constraints.md).
- **`Result` and `Maybe` do not change.** They look like generic unions, but their variants keep their own way to be written.
