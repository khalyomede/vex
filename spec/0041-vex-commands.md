# 0041: The commands of `vex`

- **Version**: later
- **Status**: outline
- **Needs**: [0040](0040-one-binary-per-platform.md)
- **Blocks**: [0042](0042-breaking-changes.md), [0046](0046-simulated-concurrency.md), [0051](0051-packages.md)

## The idea

| Command | What it does |
|---|---|
| `vex run` | Runs a program with no executable, like `vexc --run`. |
| `vex build` | Makes an executable. |
| `vex build --quick` | The same, compiled sooner, for a slower program. |
| `vex build --os linux` | Makes one for another system. |
| `vex test`, `vex test --filter` | Runs every test of the project, or [some of them](0039-filtering-tests.md). |
| `vex todos`, `vex todos --fail` | Lists the todos, like `vexc --todos`. |
| `vex format` | Formats, like `vexc --format`. |
| `vex watch` | Runs the program again each time one of its files changes. |

- **`vex build` makes the fastest program**, and `--quick` is for the one who writes it. Forgetting `--quick` makes the author wait a little. The other way round, a forgotten option would give a slower program to users.
- **`vex watch` also looks at the imported files.** It stops a server and frees its port before starting the new one. When the new code does not compile, it shows the errors and keeps the old one running.
- **A standard layout for a project** comes with it, so the commands know where to look.

The others have their own spec: [`vex check breaking`](0042-breaking-changes.md), [`vex check concurrency`](0046-simulated-concurrency.md), [`vex self`](0049-self-check-and-update.md) and [`vex package`](0051-packages.md).

## Questions

1. **`vex build --os linux`** needs a C compiler for that system. Which one, and who installs it?
