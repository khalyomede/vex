# 0048: `platform html`

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

Many pages never change once they are written: a documentation, a personal site.

## The idea

A program that gives a page while compiling, and makes a `.html` file rather than an executable. A tag that is not closed, or an attribute that does not exist, does not compile.

## Questions

1. **How is a page written?** This is the whole question: types for tags, or a syntax of its own?
2. **Can it read files while compiling**, like articles? Nothing does today.
3. **Styles and scripts**: texts, or checked too? With [0047](0047-platform-javascript.md), a script could be Vex.
4. **Useful for `HttpServer` too**: `HttpResponse.html` takes a text today. Suggestion: start with the types for a page, that both would use.
