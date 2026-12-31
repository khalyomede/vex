# 0079: Lists of `Result`s that nothing reads

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing
- **Related**: [0078](0078-each.md), whose `each` gives one error back instead of a list, and [0026](0026-unused-variables.md), for a parameter that holds a `Result`

Done on 2026-12-31.

## Why

A stored `Result` must be read, also inside a list. But any use of the list counted as reading it, even one that looks at no item. This was tried on 2026-12-31. When the disk was full, it wrote nothing and ended with `0`:

```typescript
variable written: List<Result<Nothing, OutputError>> = await names.map(with = async function (name: String): Result<Nothing, OutputError> {
  return await Output.log(message = name)
})

return match written.is_empty() {
  Boolean.True -> 0
  Boolean.False -> 0
}
```

## What it does

`length()` and `is_empty()` do not count as reading a list or a map that holds `Result`s or `Maybe`s, and neither do the `keys()` and the `has(key = ...)` of a map. A `Set` holds none, since its values are compared. This does not compile any more:

```
"written" is only counted, so the errors it holds would be lost.
length() and is_empty() do not look at them. Look for one, for example with find, and match it.

No value of "prices" is read, so the errors it holds would be lost.
length(), is_empty(), keys() and has() do not look at them. Look for one, for example with values() and find, and match it.
```

- **A name in an arm** follows the same rule: `Result.Ok(orders: List<Result<...>>) -> orders.length()`.
- **A list counted where it is made** is refused there: `names.map(...).is_empty()`, or `[first, second].length()`. It has no name, so nothing could read it later.
- **The keys can lead to the values**: `prices.keys().map(...)`, whose function calls `prices.get(key = key)`, reads them.
- **What `filter` gives can be counted.** Its function looked at each item, so `failures.is_empty()` is a good way to ask whether one failed.
- **A field can be counted**, like `answers.numbers.length()`: the value that holds it can be read elsewhere. Vex does not follow a `Result` in a field of a type.

## What it found

Nothing in the examples, the README or the library had to change. Six programs of the tests did:

- `[first, second, third].length()` stored three `Result`s, and looked at none.
- `websocket_room_crowd_ok` counted 40,000 results that were all errors, and did not say so. They are the right ones: the server closes the socket. The test now checks it.

## Answers

They are the suggestions of the first version of this spec.

1. **What about `append`?** It gives the same items in another list, so it does not read them: what it gives must be read. The same goes for every other function that gives a list of `Result`s, but `filter`.
2. **What about `get`, `first` and `last`?** They look at one item, and the errors of the others are lost: an example of the README did this until 2026-12-31. They still count, since a program can have a reason to look at only one.
3. **What about a function that never reads its item**, given to `map` or to `filter`? It is a parameter that holds a `Result`, so it belongs to [0026](0026-unused-variables.md).

## Not covered

- `entry.key`, on an `Entry` whose value is a `Result`, looks at the key only, and still counts as reading the entry. Refusing it would also refuse a good program: `prices.entries().find(...)`, whose function looks at the values, then `entry.key`, to say which one failed.
- A function of yours that gives a list made by `filter`: `shop.failed().length()` does not compile, since its type does not say that each item was looked at. Count in that function, or give what the errors say instead of the `Result`s.
