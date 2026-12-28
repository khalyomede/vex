# 0034: `Secret<T>`

- **Version**: 0.4
- **Status**: outline
- **Needs**: nothing

## Why

A password in a log is a common leak, and it is an accident each time.

## The idea

A value that must not leak. It cannot go in a `${...}`, in `Output.log` or in `to_json()`. The code has to ask for the value inside, like `token.reveal()`, which is easy to find in a review.

It comes before [`PostgreSql`](0009-postgresql.md), whose password is the first one: adding it later would break every program that connects.

<!-- skip -->
```typescript
type Secret<T> {
  value: T
}

function (secret: Secret<T>) reveal(): T
```

`secret.value` does not compile: `reveal()` is the only way to read what is inside.

## Questions

1. **Comparing two secrets** should always take the same time, as `equals` does on `Bytes`: see [0007](0007-hmac.md). Suggestion: `equals` does it here too, also for a `Secret<String>`.
2. **Is the memory wiped** when a secret is freed? Suggestion: yes, it is one line of C.
