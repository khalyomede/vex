# 0050: Modules with one level

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

A name is already declared once in a project. So `app.geography` tells nothing apart, and only follows the folders.

## The idea

Every file starts with `module app`. Folders only sort files, and moving one changes nothing in the code.

## Questions

1. **It breaks every project with folders**, so the sooner the better. Suggestion: before 1.0, with `vexc --format` making the change.
2. **It must come before [packages](0051-packages.md)**, which will import `from` something else than `app`.
