# 0071: Forms with files

- **Version**: 0.4, after [0011](0011-writing-bytes-to-files.md)
- **Status**: done
- **Needs**: nothing. [0011](0011-writing-bytes-to-files.md) then saves the file

## Why

A page that sends a photo uses a form:

```html
<form method="post" enctype="multipart/form-data">
  <input name="title">
  <input name="photo" type="file">
  <button>Send</button>
</form>
```

Nothing in Vex reads it. Tried on 2026-12-29 with `curl -F title=Dune -F photo=@photo.png`, `request.body()` gives this, where `PNG` is the whole file:

```
--------------------------RhUFdZrNwddWFC0NTTaJzJ
Content-Disposition: form-data; name="title"

Dune
--------------------------RhUFdZrNwddWFC0NTTaJzJ
Content-Disposition: form-data; name="photo"; filename="photo.png"
Content-Type: image/png

PNG
--------------------------RhUFdZrNwddWFC0NTTaJzJ--
```

Saving this body saves a broken photo. Cutting it by hand is long, and easy to get wrong.

## What it looks like

A form is read into a type, like JSON with `request.json<Book>()`:

```typescript
type Upload {
  title: String
  photo: FormFile
}

type Gallery {
  folder: Path
}

async function (gallery: Gallery) add(request: HttpRequest): HttpResponse {
  return match request.form<Upload>() {
    Result.Ok(upload: Upload) -> await gallery.save(photo = upload.photo)
    Result.Error(error: FormError) -> HttpResponse.text(status = HttpStatus.BadRequest, content = error.message())
  }
}

// The program chooses the name of the file, here from its content.
async function (gallery: Gallery) save(photo: FormFile): HttpResponse {
  return match gallery.folder.join(part = photo.content.to_sha256().to_hex()) {
    Result.Ok(path: Path) -> match await File(path = path).create_from_bytes(bytes = photo.content) {
      Result.Ok -> HttpResponse.text(status = HttpStatus.Created, content = "Saved.")
      Result.Error -> HttpResponse.text(status = HttpStatus.InternalServerError, content = "Not saved.")
    }
    Result.Error(error: InvalidPathError) -> HttpResponse.text(status = HttpStatus.InternalServerError, content = error.message())
  }
}
```

Tried with `vexc` on 2026-12-29, with stand-ins for what is missing: the rest of it compiles. Missing are `FormFile`, `FormError` and `request.form<Upload>()`, which this item adds, and `create_from_bytes`, which [0011](0011-writing-bytes-to-files.md) adds.

The type of a field says what it takes, and how many times:

```typescript
type Reservation {
  name: String form "full-name"
  guests: Integer
  day: Date
  time: Time
  note: Maybe<String>
  terms: Boolean
  photos: List<FormFile>
}
```

The same function reads a form without files, which browsers send another way: `full-name=Ada&guests=4`.

## API

<!-- skip -->
```typescript
type FormFile {
  sent_name: String
  sent_type: Maybe<String>
  content: Bytes
}

union FormError {
  FormContentTypeError
  FormSyntaxError
  FormNotUtf8Error
  FormMissingFieldError
  FormDuplicateFieldError
  FormTypeError
  FormValueError
}

function (request: HttpRequest) form<T>(): Result<T, FormError>
```

A program can make a `FormFile` too, to test a function that takes one.

## The types of the fields

| Vex | In the form |
|---|---|
| `String` | Any text. |
| `FormFile` | A file. |
| `Integer`, `Float`, `Decimal` | What `to_integer()`, `to_float()` and `to_decimal()` read, like `12`, `4.5` or `9.90`. |
| `Boolean` | `on` or `true` for `Boolean.True`, `false` or a missing field for `Boolean.False`. |
| `Date` | `2026-12-28` |
| `Time` | `14:30:15`, or `14:30` |
| `DateTime` | `2026-12-28T14:30:15`, or `2026-12-28T14:30` |
| `Instant` | `2026-12-28T13:30:15Z` |
| An enumerable | The name of its variant, like `Published`. |
| `Port`, `Url` | Their text. |

