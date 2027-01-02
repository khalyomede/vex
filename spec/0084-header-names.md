# 0084: The name of a header, and of others, as a text

- **Version**: 0.4
- **Status**: accepted
- **Needs**: nothing
- **Blocks**: [0086](0086-headers.md), which finds a header by this name

## Why

`HttpHeader.ContentType` is the header `content-type`, but nothing gives this text. `to_string()` does not exist, and the only function there looks right and is not:

```typescript
// "ContentType", with the quotes
HttpHeader.ContentType.to_json()
```

So a program writes the name by hand, where a mistake is only seen while running.

## What it looks like

```typescript
// content-type
HttpHeader.ContentType.to_string()
```

## API

<!-- skip -->
```typescript
function (header: HttpHeader) to_string(): String
function (method: HttpMethod) to_string(): String
function (scheme: UrlScheme) to_string(): String
function (domain: Domain) to_string(): String
function (timezone: Timezone) to_string(): String
```

## Rules

- **The others with one official text get one too**: `GET`, `https`, `com` and `Europe/Paris`. Not `Month` nor `Weekday`, whose text depends on the language, nor `HttpStatus`, which has `code()`.
- **The name of a header is in lowercase**, as in the documentation, in `headers()`, and as `with_header` writes it.
- **It goes in `"${...}"`**, like every type with a `to_string()`.
- **`to_json()` stays**, and still gives `"ContentType"`. It makes sense for an enumerable: it is how a field that holds one is written, like `{"number":"42","status":"Paid"}`, and `parse_json` reads the same name back. Another rule for `HttpHeader` alone would be a hidden one.
- **A program that added its own `to_string` to one of them stops compiling**, which is allowed today. The changelog has to say it.

## Tests

Every header, compared with what `with_header` sends, and every variant of the four others. `name.to_timezone()` reads back what the `to_string()` of a `Timezone` gives.
