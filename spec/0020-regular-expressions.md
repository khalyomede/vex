# 0020: Type-safe regular expressions

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

A regular expression is a small language inside a text, that the compiler cannot check and that few people read easily.

## The idea

A pattern made of functions, like a query: `RegularExpression.start_with(...).and(...)`.

- A pattern that means nothing does not compile.
- What it captures has a name and a type, so reading a group that does not exist does not compile.
- Its time is always in proportion to the text. Usual engines can take years on a short text made for that, which is a known way to block a server.

## Questions

1. **Which words?** `start_with`, `digits`, `one_of`, `optional`, `repeated`... to choose from real examples: a date, an email, a line of a log.
2. **Counted in symbols or in letters of the alphabet of Unicode?** Suggestion: symbols, like the rest of `String`.
3. **Reading a usual pattern**, like `"[a-z]+"`, written in the code? Suggestion: no.
