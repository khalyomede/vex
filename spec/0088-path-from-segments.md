# 0088: A `Path` made from its segments

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing
- **Related**: [0077](0077-url-path.md), whose `UrlPath` is made the same way, and [0089](0089-sqlite-connection.md), which takes a `Path`

## Why

A path with a value inside was made from a text, and the value could lead anywhere. Tried on 2027-01-02, with a `name` that is `../../etc/passwd`:

```typescript
// Result.Ok, for uploads/../../etc/passwd
variable photo: Result<Path, InvalidPathError> = "uploads/${name}".to_path()
```

`Path.from_parts` refused this one, but few people look for it, and it accepted a `name` that is `..`. A [`UrlPath`](0077-url-path.md) is made from a list, where a value always stays one segment. A `Path` now looks the same.

## What it looks like

```typescript
// src/main.vex
variable main: Path = Path(segments = ["src", "main.vex"])

// uploads/photo.png, or an error when the name is no name
variable photo: Result<Path, InvalidPathError> = Path(segments = ["uploads", name])

// /etc/hosts
variable hosts: Path = Path.absolute(segments = ["etc", "hosts"])

// /
variable root: Path = Path.root()
```

## API

<!-- skip -->
```typescript
type Path {
  segments: List<String>
}

function Path.absolute(segments: List<String>): Path
function Path.root(): Path

function (path: Path) join(segment: String): Result<Path, InvalidPathError>
```

`Path(...)` and `Path.absolute(...)` give a `Path` when every segment is written in the code, and a `Result<Path, InvalidPathError>` otherwise, like `Port`.

## Rules

- **It can fail, when a `UrlPath` cannot.** A `/` in a URL is written `%2F`. The name of a file has no way to hold one.
- **What is written in the code is checked while compiling**, also when another segment is only known while running, and around a `${...}`: a `/`, an empty text and an empty list do not compile. The message gives the right list.
- **A value known only while running is one name.** With a `/`, or when it is empty, `.` or `..`, this is an `InvalidPathError`. So it never leads out of the folder that the code says.
- **`.` and `..` written in the code are fine**, like `Path(segments = ["..", "shared"])`: the code then shows where it goes. They are given to the system as they are.
- **A list in a variable is known only while running**, all of it.
- **`join` follows the same rules** for its segment, and always gives a `Result`.
- **`Path(...)` starts from the folder the program runs from**, and `Path.absolute(...)` from `/`. A list that starts with an empty text could say it too, but nobody would guess it.
- **`/` alone is `Path.root()`**, like `UrlPath.root()`.
- **A whole path is still read from a text**, with `text.to_path()`: a setting, or an argument. It accepts `..`, since whoever writes a setting chooses where it leads.
- **Nothing else changes**: making a path never looks at the disk, and two paths are equal when they are written the same.

What it does not do:

- **It has no `segments()`**, for now: nothing needed it. `to_string()` gives its text.
- **It does not follow links.** A link inside the folder can still lead out of it.

## What programs have to change

- **`Path(value = "src/main.vex")`** becomes `Path(segments = ["src", "main.vex"])`. It was in 0.3, and the message gives the new text.
- **`Path.from_parts(parts = ...)`** and **`parts.to_path()`**, on a list, become `Path(segments = ...)`. They would be two other ways to write the same thing.
- **`path.join(part = ...)`** becomes `path.join(segment = ...)`, so there is one word for it.

## Compiled, `--run` and the playground

The same in all three.

## Tests

- Each mistake that the compiler must see, alone, next to a value and around a `${...}`.
- The same texts in a variable, in a list written in the code, in a list in a variable, and given to `join`.
- `..` written in the code next to a value, and in a value.
- `Path.absolute` and `Path.root()`, with `join`, `equals` and `to_string`, and as a default value.
- The ways of 0.3, whose messages must give the new ones.

## Refused

All of 2027-01-02.

- **The name `parts`**, which `Path.from_parts` and `join` had. A `Path` and a `UrlPath` are made the same way, so one word says it for both.
- **Keeping `Path(value = "src/main.vex")` too.** It is shorter, but there would be two ways to write each path.
- **Writing a `/` in another way**, like `UrlPath` does. The file would not have the name that the program gave.
- **Letting a value be `..`**, as `Path.from_parts` did. `["uploads", name]` would lead out of `uploads`.
