# 0049: `vex self check` and `vex self update`

- **Version**: later
- **Status**: outline
- **Needs**: [0040](0040-one-binary-per-platform.md)

## Why

Nothing says that a newer version is out.

## The idea

- `vex self check` compares the version installed with the latest one on GitHub.
- `vex self update` installs it.
- The other commands say it too, as a warning.

## Questions

1. **Which commands call the network?** The old roadmap said that compiling, formatting and the language server never do, so they stay fast, work offline, and tell GitHub nothing. A warning on every command is the opposite. Suggestion: only `vex run` and `vex build` look, once a day at most, without waiting for the answer, and a setting turns it off.
2. **In a script or a server that builds**, the warning is noise. Suggestion: only when a person sees the output.
3. **Installed with Homebrew or another tool**, `update` should leave it to that tool.
