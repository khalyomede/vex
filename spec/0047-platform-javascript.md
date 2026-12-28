# 0047: `platform javascript`

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

A web site needs a language that browsers run. The server and the page could then share their types.

## The idea

`platform javascript`, with a target, compiles Vex to JavaScript, with built-ins for the browser, like the page and network requests.

- What a console program uses, like `File`, does not compile there.
- The playground already runs Vex in a browser, but through the interpreter.

## Questions

1. **How is the target written?** `platform javascript { target: ... }` in the roadmap would be the only `:` for a value in Vex. Suggestion: `platform javascript(target = ...)`, like `allow(...)` in [0023](0023-capabilities.md).
2. **An `Integer` has 64 bits**, and a number of JavaScript is exact up to 53. `BigInt` is right, and slower.
3. **Node.js** as another target, as the old roadmap said, or only browsers?
