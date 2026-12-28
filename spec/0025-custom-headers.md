# 0025: Custom headers

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

`with_header` only takes the names of `HttpHeader`, so `X-Request-Id`, or the key of many APIs, cannot be sent.

## The idea

`HttpHeader.Custom(name = "X-Request-Id")`.

- The name is checked while compiling when it is written in the code.
- One that `HttpHeader` already has is refused, so each header is written in one way.
- Those that the server writes itself, like `content-length`, stay refused.

## Questions

1. **A variant with a value does not exist in Vex**: the variants of an enumerable are only names, as decided on 2026-12-18. So `HttpHeader.Custom(name = ...)` would be the only one. Suggestion: a static function, `HttpHeader.custom(name = ...)`, or a function of its own, `with_custom_header(name =, value =)`, which changes nothing in the language.
