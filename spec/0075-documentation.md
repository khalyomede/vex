# 0075: `doc`, the documentation of your code

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing

## Why

The editor will soon show what a name is, on hover: see [0060](0060-language-server.md). For a built-in, the text comes from the README. For your own code, nothing says which text is documentation, and which one is a note for whoever changes the code: both are written with `//`.

## What it looks like

```typescript
type Book doc "Represents a book." {
  id: Integer doc "The number on its label."
  title: String json "bookTitle" doc "The title on its cover."
}

function (book: Book) shorten(
  max: Integer doc "How many characters are kept.",
  ending: String = "..." doc "Written after a title that was cut."
): String doc "Gives the first characters of the title." {
  // ...
}
```

## Rules

Where it goes:

- **`doc` always comes last**: after the type, the default value, and the names for `json`, `sql` and `form`. When there is a `{`, it comes just before.
- **These can have one**: a type and its fields, a function and its parameters, `new` and static functions too, a contract and its functions, an enumerable and its variants, a union and its members.
- **So do the parameters in the type of a function**, like `allows: function (present: Integer doc "Those already there."): Boolean`. It is the only place that can say what `present` is.
- **The receiver has none**: its type has one already.
- **A variable has none**: only the code around it can use it, and that code can have a `//` comment.
- **A function without a name has none**, nor do its parameters. Who calls it only sees the parameter or the field that holds it, which has its own `doc`.
- **There is nothing for the result nor for the errors.** The text of the function says what it gives, and each error is a type with its own `doc`.

What it holds:

- **A text written in the code**, with no `${...}`, like for `json`.
- **One line, between `"`**, on the line of what it describes. A text on several lines, with `"""`, does not compile: this first version stays simple. So a `doc` cannot have a `"` inside, since no text on one line can.
- **An empty text does not compile**, nor a second `doc` for the same thing.
- **It is shown as it is written**, not read as Markdown.

What it changes:

- **It is never required.** Code without it compiles, and the editor shows its declaration alone.
- **It changes nothing in the program.** It is not in the compiled file, and it is not a part of the type: a function keeps the promise of its contract with another `doc`, or with none.
- **A `//` comment is never documentation.** It is a note for whoever changes the code, and the editor does not show it.
- **`doc` stays free as a name**, like `json`: a field can be written `doc: String`.

## How it is built

The parser reads `json`, `sql` and `form` after a field already. `doc` is read the same way, in more places. The text is kept with what it describes, so there is no name to match.

## Tests

- A `doc` in each place, with a default value, `json`, `sql` and `form`.
- What must not compile: an empty text, a `${...}`, a `"""`, two of them, one before a default value or before `json`, one on a receiver, on a variable and on a function without a name.
- A field, a parameter and a function named `doc`.
- A contract, with a type that has another `doc`, and one that has none.
- The formatter, on each of them.
- Autocomplete and syntax errors, in a declaration that has some.

## Refused

All of 2026-12-30.

- **`/// title: The title of the book.` above the declaration.** Each name is written twice, so a rename is done in two places. `/// open:` can be the function or its parameter, when both have this name. And writing `//` by mistake hides the documentation, with no error.
- **Tags in a comment, like `// @param max`.** The name is written twice too.
- **A `//` comment above each thing.** It writes no name twice, but a note for whoever changes the code would become documentation.
- **`doc` before the result of a function**, like `) doc "..." : String`. It cuts the signature in two, and is not last as it is everywhere else.
- **A text on several lines**, for now. It can be added later, and no program would have to change.
- **`doc` alone on the next line.** It would look like a field, and be a second way to write the same thing.
- **Reading the text as Markdown.** `List<Book>` could lose its `<Book>`, and nothing would say so.
