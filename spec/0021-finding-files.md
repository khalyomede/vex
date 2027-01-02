# 0021: Finding files

- **Version**: later
- **Status**: outline
- **Needs**: [0020](0020-regular-expressions.md)

## Why

`directory.files(recursive =)` gives every file. Finding some of them means reading all the names, then filtering.

## The idea

`Directory(path = Path(segments = [...])).find_files(pattern = ...)`, with a pattern of 0020 rather than a text the compiler cannot check.

- Links to folders are not followed, as today.
- A folder that cannot match is not opened.

## Questions

1. **Does the pattern see the name, or the whole path?** Suggestion: the path from the folder searched, with functions for its parts.
2. **All at once, or one by one**, for a folder of a million files?
