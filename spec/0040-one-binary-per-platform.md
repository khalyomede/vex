# 0040: `vex`, ready to use on each system

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

Installing Vex means building it, with OCaml.

## The idea

One file to download for each system and processor: macOS and Linux, on ARM and x86-64. Windows goes through WSL, as decided. The command is then `vex`, and `vexc` goes away.

- A new version is built, tested on each system and published by the same script.
- An installation in one command, that checks what it downloads.

## Questions

1. **A C compiler is still needed** to compile a program, though not to run one with `vex run`. Suggestion: say so clearly, and look again at shipping one with it.
2. **OpenSSL and SQLite**, if [0003](0003-tls.md) and [0010](0010-sqlite.md) use those of the system: `vex` itself would need them to start.
3. **A signed program on macOS** needs a paid account at Apple. Without it, the system warns people.
