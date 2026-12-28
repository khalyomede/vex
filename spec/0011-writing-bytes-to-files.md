# 0011: Writing `Bytes` to a file

- **Version**: 0.4
- **Status**: to review
- **Needs**: nothing

## Why

A photo sent to an `HttpServer`, or an image downloaded with an `HttpRequest`, cannot be saved. Reading exists already, with [bytes](../README.md#bytes-file).

## What it looks like

```typescript
type Upload {
  photo: Bytes
}

async function (upload: Upload) save(): Result<Nothing, FileCreateError> {
  return await File(path = Path(value = "photo.jpg")).create_bytes(bytes = upload.photo)
}
```

## API

<!-- skip -->
```typescript
async function (file: File) create_bytes(bytes: Bytes): Result<Nothing, FileCreateError>
async function (file: File) overwrite_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
async function (file: File) append_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
async function (writer: FileWriter) append_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
```

## Rules

- **The same rules as for texts**: `create_bytes` never replaces a file, `append_bytes` never makes one, and each writes everything or nothing.
- **The same errors**, so nothing new to learn.
- **The names follow `send_bytes`** of a `WebSocket`. One function taking a text or bytes is refused in Vex, since it hides a conversion.
- **`FileWriter.append_bytes` adds no `\n`**, unlike `append_line`.

## Compiled, `--run` and the playground

All three share the code that writes texts today. In the playground, the file is kept in memory.

## Tests

Those of `create`, `overwrite` and `append`, with bytes that are not a text, a 0 in the middle, no bytes at all, and a full disk.

## Questions

1. **`create_bytes` or `create_from_bytes`?** Suggestion: the first, shorter and like `send_bytes`.
