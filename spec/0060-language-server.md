# 0060: What a name is, and where it is declared

- **Version**: 0.4
- **Status**: done
- **Needs**: [0075](0075-documentation.md)
- **Related**: [0076](0076-modules-are-folders.md), [0051](0051-packages.md)

## Why

The editor shows errors, formats and suggests. It did not answer the question asked most: what is this?

## The idea

- **Hover**: how a name is declared, with its documentation. Done on 2026-12-30.
- **Going to a declaration**: from a name to the line that declares it. Done on 2026-12-31.

The documentation of your own code is written with `doc`, in [0075](0075-documentation.md). That of a built-in is the one of the README, so it is written once.

## Hover

- **The declaration comes first**, then its `doc`, then each parameter or field that has one, with its text.
- **A function that is called shows the types of this call**: `List<String>`, not `List<U>`. When the call has a mistake, it shows what is known.
- **A built-in shows the first paragraph of its section** in the README, then a link to the section. An error without a section shows its line in the table of errors. The build puts these texts inside `vexc`, about 100 KB, and a test refuses a built-in with no text.
- **The name of an argument** shows its type and its default value, and its `doc`. For a built-in, only the link follows: the text is about the function.
- **An argument that fills a field** shows the `json`, `sql` and `form` of this field too, as where it is declared. A parameter of `new` has none, even with the name of a field.
- **A function that a contract asks for, with no `doc`**, shows the one of the contract, and says "From the contract Shape". Its parameters do too.
- **The value that a function is called on** has the `doc` of its type.
- **A variable** shows its type. In an arm of a `match`, it is the one of this arm.
- **Words like `try` and `match` show nothing**, and neither does a type parameter.
- **A `doc` is shown as it is written**, not as Markdown. An editor that does not read Markdown gets plain text.
- **20 fields, variants or types are shown at most**, then how many more there are.
- **Code that is not finished is not a problem**, as for [autocomplete](0074-autocomplete.md).

### How

`module Hover`, in `src/vexc.ml`, uses what autocomplete found: the name under the mouse is replaced by one that the file does not have, and the checker says what is expected there. The real name is then looked for among the fields, the functions, the variables or the types that can be there. A declaration is found by its place. `documentation`, in `src/build.ml`, takes the texts out of the README.

## Going to a declaration

- **Through a contract**, it goes to the line of the contract. Going to the types that implement it is another command, for later.
- **For a built-in**, it goes nowhere: it has no file in the project, and the hover links to the README.
- **A renamed import**, like `Server as McpServer`, goes to the type itself: see [0076](0076-modules-are-folders.md).
- **A type that is made** goes to its `new`, when it has one, as its hover shows it.
- **An argument** goes to the parameter, or to the field that it fills.
- **A name that is declared there** goes to itself.
- **A word that a hover says nothing of** goes nowhere: a type parameter, or the folder of an import.

### How

`Hover` already finds where each name is declared, for its `doc`. `Hover.declaration` gives this place, and `lsp_declaration` answers `textDocument/definition` with it. The programs of `tests/hovers` are asked both questions: `tests/declarations` has the lines that they lead to.

## Refused

- A file made by `vexc` for each built-in, which can only be read: the README says more.
- Renaming, and finding every use of a name: not for now.
- Neovim, Zed and Helix, which will have a spec of their own. Zed and Helix color code with a Tree-sitter grammar, which Vex does not have.
