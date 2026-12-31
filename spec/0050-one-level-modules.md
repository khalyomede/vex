# 0050: Modules with one level

- **Version**: later
- **Status**: deprecated
- **Replaced by**: [0076](0076-modules-are-folders.md)

## Why it was replaced

On 2026-12-31. This spec wanted folders to mean nothing, since a name is only declared once in a project. With [packages](0051-packages.md), two people will declare the same name, and only the folder tells them apart. So [0076](0076-modules-are-folders.md) does the opposite: `app` goes away, and a module is its folder.

One thing stays from this idea: there is one level. The modules of a project are side by side, and none has a dot in its name.

The rest of this file is the idea as it was.

## Why

A name is already declared once in a project. So `app.geography` tells nothing apart, and only follows the folders.

## The idea

Every file starts with `module app`. Folders only sort files, and moving one changes nothing in the code.

## Questions

1. **It breaks every project with folders**, so the sooner the better. Suggestion: before 1.0, with `vexc --format` making the change.
2. **It must come before [packages](0051-packages.md)**, which will import `from` something else than `app`.
