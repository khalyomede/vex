# 0035: Named errors

- **Version**: 0.4
- **Status**: done
- **Needs**: nothing
- **Blocks**: [0058](0058-linter.md)
- **Related**: [0060](0060-language-server.md), whose hover already links to the documentation

Done on 2027-01-01.

## Why

A message can change, and two can look alike. Nothing gives an error a name to search for, and nothing leads from an error to the part of the documentation that explains it.

## The idea

Every error of the compiler has the same shape: where it is, its name, its message, then a link to the section of the documentation about it.

```text
main.vex:7:8
error: missing_arm
message: This match is not exhaustive, because Boolean.False is missing.
documentation: https://github.com/khalyomede/vex/blob/main/README.md#conditions

main.vex:24:5
error: not_a_type
message: Red is not a type. A union joins existing types.
To declare your own variants, write
    enumerable Color {
        Red
        ...
    }
documentation: https://github.com/khalyomede/vex/blob/main/README.md#unions

2 errors.
```

## Rules

- **A name is for a kind of mistake**, not for a text. The errors that are corrected the same way share one: every "is never read, so its error would be lost" is `unread_result`, whatever holds the `Result`. The message says the details.
- **A name never changes once it is released.** A message can be written better, or split in two, and keep its name.
- **The start of a name says what kind of mistake it is**:
  - `unknown_`: nothing has this name;
  - `missing_`: something has to be added;
  - `duplicate_`: something is there twice;
  - `unused_`, `unread_`, `useless_`: something has no effect, or would be lost;
  - `invalid_`: it is never right, like the port 70000;
  - `wrong_`: it would be right elsewhere, or written another way;
  - `not_`: it is something else than what is needed there.
