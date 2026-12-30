# 0060: The rest of the language server

- **Version**: later
- **Status**: to review
- **Needs**: [0075](0075-documentation.md)

## Why

The editor shows errors and formats. It does not answer the question asked most: what is this?

## The idea

- The type and the documentation of a value or a function, on hover.
- Going to where a name is declared.
- How to set it up in Neovim, Zed and Helix.

The documentation of your own code is written with `doc`, in [0075](0075-documentation.md), which comes first. That of a built-in is the one of the README, so it is written once.

[Autocomplete](0074-autocomplete.md) came first, on 2026-12-30: it finds the type of any value, which hover needs too. Hover is next, then going to a declaration.

## Questions

1. **What does a hover show?** Suggestion: the declaration first, then its `doc`, then each parameter or field that has one, with its text. A generic function shows the types of this call: `List<String>`, not `List<U>`. Words like `try` and `match` show nothing.
2. **How much of the README for a built-in?** Suggestion: the first paragraph of its section, then a link to the section. The build puts these paragraphs inside `vexc`, about 50 KB. The built-ins with no section, like `Assert`, `Test` and `Task`, get one, and a test refuses a built-in with no text.
3. **What about a function that a contract asks for, when it has no `doc`?** Suggestion: show the one of the contract, and say where it comes from: "From the contract Shape".
4. **Where does going to a declaration lead, for a function called through a contract?** Suggestion: to its line in the contract. Going to the types that implement it is another command, for later.
5. **And for a built-in, which has no file in the project?** Suggestion: nowhere, since the hover links to the README. The other choice is a file made by `vexc`, which can only be read.
6. **What goes in this spec?** Suggestion: hover first, then going to a declaration, both in 0.4. Neovim, Zed and Helix get a spec of their own: Zed and Helix color code with a Tree-sitter grammar, which Vex does not have. Renaming, and finding every use of a name, stay out for now.
