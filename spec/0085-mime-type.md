# 0085: `Mime` and `ContentType`

- **Version**: 0.4
- **Status**: to review
- **Needs**: nothing. [0082](0082-variants.md) helps to build it
- **Blocks**: [0087](0087-accepts.md), and [0022](0022-mime.md), the type of a file from its first bytes

## Why

The type of a content is a `String` everywhere: in `HttpResponse.bytes(content_type = ...)`, in the `sent_type` of a `FormFile`, and in the header `content-type`. `"aplication/json"` compiles. A program that wants better writes its own enumerable, its texts, and the function that reads them.

## What it looks like

```typescript
// application/json
Mime.ApplicationJson.to_string()

// Mime.TextHtml
"text/html".to_mime()

HttpResponse.bytes(status = HttpStatus.Ok, content = photo, content_type = Mime.ImagePng)
```

A header can say more than the type, like `text/html; charset=utf-8`. A `ContentType` has both, apart:

```typescript
// ContentType(mime = Mime.TextHtml, parameters = ["charset": "utf-8"])
"text/html; charset=utf-8".to_content_type()
```

## API

<!-- skip -->
```typescript
enumerable Mime {
  ApplicationJson
  ImagePng
  TextHtml
  // ...
}

function (mime: Mime) to_string(): String
function (text: String) to_mime(): Result<Mime, ConversionError>

type ContentType {
  mime: Mime
  parameters: Map<String, String> = Map<String, String>()
}

function (content_type: ContentType) to_string(): String
function (text: String) to_content_type(): Result<ContentType, ConversionError>
```

## Rules

- **It is an enumerable of the most used types**, the 54 below, and not all those of IANA, to keep it small. One more can be added when people need it.
- **The name of a variant is the text with no mark**, each part with a capital: `image/svg+xml` is `ImageSvgXml`.
- **Any other text is an error of `to_mime()`**, like `application/vnd.acme+json`. The text stays there to read.
- **A text with parameters is an error too**, like `text/html; charset=utf-8`: `to_mime()` leaves out nothing in silence. `to_content_type()` reads it.
- **`content_type = Mime.TextHtml` writes `text/html`**, with no `charset`. Write one with `with_header`, or use `HttpResponse.html`, which already does.
- **A `ContentType` has the parameters in a `Map`**, their names in lowercase, and their values as they were written, without the quotes of `charset="utf-8"`. With none, the map is empty. The same one twice is an error, like a key in JSON.
- **It starts from a text**, so it reads the header of a request, the one of a response and the `sent_type` of a `FormFile`, and the error is never lost.
- **The `sent_type` of a `FormFile` stays a text**, since the client writes what it wants there.
- **Reading starts from the text**, `text.to_mime()`, and not `Mime.parse(value = text)`, which was [refused for `Url`](../DECISIONS.md#http). A text written in the code is read while compiling, like the others.
- **`content_type = ...` only takes a `Mime`** (2027-01-02). Opening it to a `String` can come later, if people need it. Until then, a type that is not in the list is sent with `with_header(name = HttpHeader.ContentType, value = ...)`.
- **The case does not matter when reading**, as the standard says: `Text/HTML` is `Mime.TextHtml`.
- **A program that has its own type named `Mime` stops compiling**, since [no name of a built-in can be declared](../DECISIONS.md#files-of-a-project). The changelog has to say it.

## The types

| Variant | Text |
|---|---|
| `ApplicationAtomXml` | `application/atom+xml` |
| `ApplicationEpubZip` | `application/epub+zip` |
| `ApplicationGzip` | `application/gzip` |
| `ApplicationJson` | `application/json` |
| `ApplicationLdJson` | `application/ld+json` |
| `ApplicationMsword` | `application/msword` |
| `ApplicationOctetStream` | `application/octet-stream` |
| `ApplicationPdf` | `application/pdf` |
| `ApplicationProblemJson` | `application/problem+json` |
| `ApplicationRssXml` | `application/rss+xml` |
| `ApplicationVndMsExcel` | `application/vnd.ms-excel` |
| `ApplicationVndMsPowerpoint` | `application/vnd.ms-powerpoint` |
| `ApplicationVndOpenxmlformatsOfficedocumentPresentationmlPresentation` | `application/vnd.openxmlformats-officedocument.presentationml.presentation` |
| `ApplicationVndOpenxmlformatsOfficedocumentSpreadsheetmlSheet` | `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet` |
| `ApplicationVndOpenxmlformatsOfficedocumentWordprocessingmlDocument` | `application/vnd.openxmlformats-officedocument.wordprocessingml.document` |
| `ApplicationWasm` | `application/wasm` |
| `ApplicationXWwwFormUrlencoded` | `application/x-www-form-urlencoded` |
| `ApplicationXhtmlXml` | `application/xhtml+xml` |
| `ApplicationXml` | `application/xml` |
| `ApplicationYaml` | `application/yaml` |
| `ApplicationZip` | `application/zip` |
| `AudioAac` | `audio/aac` |
| `AudioFlac` | `audio/flac` |
| `AudioMpeg` | `audio/mpeg` |
| `AudioOgg` | `audio/ogg` |
| `AudioWav` | `audio/wav` |
| `AudioWebm` | `audio/webm` |
| `FontOtf` | `font/otf` |
| `FontTtf` | `font/ttf` |
| `FontWoff` | `font/woff` |
| `FontWoff2` | `font/woff2` |
| `ImageAvif` | `image/avif` |
| `ImageGif` | `image/gif` |
| `ImageJpeg` | `image/jpeg` |
| `ImagePng` | `image/png` |
| `ImageSvgXml` | `image/svg+xml` |
| `ImageTiff` | `image/tiff` |
| `ImageVndMicrosoftIcon` | `image/vnd.microsoft.icon` |
| `ImageWebp` | `image/webp` |
| `MultipartFormData` | `multipart/form-data` |
| `TextCalendar` | `text/calendar` |
| `TextCss` | `text/css` |
| `TextCsv` | `text/csv` |
| `TextEventStream` | `text/event-stream` |
| `TextHtml` | `text/html` |
| `TextJavascript` | `text/javascript` |
| `TextMarkdown` | `text/markdown` |
| `TextPlain` | `text/plain` |
| `TextXml` | `text/xml` |
| `VideoMp4` | `video/mp4` |
| `VideoMpeg` | `video/mpeg` |
| `VideoOgg` | `video/ogg` |
| `VideoQuicktime` | `video/quicktime` |
| `VideoWebm` | `video/webm` |

## What programs have to change

`HttpResponse.bytes` was in 0.3, so `content_type = "image/png"` becomes `content_type = Mime.ImagePng`. The message of the compiler can give the variant. Here, 16 files of the tests and the examples give a `content_type`.

## Tests

Every variant, to its text and back. Another case, a type that is not there, parameters, an empty text, and the same texts written in the code. A response with a `Mime`, then with another type given by `with_header`. A `ContentType` with no parameter, one, two, the same one twice, one in quotes with a `;` inside, a missing value, spaces around, and its text read back.

## Refused

- **All the types of IANA** (2027-01-02), which makes a large enumerable, for types that few programs name.
- **`Mime.parse(value = text)`** (2027-01-02), see above.

Families, like `application/scim+json` which is JSON, are for [0022](0022-mime.md).

## Questions

1. **Is `ContentType` right**, with `text.to_content_type()`? Its name has no `Http`, since a mail has a `content-type` too ([0064](0064-mail.md)). Suggestion: yes.