- **The link leads to a section that exists**, in the README or in the standard library. Nothing is written twice.
- **The link is as precise as it can be.** When the error is about something built in, it leads to its own section: an unknown function on a `List` leads to [List](../STANDARD_LIBRARY.md#list), and an argument missing in `map` to [map (List)](../STANDARD_LIBRARY.md#map-list). These names have a `*` below, and the link of the table is the one used for your own types.
- **No section, no line.** An error that no section explains, like a missing `)`, ends with its message.
- **The link is for the documentation of `main`**, as on hover.
- **Only the three words start a line with a colon**: `error:`, `message:` and `documentation:`. So the sentences of a message have no colon. Code keeps its own, as `count: Integer` cannot be written without one: inside a sentence it is between `(` and `)`, `[` and `]`, `{` and `}` or quotes, and anywhere else it takes its own line, indented by 4 spaces. So does a text that comes from the program, like the message of an error that a `new` gives.
- **The link comes last**, so it also shows where a long message ends.

## Where it shows

- **In the terminal**, for `vexc`, `--run` and `--format`, as above.
- **In an editor**, the name comes after the message, and clicking on it opens the link. The language server sends them apart from the message, as the `code` and the `codeDescription` of a diagnostic. The VS Code extension makes its own diagnostics, so it has to pass them on.
- **In the playground**, the name is above the message, and is the link.

What is not about the code of a program stays as it is: a file that does not exist, the help of `vexc`, the list of `--todos`, and what stops a program while it runs.

## The names

The compiler reports an error in 677 places, with about 570 texts. They make 112 names. This list was tried on the 1,337 different messages of the tests, to check that each one has a name.

### Values that would be lost

| Name | When | Link |
|---|---|---|
| `unread_result` | A `Result` is not handled, or is stored and never read: its error would be lost | [errors-result](../README.md#errors-result) |
| `unread_maybe` | The same for a `Maybe`: nothing handles its absence | [absent-values-maybe](../README.md#absent-values-maybe) |
| `result_in_field` | A field or a type would keep a `Result`, where nothing makes sure that it is handled | [errors-result](../README.md#errors-result) |
| `unused_value` | A value is made, and nothing uses it | [match-that-stands-alone](../README.md#match-that-stands-alone) |
| `unused_name` | A name given by an arm, or a parameter, is never used | [conditions](../README.md#conditions) |
| `unused_import` | An import is never used | [modules-and-imports](../README.md#modules-and-imports) |
| `unused_type_parameter` | A type parameter is used nowhere, so no call can tell what it stands for | [generics](../README.md#generics) |
| `unreachable_code` | Code after a `return` or a `yield` never runs | [yield-and-return](../README.md#yield-and-return) |
| `nothing_as_value` | `Nothing` is used where a value is needed, like `Maybe<Nothing>` | [nothing](../README.md#nothing) |

### Names

| Name | When | Link |
|---|---|---|
| `unknown_name` | No variable and no value has this name | [variables](../README.md#variables) |
| `unknown_type` | No type has this name | [types](../README.md#types) |
| `unknown_contract` | No contract has this name | [contracts](../README.md#contracts) |
| `unknown_function` | The value or the type has no such function | [type-functions](../README.md#type-functions) * |
| `unknown_field` | The value has no such field, or no field at all | [custom-types](../README.md#custom-types) * |
| `unknown_variant` | The type has no such variant | [enumerables](../README.md#enumerables) * |
| `unknown_column` | The table has no such column | [sql-queries](../README.md#sql-queries) |
| `unknown_import` | The folder, or `vex`, has nothing with this name | [modules-and-imports](../README.md#modules-and-imports) |
| `unknown_platform` | The platform does not exist | [platforms](../README.md#platforms) |
| `missing_import` | The name exists, but this file does not import it | [modules-and-imports](../README.md#modules-and-imports) |
| `wrong_import` | The import cannot be: of a program, twice, or after other code | [modules-and-imports](../README.md#modules-and-imports) |
| `renamed_import` | This file gave the import another name | [two-types-with-the-same-name](../README.md#two-types-with-the-same-name) |
| `name_taken` | The name is already the one of something else | [variables](../README.md#variables) |
| `duplicate_declaration` | The same thing is declared twice | [modules-and-imports](../README.md#modules-and-imports) |
| `wrong_case` | The name is not written like the others of its kind, as `snake_case` or `PascalCase` | [variables](../README.md#variables) |
| `reserved_word` | A word of the language is used as a name | [variables](../README.md#variables) |

### Types

| Name | When | Link |
|---|---|---|
| `type_mismatch` | A value of another type was expected | [types](../README.md#types) * |
| `missing_type` | A variable, a parameter or a field does not say its type | [variables](../README.md#variables) |
| `missing_return_type` | A function does not say what it gives | [functions](../README.md#functions) |
| `unclear_type` | Nothing says what a type holds, as for an empty list or `Maybe.None` | [choosing-the-type-of-a-function](../README.md#choosing-the-type-of-a-function) |
| `wrong_type_arguments` | Too many or too few types between `<` and `>` | [generics](../README.md#generics) |
| `type_not_allowed` | The type cannot be used there, like a `Task` in a field | [types](../README.md#types) * |
| `generic_not_allowed` | Type parameters where there can be none, like on an error | [generics](../README.md#generics) |
| `not_a_type` | What is used as a type is something else, like a contract or a variant | [types](../README.md#types) * |
| `not_a_value` | A type, or a word of the language, is used as a value | [types](../README.md#types) * |
| `not_a_key` | The type cannot be a key of a `Map`, or in a `Set` | [map](../STANDARD_LIBRARY.md#map) |
| `not_comparable` | Two values of this type cannot be compared | [equality](../README.md#equality) |
| `endless_type` | The type holds itself, so no value of it could be built | [custom-types](../README.md#custom-types) |
| `endless_call` | The function would call itself forever while compiling | [generics](../README.md#generics) |

### Functions and calls

| Name | When | Link |
|---|---|---|
| `missing_argument` | The call leaves out an argument that has no default | [type-functions](../README.md#type-functions) * |
| `unknown_argument` | The function has no argument with this name | [type-functions](../README.md#type-functions) * |
| `unnamed_argument` | An argument is given without its name | [type-functions](../README.md#type-functions) |
| `duplicate_argument` | An argument or a field is given twice | [custom-types](../README.md#custom-types) |
| `missing_field` | A value is made without one of its fields | [custom-types](../README.md#custom-types) |
| `wrong_construction` | The type is made another way: with its `new`, a variant or a function | [check-at-instantiation-new](../README.md#check-at-instantiation-new) * |
| `not_called` | A function is named without calling it | [type-functions](../README.md#type-functions) * |
| `not_a_function` | What is called is a variable or a field | [type-functions](../README.md#type-functions) |
| `called_on_type` | A function of values is called on their type | [static-functions](../README.md#static-functions) * |
| `called_on_value` | `new` is called on a value, or declared with one | [check-at-instantiation-new](../README.md#check-at-instantiation-new) |
| `misplaced_function` | A function with no name is written where none can be given | [anonymous-functions](../README.md#anonymous-functions) |
| `wrong_function_given` | The function given to `map`, `filter` or a `Test` does not take or give what it should | [anonymous-functions](../README.md#anonymous-functions) * |
| `free_function` | The function belongs to no type | [type-functions](../README.md#type-functions) |
| `missing_return` | A function, an arm or a program ends without giving its value | [yield-and-return](../README.md#yield-and-return) |
| `misplaced_return` | `return` or `yield` is written where it gives nothing | [yield-and-return](../README.md#yield-and-return) |
| `missing_again` | The function is a loop, and does not say it with `again` | [repeating](../README.md#repeating) |
| `wrong_again` | `again` does not run the same function, as its last step | [repeating](../README.md#repeating) |
| `wrong_try` | `try` where the error cannot be passed on, or on what is not a `Result` | [error-bubbling-try](../README.md#error-bubbling-try) |
| `missing_await` | An async call is never awaited, so it never runs | [async-functions](../README.md#async-functions) |
| `wrong_await` | `await` outside an async function, or on what is not an async call | [async-functions](../README.md#async-functions) |
| `unawaited_task` | A task is not awaited, or not everywhere: its result would be lost | [tasks](../README.md#tasks) |
| `awaited_twice` | A task is awaited again, and it gives its result once | [tasks](../README.md#tasks) |
| `wrong_spawn` | `spawn` on what is not an async call, or a task used by another function | [tasks](../README.md#tasks) |
| `wrong_async` | The function is `async` and cannot be, or the reverse | [async-functions](../README.md#async-functions) |

### Match

| Name | When | Link |
|---|---|---|
| `missing_arm` | The `match` does not cover every possibility | [conditions](../README.md#conditions) |
| `duplicate_arm` | The same possibility has two arms | [conditions](../README.md#conditions) |
| `unreachable_arm` | The arm can never be chosen | [conditions](../README.md#conditions) |
| `wrong_arm` | The arm is for another type than the value | [conditions](../README.md#conditions) |
| `unnamed_error` | An arm stands for several errors, and does not name them | [errors-result](../README.md#errors-result) |
| `unqualified_variant` | A variant is written without its type | [enumerables](../README.md#enumerables) |
| `wrong_binding` | The arm names a value that is not there, twice, or with another type | [conditions](../README.md#conditions) |
| `not_matchable` | The value has no possibilities to match | [conditions](../README.md#conditions) |

### Enumerables, unions and contracts

| Name | When | Link |
|---|---|---|
| `too_few_members` | An enumerable, a union or a contract holds too little to be useful | [enumerables](../README.md#enumerables) * |
| `wrong_member` | The type cannot be in this union | [unions](../README.md#unions) |
| `not_one_per_line` | Fields, variants, members or functions share a line | [formatting](../README.md#formatting) |
| `missing_contract_function` | The type does not write a function that its contract asks for | [contracts](../README.md#contracts) |
| `wrong_contract_function` | The function is not the one that the contract asks for | [contracts](../README.md#contracts) |
| `wrong_contract` | The contract asks for what it cannot, or `implements` names no contract | [contracts](../README.md#contracts) |
| `misplaced_code` | A declaration inside a function, or code that a module cannot hold | [modules-and-imports](../README.md#modules-and-imports) |

### Annotations

| Name | When | Link |
|---|---|---|
| `invalid_doc` | The `doc` is empty, not at its place, or not one plain text | [documenting-your-code](../README.md#documenting-your-code) |
| `invalid_default` | The default value is not written in the code, or not at its place | [default-values](../README.md#default-values) |
| `invalid_annotation` | `json`, `sql` or `form` is empty, written twice, or not one plain text | [custom-types](../README.md#custom-types) * |
| `useless_annotation` | `json`, `sql` or `form` changes nothing there | [custom-types](../README.md#custom-types) * |
| `duplicate_annotation` | Two fields have the same name in JSON, in a table or in a form | [custom-types](../README.md#custom-types) * |

### Texts, JSON, forms and SQL

| Name | When | Link |
|---|---|---|
| `not_in_text` | The value cannot go inside `"${...}"` | [strings](../README.md#strings) |
| `not_in_json` | The type has no JSON form | [json-texts](../README.md#json-texts) |
| `not_in_form` | The type cannot be read from a form | [forms](../README.md#forms) |
| `not_in_sql` | The type cannot be a table, a row or a value of a query | [sql-queries](../README.md#sql-queries) |
| `column_mismatch` | The field and the column have another type or another name | [sql-queries](../README.md#sql-queries) |
| `wrong_query_order` | A part of the query is missing, or comes too early | [sql-queries](../README.md#sql-queries) |
| `invalid_query_text` | The text of a query, or the values for it, are not right | [queries-written-as-a-text](../README.md#queries-written-as-a-text) |

### Values written in the code

| Name | When | Link |
|---|---|---|
| `invalid_value` | The type refuses this value, like the port 70000 or the 30 February | [check-at-instantiation-new](../README.md#check-at-instantiation-new) * |
| `invalid_number` | The number is not written right, or is too large | [integers](../README.md#integers) |
| `invalid_url` | The text or the parts do not make a `Url` | [url](../STANDARD_LIBRARY.md#url) |
| `invalid_url_path` | The segments do not make a `UrlPath` | [urlpath](../STANDARD_LIBRARY.md#urlpath) |
| `invalid_origin` | The origin of a page is not one, or stands for several | [requests-from-other-sites](../README.md#requests-from-other-sites) |
| `wrong_url` | The `Url` is for something else, like `ws://` for an `HttpRequest` | [urls](../README.md#urls) * |
| `not_written_in_code` | The value must be written there, to be checked while compiling | [texts-read-while-compiling](../README.md#texts-read-while-compiling) |
| `duplicate_key` | The map has the same key twice | [map](../STANDARD_LIBRARY.md#map) |
| `unfinished_check` | The `new` of the value could not run while compiling | [check-at-instantiation-new](../README.md#check-at-instantiation-new) |

### Files

| Name | When | Link |
|---|---|---|
| `wrong_file` | What is declared belongs to another file | [modules-and-imports](../README.md#modules-and-imports) |
| `wrong_module` | The `module` line does not name the folder of the file | [modules-and-imports](../README.md#modules-and-imports) |
| `wrong_first_line` | The file does not start with the `platform` or the `module` it needs | [platforms](../README.md#platforms) |
| `not_formatted` | The file is not in its one layout | [formatting](../README.md#formatting) |
| `not_utf8` | The file is not in UTF-8, or starts with a BOM | [formatting](../README.md#formatting) |

### Syntax

| Name | When | Link |
|---|---|---|
| `syntax_error` | Something else was expected there | none |
| `unexpected_character` | Vex does not use this character | none |
| `unclosed_bracket` | A `(`, a `[` or a `{` is never closed | none |
| `invalid_text` | A text is not closed, or its margin or its `${...}` is not right | [strings](../README.md#strings) |
| `misplaced_comment` | A comment is not alone on its line | [comments](../README.md#comments) |
| `invalid_todo` | A todo is empty, or not written `// @todo` | [todos](../README.md#todos) |
| `more_errors` | The file has more syntax errors than the 20 that are shown | none |
| `too_deep` | The program is nested too deeply for the compiler | none |
| `compiler_failure` | The compiler has a bug: please report it | none |

## How

- **The names are a type of the compiler**, and `fail` takes one: a place that gives none does not build.
- **Each name has its section** in one table, next to the type. A place that knows better gives the section of the built-in, which hover already finds.
- **The editor grays out code that can go**, like an unused import, by comparing the texts of the messages. It uses the names instead.
- **The tests**:
  - every `.expected` file of a program that does not compile changes, in about 750 files. `--update` writes them. A script lists each message before and after, to read them all;
  - a new test, `errors names`, reads every name with its link. It fails when one is not in the list above, when a section does not exist, or when no test gives this error. `compiler_failure` is left out, as no program should give it;
  - the same test looks for a colon in the sentences of every message of the `.expected` files;
  - four names had no such program, and have one: `unknown_platform`, `reserved_word`, `wrong_first_line` and `misplaced_comment`;
  - since the names are in the `.expected` files, one that changes shows in `git diff`.

## Refused

- A page for each error, with a program that fails and the same one corrected: over 100 pages and 200 samples to keep right, when the message already says what to write, and the sections have samples.
- A name for each text: about 570, and a message split in two would need a new one.
- About 30 families, like `syntax_error` and `type_mismatch` for everything: a name would say little, and the [linter](0058-linter.md) needs more.
- The link before the message: it is long, and comes between the name and what people read first.
- The message with no `message:` in front of it.
- Numbers, like `E0308`: nobody knows what one means without looking for it.

## Answers

- **The names** are right as they are listed (2027-01-01), `missing_arm` too, where this spec first said `missing_match`: the `match` is there, and one of its arms is not.
- **A 112th name, `misplaced_comment`** (2027-01-01): while building, a comment at the end of a line had none that suited it.
- **No colon in the sentences of a message** (2027-01-01), so that nothing looks like one of the words that start a line.
