# 0023: Capabilities

- **Version**: later
- **Status**: outline
- **Needs**: nothing
- **Blocks**: perhaps [0051](0051-packages.md), see question 2

## Why

A program, or a package it uses, can read any file and call any address. Nothing in the code says so.

## The idea

- The compiler finds what a program does, from the built-ins it uses.
- The program says what it may do: `platform console allow(file_reader = "./invoices", http = "api.stripe.com")`.
- Both are checked against each other while compiling, and while running for the paths and addresses that the program builds. A folder that is not allowed gives an error the program handles, like a `FileWriteError`.
- The permissions are in the program, never given to the command. The same code always compiles the same way, and a review shows when they change.
- A side effect that is not allowed does not compile, and the message says what to add:

```text
main.vex:12:48
error: capability_missing
message: The function "log" of "FileLogger" writes files, but the program does not allow it. Add allow(file_writer = "./logs") after "platform console", with the folder it may write to, or remove the write.
```

- Each function shows what it does, with nothing to write in the code: the editor says it above the function, like "reads files, calls HTTP", and a command lists them.

## Refused already

Side effects given as parameters, `uses (File)` on functions, and permissions given to the command (2026-12-23).

## Questions

1. **Databases and `Tcp`** arrive in 0.4, so they need names here too, like `tcp = "localhost:5432"`.
2. **Before or after [packages](0051-packages.md)?** Suggestion: before. It is what makes it safe to use the code of someone else.
