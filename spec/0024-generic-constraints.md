# 0024: Constraints on type parameters

- **Version**: later
- **Status**: outline
- **Needs**: nothing
- **Related**: [0083](0083-functions-on-any-type.md), your own functions on a `List<T>`

## Why

Inside generic code, a `T` can be stored and given back, but nothing else: it cannot be compared, shown or asked anything.

## The idea

Saying what a `T` must allow, like being compared or keeping a contract, so generic code can call its functions.

## Questions

1. **How is it written?** Perhaps with the word types already use: `type Sorted<T implements Comparable>`.
2. **Which built-in contracts are needed?** Being compared, being shown, and being a key of a `Map` (see [0053](0053-own-types-as-keys.md)).
