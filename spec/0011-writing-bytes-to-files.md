# 0011: Writing `Bytes` to a file

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing

## Why

A photo sent to an `HttpServer`, or an image downloaded with an `HttpRequest`, cannot be saved. Reading exists already, with [bytes](../STANDARD_LIBRARY.md#bytes-file).

## What it looks like

```typescript
type Profile {
  photo: Path
}

async function (profile: Profile) save(request: HttpRequest): HttpResponse {
  variable photo: File = File(path = profile.photo)

  return match await photo.create_from_bytes(bytes = request.body()) {
    Result.Ok -> HttpResponse.text(status = HttpStatus.Created, content = "Saved.")
    Result.Error -> HttpResponse.text(status = HttpStatus.InternalServerError, content = "Not saved.")
  }
}
```

## API

<!-- skip -->
```typescript
async function (file: File) create_from_bytes(bytes: Bytes): Result<Nothing, FileCreateError>
async function (file: File) overwrite_from_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
async function (file: File) append_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
async function (writer: FileWriter) append_bytes(bytes: Bytes): Result<Nothing, FileWriteError>
```

## Rules

- **The same rules as for texts**: `create_from_bytes` never replaces a file, `append_bytes` never makes one, and each writes everything or nothing.
- **The same errors**, so nothing new to learn.
- **`create_from_bytes` and `overwrite_from_bytes`**: what is created or replaced is the file, and the bytes are what it is made from.
- **`append_bytes`, like `send_bytes`** of a `WebSocket`: the bytes are what is added or sent, so the short name is exact.
- **A function for bytes, apart from the one for texts**. One function taking either is refused in Vex, since it hides a conversion.
- **`FileWriter.append_bytes` adds no `\n`**, unlike `append_line`.
- **The bytes are written as they are**. A body sent alone, like with `curl --data-binary` or `fetch(url, { body: file })`, is the file. A form with a file (`multipart/form-data`) is not: its body also holds the names of the fields and the lines between them. Reading such a form is [another item](0071-forms-with-files.md).

## Compiled, `--run` and the playground

All three share the code that writes texts today. In the playground, the file is kept in memory.

## Tests

Those of `create`, `overwrite` and `append`, with bytes that are not a text, a 0 in the middle, no bytes at all, and a full disk.