- **Each of them can be in a `Maybe` or in a `List`**, except `Boolean` in a `List`: browsers do not send a box that is not checked, so the list would lose it in silence. Any other type does not compile, and the message names the field.
- **A time with no seconds has 0 seconds.** Browsers leave them out then, as the [standard](https://html.spec.whatwg.org/multipage/common-microsyntaxes.html#valid-normalised-local-date-and-time-string) says. `to_time()` and JSON still refuse such a text.
- **A checked box is `on`**, unless the page gives it a `value`. Nothing is sent for the others, so a missing `Boolean` is `Boolean.False`. A name misspelled in the page is then always `Boolean.False`, and the README says so.
- **There is no `Secret` field.** The body holds the password as it came anyway. A program writes `Secret(value = login.password)`.

## Rules

For the type:

- **The name in the form is the name of the field.** Another one is written after its type, like for JSON and SQL: `name: String form "full-name"`.
- **A missing field is an error**, unless it is a `Maybe`, a `List` or a `Boolean`. A `List` is then empty: a form has no other way to send an empty list.
- **In a `Maybe`, a field left empty is `Maybe.None`.** Browsers send an empty text for it, also for a number or a date. It is one rule for every type, `Maybe<String>` too.
- **Without a `Maybe`, an empty text is a text**: a `String` holds it, and it is an error for an `Integer`.
- **A file field left empty is a missing file.** Browsers send it with an empty name and no bytes. A `List<FormFile>` is then empty. An empty file that has a name is a file.
- **The same name twice is an error**, unless the field is a `List`. A list keeps the order of the form.
- **A name with no field is ignored**, like in JSON. Browsers also send the name of the button, when it has one.
- **A file where the type has a text is an error**, and a text where it has a file is one too.
- **Nothing is trimmed**: ` 12` is not an `Integer`.
- **The line breaks of a text are given as they came.** Browsers send `\r\n` for each line of a `<textarea>`, and the README says so.

For the file:

- **`sent_name` and `sent_type` are what the client wrote**, and both can lie. The word `sent` says so each time they are used.
- **The name is given as it came**, never cut nor cleaned. `curl` can send `../../etc/passwd`. A browser writes a `"` as `%22`, and nothing tells it from a real `%22`, so it stays.
- **A program should choose the name on the disk itself**, like in the sample. `folder.join(part = photo.sent_name)` refuses a `/`, but `"uploads/${photo.sent_name}".to_path()` can leave the folder. The README says so.
- **A part with no type has `Maybe.None`.** [0022](0022-mime.md) will say what a file really is.

For the body:

- **Its content type says that it is a form**: `multipart/form-data`, or `application/x-www-form-urlencoded` for one without files. Any other, or none, is a `FormContentTypeError`.
- **It is read once it came whole**, like with `json`. A form is never half read.
- **A form with files must be a valid one.** These are a `FormSyntaxError`: no boundary in the content type, or one over 70 characters, which is the limit of the standard; no last line; a part with no name; lines that end with `\n` alone; anything before the first line or after the last one; and a part in another encoding, like `base64`.
- **A form without files is read like `query()`**: `+` is a space, and `%` escapes are decoded.
- **Texts and names are UTF-8**, with no byte 0, like `request.text()`. Otherwise it is a `FormNotUtf8Error`.
- **`filename*` is not read.** The [standard](https://www.rfc-editor.org/rfc/rfc7578#section-4.2) forbids it in a form.
- **`max_body_size` is the only limit on size.** It covers the whole form: the files, the texts and the lines between them. The server answers 413 before the handler.
- **Reading takes a time in proportion to the size of the body**, whatever it holds.
- **`content` is a copy**, so a small file does not keep a large body in memory. A form can then take up to twice its size, until the handler ends. The README gives the most memory that bodies take, and must say this too.

## A form from another site

A page of any site can send a form to your server, with the cookies of its visitor. `json` is protected by its content type, and a form is not. `request.body()` and `request.text()` have the same problem today.

`form` does not check it: the protection is for the whole server, in [0072](0072-http-server-origins.md), right after this item. Until then, the README warns about it.

## Not in this item

- **Sending a form with a file** from an `HttpRequest`: another item, for later. It has its own questions, like who chooses the boundary.
- **Reading a form in pieces**, for files too large for the memory: [0019](0019-http-streaming.md).

## Errors

The first mistake found is the one given, like in JSON.

| Error | When | Message |
|---|---|---|
| `FormContentTypeError` | The content type is missing, or is not one of a form. | `The body is not said to be a form: its content type is "application/json".` |
| `FormSyntaxError` | The body is not a valid form. | `The body is not a form: its last line is missing.` |
| `FormNotUtf8Error` | A name or a text is not UTF-8, or holds a byte 0. | `The field "title" is not a UTF-8 text.` |
| `FormMissingFieldError` | A field is missing, or its file was not chosen. | `The field "photo" is missing.` |
| `FormDuplicateFieldError` | A name is there twice, for a field that is not a `List`. | `The field "title" is there twice.` |
| `FormTypeError` | A file came for a text, or a text for a file. | `The field "photo" is a text, not a file.` |
| `FormValueError` | A text is not a number, a date, a variant, or another value of the type. | `The text "four" of the field "guests" is not an Integer.` |

When `enctype` is forgotten in the page, only the name of the photo comes, as a text. The message says it: `The field "photo" is a text, not a file: the page needs enctype="multipart/form-data" on its form.`

## Compiled, `--run` and the playground

All three do the same. The body is read by code written in Vex, in `src/library`: `FormBody` cuts it into fields, `FormHeader` reads the lines before each value, and `FormValue` has a function for each type. The compiler writes the function that calls them for each field, like for the rows of a query. The playground has no network, but `form` also reads a request that the program made itself, like `json` does.

Settled while it was built (2026-12-29):

- **What could be read in two ways is a `FormSyntaxError`**: a name, a file name or a boundary given twice, the same line twice before a value, a line that starts with a space, quotes that do not end, and a value that starts with the boundary.
- **A name is read with or without quotes**, since some programs send `name=title`. A `\` in it is a character like another.
- **`Content-Transfer-Encoding` may be `binary`, `8bit` or `7bit`**, which change nothing.
- **The line break after the last line may be missing**, since some programs leave it out.
- **A file that was not chosen is a wrong field where the type has a text**, and an empty text is one in a `Maybe<FormFile>`. Both are mistakes of the page, and a missing field would not say which one.
- **A wrong text is written in the message as in JSON**, so a line break in it stays in the message as `\n`.
- **A `List` of many short texts takes more than twice the body**: about 30 times for 1,000,000 empty ones, 6 MB that become 187 MB.

## Tests

Requests made by the program, with their content type and their bytes, so no network is needed for most of them:

- the forms of Chrome, Firefox, Safari and `curl`, with texts only, files only, and both. The body that WebKit sent for a page with every kind of field is kept, and Chromium sent the same one. The one of Firefox is written by hand, from the standard: no Firefox was tried;
- the same forms without files, sent the other way;
- each type of field, alone, in a `Maybe` and in a `List`, with no value, an empty one, a wrong one, one and two;
- a box checked, not checked, and with a `value`;
- a time with and without its seconds;
- a file with a 0 in the middle, an empty one, one not chosen, and one that holds a line almost like the boundary;
- the names `../../etc/passwd`, `C:\photo.png`, an empty one, and one with accents or a `"`;
- each `FormSyntaxError`, and a body cut at every byte, which must never crash nor give a value;
- a body over `max_body_size`, sent to a real `HttpServer`;
- a large body of many small parts, whose time must stay in proportion to its size.

## Refused

All of 2026-12-29.

- **A value to ask**, like `request.form()` with `form.file(name = "photo")`. A misspelled name would only be seen while running, and each field would need its own `match`.
- **Only texts and files in the type.** It needs no rule for an empty number nor for a box, but every number and every date would be read by hand.
- **A function for each kind of form.** A page changes from one to the other with one word, `enctype`.
- **Refusing a file name that holds a `/`**: browsers send one when a whole folder is chosen. **Keeping only the part after the last `/`**: it changes a value in silence.
- **`Maybe.Some(value = "")` for a `Maybe<String>` left empty.** It would be a second rule, for a difference that a page almost never shows.
- **`Boolean` with only `true` and `false`**, like in JSON. Each page would need a `value` on its boxes, and each type a `Maybe<Boolean>`, for something that has two states.
- **`request.form<Upload>(origins = [...])`.** It would leave `body()` and `text()` open.
