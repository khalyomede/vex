# 0038: Deleting a folder and what it holds

- **Version**: later
- **Status**: outline
- **Needs**: [0013](0013-default-values.md)

## Why

`Directory.delete()` only deletes an empty folder. Emptying one by hand is long.

## The idea

`directory.delete(only_if_empty = Boolean.False)`. The default stays `Boolean.True`, as today, so a program that says nothing never deletes more than before.

- A link is deleted, never what it leads to.

## Questions

1. **It fails in the middle**, on a file it may not delete. What is already gone stays gone. Which error says how far it went?
2. **Is `Boolean.False` clear enough** for something that cannot be undone? A function of its own, like `delete_with_content()`, is easier to find in a review. Suggestion: the function.
