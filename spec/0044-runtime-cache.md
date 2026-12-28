# 0044: Keeping the compiled runtime

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

The C code behind the built-ins is compiled again with each program, though it does not change. The more Vex has, the slower each build is.

## The idea

Compiling it once, and using it again in the next builds. Only the code of the program is then compiled.

## Questions

1. **Where does it live?** Suggestion: the usual cache folder of the system, with the version of `vexc` and of the C compiler in its name.
2. **The C compiler improves the runtime and the program together.** Apart, programs get slower. Suggestion: only for quick builds, and measure.
