# 0034: `Secret<T>`

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing

## Why

A password in a log is a common leak, and it is an accident each time.

It comes before [`PostgreSql`](0009-postgresql.md), whose password is the first one: adding it later would break every program that connects.

## What it looks like

```typescript
type Account {
  name: String
  password: Secret<String>
}

variable ada: Account = Account(name = "ada", password = Secret(value = "correct horse"))

// "correct horse"
variable password: String = ada.password.reveal()

// Boolean.False
variable accepted: Boolean = ada.password.equals(value = Secret(value = "correct house"))
```

## API

<!-- skip -->
```typescript
Secret(value: T): Secret<T>

function (secret: Secret<T>) reveal(): T
function (secret: Secret<T>) equals(value: Secret<T>): Boolean
```

## Rules

- **`reveal()` is the only way to read it**, and it is easy to find in a review. `"${secret}"`, `secret.value`, `to_string()` and `to_json()` do not compile, and each message says to use `reveal()` or why.
- **A type with a `Secret` inside has no JSON form**, to write it or to read it.
- **`Assert.equal` compares secrets**, and writes `Secret(value = ...)` in its message: the results of tests end in logs too.
- **`equals` always reads both values to the end**, also for a `Secret<String>`. Its time does not tell where they differ. It can tell the length of a text, how many items a list has, and which type of a union it is.
- **A `Map` or a `Set` in a `Secret` cannot be compared**: the time to look for a key would tell which ones are there.
- **The memory is filled with zeros after the last use**, in a compiled program. This covers everything inside, like the texts of a type, and what `reveal()` gave.
- **What is made from a revealed value is an ordinary value**, like a longer text. So is what the secret was taken from. The README says it.
- **It holds any value**, but `Nothing`: it would hide nothing.
- **It is not a key** of a `Map` or a value of a `Set`, and no function can be added to it.

## How it is built

- **A kind of type of its own in `vexc`**, `T_secret`. A part of the compiler that does not know it refuses it, instead of showing what it holds.
- **In C, a pointer to a block of its own**, also for a number: only blocks can be filled with zeros.
- **Making a `Secret` marks every block it holds**, with one bit of the counter in front of each block. Whoever is the last to use a marked block, `vex_free` fills it with zeros. Nothing grows a marked block in place: what is made from it goes to an ordinary one.
- **A block larger than 4 GB** only has its first 4 GB filled, since its size is kept on 32 bits.
- **A text written in the code is never filled**: it is in the file of the program anyway.

## Compiled, `--run` and the playground

The same everywhere, but for the memory: `--run` and the playground leave it to OCaml and to the browser, so nothing is filled with zeros. The README says it.

## Speed

Measured on 2026-12-29, on a Mac. Comparing two secrets with a text of 20,000 characters takes 0.77 µs when they are the same, and as long when they differ at the start, in the middle, at the end or in another field. With gcc, in Docker, it is about 1 µs in each case. Programs with no `Secret` take the same time as before.

## What programs must adapt

`Secret` becomes a built-in name. A type of a program with this name needs another one.

## Tests

What compiles and what does not, secrets inside every kind of value, and a million of them in a loop. One test looks at each block that a program gives back, and fails when a secret is still in it.

## Not in this version

- **Reading a `Secret` from JSON**, like the password of a login. The program reads a `String`, then puts it in a `Secret`. It can come later without breaking programs, but a type would then have only one direction: reading, and not writing.
- **Comparing maps and sets** in a `Secret`.
