# 0063: `vexc --repl`, `vex repl` to try a code quickly on the command line

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## The problem

Today users have to use the playground or save a `test.vex` file to test quickly a code, an output.

## What is known

Other programming languages already allow to try run some code. We could imagine:

- Each time a line starts by `from ...` it is placed on the top of the virtual code that is being ran
- Each `variable` value is stored (to be used in the next command)
- Errors don't break the code: they just appear and keep the state of the previous code that had no errors (to be retried again)
