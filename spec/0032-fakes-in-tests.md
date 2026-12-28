# 0032: Fakes in tests

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

A test that writes files, draws numbers or reads the time depends on the computer, and on luck.

## The idea

Replacing what a program does outside of itself, for one test, without changing the code it tests: `Test(name = ..., run = ...).with(fakes = [File.fake()])`. All of them are written the same way.

- `File`: files kept in memory, then a check of what was written.
- `Random`, to fix the values, and `Clock`, to fix the time.
- `Input`, to give the lines it reads, and `Output`, to check what was written.
- HTTP requests, to give the responses they receive.
- Databases, since 0.4 has them. `Sqlite.in_memory()` may be enough for that.

## Questions

1. **How does a test check what happened?** Perhaps `Assert.written(path = ..., content = ...)`.
2. **Does a side effect that is not faked fail the test?** For now, no.
3. **A seed**, to draw the same values each time, only where it is asked for. The secure source of `Random` has none on purpose: tokens and keys must never be guessed.
