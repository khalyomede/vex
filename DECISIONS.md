# Decisions

What was decided for Vex, and why. The [README](README.md) and the [standard library](STANDARD_LIBRARY.md) say how Vex works, and the [roadmap](README.md#roadmap) says what comes next: this file keeps the reasons, so a question that was settled is not opened again by accident.

- The date is the day of the decision. When a decision replaced an older one, only the last is kept, with what it replaced.
- "Refused" means tried or discussed, then left out. Bring one back only with a new reason.
- State of this file: 2026-12-31, just after 0.3.

## Summary

- [Principles](#principles)
- [Types and functions](#types-and-functions)
- [Files of a project](#files-of-a-project)
- [Enumerables, unions, contracts and generics](#enumerables-unions-contracts-and-generics)
- [Results, Maybes and match](#results-maybes-and-match)
- [Loops](#loops)
- [Values](#values)
- [Dates and times](#dates-and-times)
- [Bytes](#bytes)
- [Secrets](#secrets)
- [Formatting and comments](#formatting-and-comments)
- [Files and folders](#files-and-folders)
- [JSON](#json)
- [Tasks, stopping, channels and limits](#tasks-stopping-channels-and-limits)
- [HTTP](#http)
- [WebSockets](#websockets)
- [TLS](#tls)
- [Tcp](#tcp)
- [SQL queries](#sql-queries)
- [PostgreSQL](#postgresql)
- [SQLite](#sqlite)
- [Memory](#memory)
- [Compiler and generated C](#compiler-and-generated-c)
- [Tests, documentation and distribution](#tests-documentation-and-distribution)
- [Agreed for later](#agreed-for-later)
- [Still open](#still-open)

## Principles

- **No hidden rules** (2026-12-15). Nothing is dropped, overwritten, rounded, swapped or converted without the code saying so. Most decisions below follow from this one.
- **Values never change** (from the start). A function that "changes" a value gives a new one. It is also why reference counting is enough to free memory, and why parallel code will be safe.
- **No error may vanish**. A function that can fail gives a `Result`, and the code has to read it, also when it comes from a task.
- **One way to write each thing**: one layout, one kind of loop, one signature per function.
- **Bad values are caught early**: a value written in the code is checked while compiling. One known only while running gives a `Result`.
- **The name stays Vex** (2026-12-14), with `.vex` files and the domain vex-lang.dev. A rename to Sera was tried, and undone the same day.

## Types and functions

- **Every function belongs to a type** (2026-12-13). Free functions are refused. Functions without a name are values, for `map`, `filter` or `Test`. The README advises against types that hold everything, like `Utils` or `Manager`.
- **Arguments are always named**, also in `Result.Ok(value = x)` and `Maybe.Some(value = x)` (2026-12-18).
- **Names**: `snake_case` for values, functions and fields (2026-12-13), `PascalCase` with no `_` for types (2026-12-19).
- **`new` checks a value**. When all its arguments are written in the code, the compiler runs it, and the call gives the plain value instead of a `Result`. Since 2026-12-25, `List<T>()`, `Map<K, V>()`, `Set<T>()`, `Entry(...)`, `Result.Ok(...)` and `Result.Error(...)` count as written in the code too.
- **A built-in function that reads a text does the same** (2026-12-29), in [its spec](spec/0073-url-from-its-parts.md): `"1990-02-28".to_date()` gives a `Date`, and `"1990-02-30".to_date()` does not compile. It is one rule for all twelve, `to_integer`, `to_float`, `to_decimal` and `to_path` too, though programs written for 0.3 can have to change. So constructors keep giving the plain value, which was still open. Such a text counts as written in the code, so it can be a default value, and a `new` that takes one runs while compiling. The cost is known: moving a text to a variable changes the type of the call. Refused:
  - only the functions that are new in 0.4: two rules to learn, for functions that look the same;
  - `parse_json`: what it reads is data from elsewhere, and a value known in advance is written `Book(title = "Dune")`;
  - the functions of the program: only their `new` runs while compiling.
- **Default values** (2026-12-30), for a field or a parameter: `size: Integer = 20`, in [their spec](spec/0013-default-values.md). A default is written in the code, and is checked while compiling where it is declared. The call does not show it, so the editor does, in gray, while `Ctrl+Option` or `Ctrl+Alt` is held, and the message about a missing argument lists what can be left out. Refused after trying it: always showing them in the editor, since a call like `HttpServer(port = ...)` then holds more gray text than code. Leaving a default out and writing it always give the same thing, also the same type.
  - `Duration.forever()`, `Tls.system()`, `String.line_break()`, `String.tab()` and `String.carriage_return()` can be a default, since they always give the same value. They are still calls: a `new` that takes one gives a `Result`, whether the call writes it or not. One exception, older than default values: an `HttpRequest` or a `WebSocketRequest` that leaves out its `tls` counts as written in the code, and one that writes `tls = Tls.system()` does not.
  - The name in JSON, in a column or in a form comes after the default: `first_name: String = "Ada" json "firstName"`. One order, so one way to write it.
  - Refused: any other call, like `Clock.now()`, and another parameter: the call would hide that a function runs, or what a value depends on.
  - Refused: a default in a contract, in the type of a function and in a function without a name. Who calls only sees a type there, and two functions of this type could have different ones.
  - Refused: taking the default for a field missing in JSON, in a form or in a row. It is for who writes the code, not for who sends the data.
- **A built-in only gets a default when it is what people expect without looking** (2026-12-30), or a limit that keeps a program safe. `rounding`, `timezone`, the order of bytes and the form of base64 have none.
- **`T { ... }` is only allowed in the file of `T`** (2026-12-12), so no other file can go around `new`.
- **`equals` is built in**, compares deeply, and a type cannot replace it (2026-12-12). Errors are the exception: their type may declare one.
- **Functions on built-in types** (2026-12-15) can only add names, never replace a built-in one. In 0.4, they will go on the types that refuse them today too, like `HttpRequest` and `List` (2027-01-02), in [their spec](spec/0083-functions-on-any-type.md). On `Secret` too: one can call `reveal()` and hide that it does, but any other function already can. Refused for now: `Task`, `Channel` and `Sender`, which follow rules of their own.
- **`Maybe` and `Result` take no function of a program** (2027-01-02), also once the other types do. One could bring back `value_or`, which is [gone](#results-maybes-and-match), or `ignore`, which was refused: an error would then vanish behind a name. They are read with `match`.
- **Functions in fields and parameters** (2026-12-15): only a function without a name can be given, so there is no "function stored in a variable". Contracts cover that need.
- **What a program declares is never ignored** (2026-12-26): declaring `new`, or a function, that a built-in type already has is refused, instead of compiling and never being called.

Refused:

- **Another way for a program to make its own compile errors**, like `compile_error(...)` or `static_assert` (2026-12-31): no example needs it. `new` already does it for values written in the code, with the message of the program's own error, and the same check runs for the values known only while running. Following the value of a variable is refused too: changing how a variable gets its value would change the type of a call further down. To look at again with an example that `new` does not cover.
- **Overloading by the type of an argument**, like `Integer.add(value: Float)` (2026-12-13): it hides a conversion. Write `to_float()`.
- **Giving a function parameter straight to a list**, like `prices.map(with = discount)` (2026-12-15): it hides where `discount` comes from. Write the function around it.

## Files of a project

- **A program starts with `platform console`, a module with `module`** (2026-12-12).
- **Modules are folders** (2026-12-31), in [their spec](spec/0076-modules-are-folders.md): `from book import Book` is `book/Book.vex`, with no `app` in front. A folder tells apart two types with the same name, which [packages](spec/0051-packages.md) will bring. A module is always in a folder, even in a program of two files. Replaced: `module app` everywhere, where folders meant nothing. Refused: a module at the root, next to `main.vex`, since `from book import Book` would then have two places to look at.
- **A module has one level** (2026-12-31): `geography`, never `geography.units`. All the modules of a project are then side by side, and a dot always means the code of someone else, once there are [packages](spec/0051-packages.md): `from claude.mcp import Server`. The cost is accepted: a large project has many folders at its root. Replaced: a dot for each folder, as deep as wanted, which was built the same day and never released.
- **An import can be renamed** (2026-12-31): `from mcp import Server as McpServer`. The line says it, so nothing is hidden, and it works for any import, built-in ones too. The functions added to a built-in keep its name, since they are not a type of their own.
- **The messages say a type as the file calls it** (2026-12-31): `Expected Server, but this is McpServer.`, so their code can be copied. A type that the file does not import, and whose name two folders have, is said with its folder: `web.Server`. Replaced: the folder for each type that shares its name, which is longer, and cannot be written in the code.
- **Nothing can be declared with the name of a built-in** (2026-12-31), even when this built-in is not imported, `Output`, `Input`, `Random` and `Clock` included. A name of Vex means one thing in every program. The cost is accepted: a new built-in can stop a program or a package that has a type with its name, so the changelog lists the new names. Refused: a rule for each file, where only those that import both would have to choose.
- **`vexc --format` updates a project written with `app`** (2026-12-31), but moves no file: only the author can choose a folder. The message says what to move.
- **A module file holds one thing**, named like the file: a type with its functions, an enumerable, a union or a contract.
- **Every name is imported**, built-in ones too, and an import never used does not compile. The top of a file is the exact list of what it depends on.
- **A test sits next to what it tests**, like `Longitude_test.vex`. Refused: a `tests/` folder, where it is harder to see what is tested.
- **Functions on a built-in type** go in a file named after it, like `Integer.vex`, and a file only sees them through an import, like `from text import Integer`.

## Enumerables, unions, contracts and generics

- **Enumerable or union** (2026-12-18): the variants of an enumerable are only names, and a union joins types that already exist. Replaced: variants holding values.
- **One variant or type per line**. `|` and `,` are refused (2026-12-18).
- **One variant is enough**, in an enumerable and in a union (2027-01-02), in [its spec](spec/0081-one-variant.md). A program can start with one driver and add others later, and its signatures do not change. Replaced: two at least, where the message said to write a `type`, or the error itself. None is still refused, since no value of it could exist.
- **`Mime.variants()` gives every variant, in the order they are declared** (2027-01-02, for 0.4), in [its spec](spec/0082-variants.md), for each enumerable, built-in ones too. A list written by hand can miss one, and nothing says so. A program that does not call it holds nothing more, and `Timezone.variants()` holds every timezone, 140 KB, like `to_timezone()`. Refused: a function that reads a text into any enumerable, like `text.parse_enumerable<Mime>()`. `Mime.variants().find(...)` is as fast, and shows which text is compared.
- **Every enumerable keeps its `to_json()`** (2027-01-02), which gives the name of its variant, as in a field: `{"status":"Paid"}`. `HttpHeader` gets a `to_string()` next to it, for `content-type`, in [its spec](spec/0084-header-names.md), and so do `HttpMethod`, `UrlScheme`, `Domain` and `Timezone`, which have one official text. Not `Month`, whose text depends on the language. Refused: replacing one by the other for `HttpHeader` alone, which would be a hidden rule.
- **A union joins errors or other types, never both** (2026-12-18). It has no functions of its own, but can keep a contract when each of its types does.
- **A union always has a name, and is declared in one place** (2026-12-29). An error added later then changes one declaration, not each signature that repeats the list. Refused, since only a function that takes another one could need them, and transactions do [without](#postgresql). [Spec 0057](spec/0057-unnamed-unions.md), which asked for them, is aborted:
  - `A | B` in a `Result`: each function that calls it repeats the list, in its arms and often in its own result;
  - `union LendError extends PostgreSqlQueryError { ... }`: naming a union inside another one already does it. The word also misleads: elsewhere, a `Dog` that extends `Animal` is an `Animal`, and here it is the reverse;
  - `<T, E includes SomeError>`: a new syntax, with nothing that needs it.
- **An arm that names a type never names its value** (2026-12-22): `Rgb -> color.red`, never `Rgb(rgb: Rgb) -> ...`, which gave a second name to the same value. A value that is not in a variable gets one first. `Result.Ok(x: T)` and `Maybe.Some(x: T)` name the value inside, so they stay.
- **Contracts** (2026-12-15): the keyword is `implements`, the match must be exact, and a contract cannot promise `new`, `equals` nor `to_json`. The word is "contract", not "interface".
- **A `List<Square>` is not a `List<Shape>`**: only single values are converted.
- **No match on the real type of a contract's value** (2026-12-18): use a union for that.
- **Generics** (2026-12-17): what `T` stands for is found from the arguments, or from the type written where the value goes. Types and unions are generic, not enumerables nor errors.
- **A type parameter that no call could give is refused where it is written** (2026-12-26).
- **Generic unions** (2026-12-29), like `union Tree<T> { Leaf<T>  Branch<T> }`, came before the databases, whose transactions give one back. Transactions could do without them, with two functions `commit(value = ...)` and `rollback(value = ...)` on one type. But both ends would then give the same type, and a program could not match on how the transaction ended. Refused:
  - a type parameter as a member, like `union Either<A, B> { A  B }`: an arm would have no type to name, and `A` and `B` could be the same one;
  - `SqlCommit<Integer> ->` in an arm: the variable matched already says its types;
  - the same generic type twice in a union, like `Page<Book>` and `Page<User>`: their arms would look the same, and `vexc --run` could not tell them apart.
- **A field that is `Nothing` is left out** (2026-12-29): `SqlCommit()` makes an `SqlCommit<Nothing>`, like `Result.Ok` for a `Result<Nothing, ...>`. Refused: `SqlCommit(value = Nothing)`, a second way to write the same value.

## Results, Maybes and match

- **`Error` is only a contract, never a type** (2026-12-18). `Result<_, Error>` is refused, a match on errors has no `Error ->` to catch all the others, and a test returns `AssertionError` or a union. Adding an error to a union then shows every place that has to handle it.
- **`try` works at the top level of a program** (2027-01-02), in [its spec](spec/0090-try-at-the-top-level.md). On an error, the program writes `error.message()` on its error output, and ends with the exit code 1. Short programs are the first ones that people write, and they were cascades of `match` that did just this, often without the message. It is no hidden rule, since each `try` shows where the program can stop. The cost is accepted: a `try` there takes any error, so one added later to a union does not show this place, but it is still said, and the exit code is still 1. Replaced: `try` refused at the top level. Refused:
  - a program that gives a `Result<Integer, Error>`: `Error` is never a type, and `return 0` would be changed into a `Result.Ok` in silence;
  - the message on the normal output: `./main > total.txt` would write it in the file, and an `Output.log` that failed could not say so;
  - an exception for `BrokenPipeError`, which `./main | head` can give: it would be a hidden rule, and a `match` says it.
- **A stored `Result` or `Maybe` must be read** (2026-12-24), also inside a list, a map or a set. A `match` can stand alone, and an arm with nothing to do gives `Nothing`.
- **Counting is not reading** (2026-12-31): `length()`, `is_empty()`, `keys()` and `has()` do not read a list or a map that holds `Result`s or `Maybe`s, in [its spec](spec/0079-unread-results-in-lists.md). `is_empty()` on the lines written by a `map` hid that none was written. A list counted where it is made, like `names.map(...).is_empty()`, does not compile either, since nothing could read it later. What `filter` gives can be counted: its function looked at each item, so `failures.is_empty()` stays the way to ask whether one failed. `get`, `first` and `last` still read the list, since a program can have a reason to look at one item. Refused: letting `append` read the list it adds to, which only moves the errors to another list. What gives the key of `has(key = ...)` is read. A field that holds `Maybe`s can be counted, since its value can be read elsewhere.
- **A parameter that holds a `Result` or a `Maybe` must be read** (2026-12-31), like a variable, in [its spec](spec/0080-unread-parameters.md). It is the same in a function without a name, so the function of `filter` and of `find` always looks at each item. `entry.key` does not read the entry, but it is enough once `find` or `filter` chose it: "which one failed?" stays short to write. Refused: letting `filter` choose entries by their key alone, which drops values that could be errors; choose among `keys()` instead. A function that a contract asks for follows the rule too, though it cannot remove its parameter: both cases share an arm, or their arms give `Nothing`. The program does the same, but it says that the value is dropped. Refused: leaving these functions out, since an error could then vanish in silence. A parameter given to another function counts as read, since that one reads it, but not when it only goes round (2027-01-01): with `return again`, in a function that calls itself, or between functions that call each other. Reading it in one of them is enough. Refused: a rule for `return again` alone, since the others lost the error too.
- **A type cannot keep a `Result`** (2026-12-31), in a field, also inside a list, a map, a `Maybe` or a `Secret`. Once there, nobody knows who must read it: the function that makes the value, the one that receives it, or each one that has it. Refusing it needs no such rule, and no program of the documentation, the examples or the tests needed one: handle it first, then keep the value, a `Maybe`, or a union with a type that holds the error. The type parameter of a type cannot stand for one, and a generic function whose `T` goes in a field cannot be given one. A function that only gives its `T` back can, like one that measures the time of another. A field can hold a `Maybe`, since being absent is part of what a type says, and a function that gives a `Result`, since who calls it reads it. Two types of the library, that no program can name, keep one and read it. To see again if a program really needs one. Refused: following a `Result` through fields.
- **A generic function follows the same rules as if its `T` were written** (2027-01-01). A parameter that holds a `T` and that nothing uses is refused where it is declared, since it can always be removed. What only counts a `T`, hides it in an arm, or never reads it again is right for most types, so it is the call that is refused, when `T` stands for a `Result` or a `Maybe`. The message says what the function does with it, also through the functions that it calls. Refused: treating every `T` as a `Result` where it is declared, since a function could then not count a `List<T>`, and refusing every `T` that stands for a `Result`, since a function that only gives it back loses nothing.
- **A `Maybe` is only read with `match`** (2026-12-24). `value_or`, `or_error` and `equals` are gone.
- **A value that an arm names must be used** (2026-12-23): otherwise, write `Result.Error ->`.
- **An arm cannot hide a `Result` or a `Maybe`** (2026-12-29): when it holds one, also inside a list, a set, a map or a `Secret`, it names it and reads it, like a variable. Before, `Result.Ok ->` on a `Result<Result<Order, ConversionError>, OverflowError>` dropped the second error, and the message about a name never used said to remove the name. Cancelling a task that can fail takes a second `match`, which shows both errors that are dropped. Refused: leaving out lists, since arms and variables would then follow two rules.
- **`Assert.equal` and `equals` still compare lists and types that hold a `Maybe`.**

Refused:

- **An `ignore` keyword** (2026-12-24). Writing the chat example with the strict rule showed real bugs that `ignore` would have hidden: a lost message that nobody was told about, and a name left taken.

## Loops

- **`return again` is the only loop besides the functions of lists** (2026-12-19). It calls the same function, on any value of the same type, and runs in constant memory. A last step calling its own function without `again` does not compile.
- **`again` only comes right after `return`**, so it is always the last step, just by the way it is written.
- **`await` stays written**: `return again await server.tick()`.
- **A loop that never waits gives the others a turn every 128 rounds** (2026-12-25). Counted in rounds and not in time, so a program does the same thing at each run. A long computation with no `await` still keeps the others waiting.
- **`each` does something for each item of a list** (2026-12-31), in [its spec](spec/0078-each.md). It gives a `Result<Nothing, ...>`, so its error has to be read, and it stops at the first one, like `aggregate`. To go on after an error, the function handles it, and the code shows it. A function that does not wait is allowed too, to check each item. Each item of an awaited `each` counts as a round, since it replaces loops written with `return again`. An async `map` still gives no turn. Refused:
  - an `each` that gives `Nothing`, like `forEach` in JavaScript: the error of each `Output.log` would vanish;
  - a function that gives a value: `each` would drop it, and `map` or `aggregate` keeps it;
  - a form for what cannot fail, like `socket.close(...)`, until an example needs it. The function names an error that never comes.
- **The functions of lists give the index last, to a function that takes it** (2026-12-31): `map`, `filter`, `find`, `aggregate` and `each`. A function without this parameter leaves it out, so the programs written before do not change, and the parameter shows it where it is used. In `aggregate`, it comes after the total. Refused: always giving it, since most functions would name an index that they never use.

## Values

- **Texts**: `${...}` takes any value whose type has `to_string()`. There is no automatic text for the others (2026-12-15).
- **Texts over several lines** (2026-12-18): the closing `"""` is alone on its line, and its place sets the margin removed from every line.
- **A backslash is a plain character**, so `"C:\notes"` holds no surprise. `String.line_break()`, `String.tab()` and `String.carriage_return()` give what cannot be written between quotes, or be seen there like a tab (2026-12-29), in [their spec](spec/0012-line-breaks.md). A line break is `\n` on every system. Refused: `text.with_line_break()`, a second way to write `"${text}${line_break}"`. They are calls like the others, not values written in the code: `Name(value = String.tab())` gives a `Result`, and `[String.tab(): 1]` does not compile.
- **`Symbol` is one character as people see it** (2026-12-15), so `"été🇫🇷".length()` is 4. First named `Rune`, renamed since "Symbol" speaks to more people.
- **`Decimal`** (2026-12-15): 64 bits, up to 18 digits after the dot, made from a number written in the code or with `to_decimal`. `Rounding` is always written, with no default. `Decimal`, `Integer` and `Float` never mix without a conversion. Refused: 128-bit decimals written by hand.
- **`plus`, `minus`, `multiplied_by`, `divided_by`** (2026-12-23) replaced `add`, `subtract`, `multiply` and `divide`: `price.add(...)` could look like it changed `price`.
- **Empty lists, maps and sets say what they will hold** (2026-12-20): `List<Book>()`, `Map<K, V>()`, `Set<T>()`. Replaced: `[]`, `[:]` and `.empty()`.
- **A `Map` keeps the order of its entries**. Its keys are `Integer`, `String`, `Symbol`, `Boolean`, `Decimal` or enumerables for now (2026-12-15).
- **Repeats are never dropped in silence** (2026-12-15): `to_set()` and `to_map()` give a `Result`, and `unique()` drops them on purpose.
- **No tuples**: `Entry` has named fields, like everything else (2026-12-15).
- **`Random` is always secure** (2026-12-18), with no quick variant and no seed. A range written backwards is an error, never swapped.
- **A number with a unit is a type with `value` and `unit`** (2026-12-22): `Duration(value = 10, unit = DurationUnit.Seconds)`, `FileSize(value = 2, unit = FileSizeUnit.MegaBytes)`. Replaced: a function for each unit, like `Duration.seconds(...)`. Every new quantity follows this, and no built-in takes a bare `Integer` for one.
- **A `Duration` is never negative**, and a megabyte is 1,000,000 bytes.
- **`plus` and `minus` on a `Duration` give the smaller of the two units** (2026-12-28), so nothing is lost: 1 hour plus 30 minutes is 90 minutes. Refused: always microseconds, which would make `value` hard to read for nothing.
- **No `multiplied_by` on a `Duration`** (2026-12-28), to keep it small: a pause that doubles is `pause.plus(value = pause)`, and nothing else needed it. It can come with a real use.
- **The text of a `Duration` or a `FileSize` is `to_string()`** (2026-12-28), like every other type, so both go in `"${...}"`. A `Duration` is exact, `1 min 30 s`, and a `FileSize` is rounded, `1.5 MB`: this text is for people, and `byte_count()` gives the exact number. Replaced: `to_text()`, a second name to say that a size is rounded.
- **`Stopwatch` measures, `Clock.now()` tells the time** (2026-12-28). The clock of the computer can be corrected, even backwards, so the time between two `Clock.now()` can be wrong. A stopwatch uses a clock that never goes back, and `vexc --run` too, from a small C file, since OCaml has none. It has no `stop`: `elapsed()` is a value that does not change once read.

## Dates and times

All of 2026-12-28. How they work is in the [README](README.md#dates-and-times), and what they do not do yet at the end of [their spec](spec/0001-dates-and-times.md).

- **`Date`, `Time`, `DateTime` and `Instant` are four types.** Refused: only `DateTime`. A birthday would need an hour that nobody gave, and midnight does not exist every day in every timezone.
- **Microseconds are the smallest step**, also in a `Duration`. Refused: milliseconds, which would drop digits read from PostgreSQL, and nanoseconds, which only reach the year 2262 in 64 bits. So `to_microseconds()` replaces `to_milliseconds()`. The `microsecond` of a `Time` is 0 when it is left out (2026-12-30).
- **A month is a `Month`, a day is a number**: `Month.December`. A wrong month does not compile, and only the day and the year are left to check. Refused: a number, as in the ISO form. `to_number()` and `to_month()` go from one to the other.
- **One month after 31 January is an error that holds both dates**, the end of February and 1 March, and the program takes one. Refused: choosing one in silence, and a `rolling_add` that always does. People would use it everywhere without thinking about it.
- **`is_before` and `is_after`**, which read better for time than the `is_less_than` and `is_greater_than` of numbers.
- **`Timezone` only has places, and `Timezone.Utc`.** Refused: names like `Etc/GMT+1` and `Etc/GMT-1`, which would become the same one without their sign.
- **Years go from 1 to 9999**, so the year always has four digits in a text.
- **A variant of `Timezone` is the IANA name without `/`, `_` and `-`, and nothing else changes**: `America/Port-au-Prince` is `Timezone.AmericaPortauPrince`. Refused: fixing the capitals of some, since the rule would no longer be enough to find a name.
- **The rules of the timezones come with `vexc`**, in `src/timezones.txt`, made by `tools/timezones.py` from the IANA database. Refused: the files of the computer, which many containers do not have, and which differ from one computer to another.
- **A program only holds the timezones it names**, 2 KB each at most, or all of them, 140 KB, when it reads one from a text. Refused: always all of them, twice the size of a small program.
- **The types of dates and times take no functions of the program**, like `Duration` and unlike `String`. Allowing it later breaks nothing, and refusing it later would.
- **7 days do not equal 1 week**: two periods are equal when they are written the same. A month has no number of days to compare.
- **A text that is no date gives a `JsonTypeError`**, which says the form it must have. Refused: an error of its own, which would ask one more arm of every match on a `JsonError`.
- **A limit is told in milliseconds, or in microseconds when it is not a whole number of them**, so its message is always exact.

## Bytes

All of 2026-12-28. [Their spec](spec/0005-bytes-functions.md) has the rules.

- **One `integer_at` with a `format`**, an enumerable of the five sizes, and writing a number uses the same one. Refused: a function for each size, like `unsigned_32_at`, ten in all for the same rules.
- **The order of the bytes is always written**: networks and files do not use the same one, so neither can be a default.
- **A number becomes bytes with `number.to_bytes(...)`**, like `text.to_bytes()` and `number.to_month()`. Refused: `Bytes.from_integer`, one letter away from `Bytes.from_integers`, which makes one byte of each number.
- **A number that does not fit is a `ConversionError`**, like in `Bytes.from_integers`. Refused: an `OverflowError`, which says that a number is too large, and -1 in an unsigned format is not.
- **What is not there is a `Maybe`, a mistake is a `Result`.** `integer_at`, `slice` and `position_of` give `Maybe.None`, like `get`. `xor` on two lengths gives a `DifferentLengthsError`: nothing is missing, and `Maybe.None` would not say why.
- **`position_of` looks for `Bytes`**, one or several in a row, so it finds a line break of two bytes too. Refused: a number, which needs a rule for 300. It stays next to `receive_until`, which only works on a connection: a message of PostgreSQL already received holds names that end with a 0.
- **`slice` takes a `start` and a `length`**, like `receive_exactly`, with nothing to guess. Refused: the position where it stops, which saves a `minus` after `position_of`, but leaves out the byte at this position, which has to be learned.
- **Reading a text starts from the text**: `text.parse_hex()` and `text.parse_base64(...)`, the opposites of `to_hex` and `to_base64`, like `parse_json` and `to_json`. Replaced: `Bytes.from_hex(text = ...)`, the only conversion that took its text as an argument. Refused: `text.to_bytes(from = ...)`. `text.to_bytes()` cannot fail, and reading base64 can, so every `"abc".to_bytes()` would have become a `Result`.
- **`parse_hex` reads capitals too**: `FF` and `ff` are the same digits, and many standards write the first. Anything else is refused, also a space or a `0x`.
- **Base64 is `bytes.to_base64(format = ...)`**, in [its spec](spec/0008-base64.md), with one enumerable for writing and reading, `Base64Format.Standard` or `Base64Format.Url`. Refused: a function for each form, like `to_base64_url`, and two enumerables, `ByteSource` and `ByteTarget`, for the same choice.
- **The form of base64 is always written**: many texts are the same in both, so the wrong one can pass a test and fail later.
- **Reading base64 skips nothing**, also not the line breaks of emails and certificates, which `split` and `join` remove. Refused: accepting them, which hides that the text held something else.
- **`xor` is public**, since the client of any database that proves a password needs it. Refused: keeping it inside `vexc`.
- **`append` grows in place**, like for a list, also with `vexc --run`: a connection read until its end took 2.6 s for 50 MB. Refused: a `slice` that shares the memory, since a small part would keep a large message alive.
- **No floats yet** on 4 and 8 bytes: PostgreSQL sends its numbers as texts. They can come with a real use.
- **SHA-256 is `bytes.to_sha256()`**, and only on `Bytes`, in [its spec](spec/0006-sha-256.md): a text says how it becomes bytes first. It is written in the runtime, so it needs no OpenSSL. Refused for now: SHA-512, until something needs it. Refused: SHA-1 and MD5, which are broken.
- **HMAC is `bytes.to_hmac_sha256(key = ...)`**, in [its spec](spec/0007-hmac.md).
- **`equals` on `Bytes` always reads them to the end**, so its time does not tell where two signatures differ. The compiler cannot know which `Bytes` are a signature, once they went through a field or a function, and 32 bytes take as long as before. Replaced: `has_hmac_sha256`, a function to remember. Refused: a check that lasts a minimum time, which makes each one slower and still shows what is longer.
- **`equals` on a `String` still stops at the first difference**: texts are compared everywhere, and rarely secret. The documentation says to compare signatures as `Bytes`, and a text that is secret goes in a [`Secret`](#secrets).
- **PBKDF2 stays inside `vexc`**, for the client of PostgreSQL only, and is written with it. Public, it would be the only function for passwords, and `rounds = 1` would compile. Made well, it blocks the other tasks: 600,000 rounds take 175 ms on a Mac. It can become public later, but taking it back would break programs.

## Secrets

All of 2026-12-29. [Their spec](spec/0034-secret.md) has the rules.

- **`Secret<T>` comes before `PostgreSqlConnection`** (2026-12-28): a password that starts as a `String` could only change by breaking programs.
- **`reveal()` is the only way to read it**, so a review finds each place with one search. Refused: `secret.value`, which looks like any field, and a text like `***` inside `"${...}"`, which compiles and writes a useless line instead of showing the mistake.
- **It is a kind of type of its own in `vexc`**, not a type with a hidden field: a part of the compiler that does not know it refuses it, instead of showing what it holds.
- **`equals` always reads both values to the end**, also for a `Secret<String>`, so its time does not tell where two secrets differ. It can tell a length, or which type of a union it is: hiding that would need a maximum size.
- **A `Map` or a `Set` in a `Secret` is not compared**: the time to look for a key would tell which ones are there. Refused: comparing them anyway, with a note in the documentation.
- **The memory is filled with zeros after the last use**, also what is inside the value: the texts of a type, the items of a list. The blocks are marked when the `Secret` is made, so a value that `reveal()` gave is covered too, whoever uses it last. Refused: filling them when the `Secret` itself goes away, since a revealed value can live longer.
- **What a program makes from a revealed value is an ordinary value**. Refused: a mark that follows it everywhere, which would slow down every text and hide a rule.
- **No JSON, in both directions**. Writing it would show the value. Reading a password from the body of a login is useful, and is refused for now, since a type would then have only one of the two directions. It can come later without breaking programs.
- **`Assert.equal` compares secrets, and writes `Secret(value = ...)`**: the results of tests end in logs too.
- **No functions can be added to `Secret`**, like for `List` or `Maybe`: a `to_string()` would undo all of this.

## Formatting and comments

- **A program that is not formatted does not compile** (2026-12-18). `vexc --format` writes the one layout. This check comes last, so real mistakes are shown first.
- **The layout**: 4 spaces, LF, UTF-8 without BOM, at most one blank line, and a blank line between statements of different kinds.
- **The samples of the documentation have 2 spaces on purpose**, to stay compact.
- **`// @todo ...` is a note, not a placeholder** (2026-12-15). Lookalikes such as `TODO` or `FIXME` do not compile, so that `vexc --todos` never misses one.
- **The documentation of a program is written with `doc`, always last** (2026-12-30): `title: String doc "The title on its cover."`, in [its spec](spec/0075-documentation.md). The place says what the text describes, like for `json "..."`, so no name is written twice, and a mistake does not compile. A `//` comment stays a note for whoever changes the code. Refused:
  - `/// title: ...` and tags like `// @param title`: a rename is done in two places, and a `//` written by mistake for `///` hides the text with no error;
  - reading the `//` comment above: a note would become documentation, with nothing in the code that says so;
  - `doc` before the result of a function: it cuts the signature in two.
  - a text on several lines, for now: the first version stays simple, and adding it later breaks no program;
  - `doc` alone on the next line, which would look like a field. The formatter puts it back;
  - one on a variable or on a function without a name: only the code around the first can use it, and who calls the second only sees the parameter or the field that holds it;
  - reading the text as Markdown: `List<Book>` could lose its `<Book>`, and nothing would say so.
- **`json`, `sql`, `form` and `doc` are called annotations** (2026-12-31), when the documentation speaks of all of them. For one alone, it says "the name in JSON" or "the `doc`". Refused: "modifier". A modifier changes what a thing is, like `async` for a function, and these change neither the field nor its type.

## Files and folders

- **Writing says what it does** (2026-12-20): `create` fails when the file exists, `append` when it does not, and `copy` and `move` never overwrite.
- **One union of errors per function**, like `FileReadError` or `FileCopyError`, so a match only names what can happen.
- **All or nothing** (2026-12-25): `overwrite` writes a new file, then renames it. `append` and `append_line` take back a part that was written. A `create` that fails leaves no file.
- **`create_from_bytes` and `overwrite_from_bytes` write `Bytes`** (2026-12-29), in [their spec](spec/0011-writing-bytes-to-files.md). Refused: `create_bytes` and `overwrite_bytes`, which read as if bytes were created, or some bytes of the file replaced. `append_bytes` and `send_bytes` stay short, since the bytes are what is added or sent. Refused: `append_from_bytes` and `send_from_bytes`, which do not say what is sent, and the second would break programs written for 0.3.
- **Only `\n` ends a line**, and a `\r` is kept (2026-12-20).
- **`Directory.delete` only deletes an empty folder**, and links to folders are not followed (2026-12-25).
- **Making a `Path` checks its form**, never the disk.
- **A `Path` is made from its segments**, `Path(segments = ["src", "main.vex"])`, like a [`UrlPath`](#http) (2027-01-02), in [its spec](spec/0088-path-from-segments.md). A name that a user chose could lead anywhere in a text: `"uploads/${name}".to_path()` accepts `uploads/../../etc/passwd`. In a list, each value stays one name. The costs are known: a long path is longer to write, and programs written for 0.3 have to change. Replaced: a whole text, `Path(value = "src/main.vex")`, and the two functions that took a list, `Path.from_parts` and `to_path()`. Refused:
  - the name `parts`, which those functions and `join` had: both kinds of path are made the same way, so one word says it;
  - keeping `Path(value = ...)` too, since there would be two ways to write each path. `text.to_path()` stays, to read a setting or an argument.
- **A segment known only while running is the name of a file or a folder** (2027-01-02): with a `/`, or when it is empty, `.` or `..`, this is an `InvalidPathError`. `..` written in the code is fine, since a review sees it. So `Path(...)` gives a `Result` when a value is inside, unlike a `UrlPath`: a URL can write a `/` as `%2F`, and a file name cannot.
- **A path that starts from `/` is `Path.absolute(segments = [...])`**, and `/` alone `Path.root()` (2027-01-02). Refused: a list that starts with an empty text, which nobody would guess.
- **The playground has a folder in memory**, emptied at each run.

## JSON

- **`text.parse_json<Book>()` and `book.to_json()`** (2026-12-20). Refused: `to_json<Book>()` for reading, the same name for two opposite things.
- **Another key is written on the field**: `first_name: String json "firstName"`. One that nothing would use is refused (2026-12-26).
- **A key with no field is ignored, a missing field is an error**, unless the field is a `Maybe`. The same key twice is an error.
- **`request.json<T>()` and `response.json<T>()` look at the content type first**, and never at the status (2026-12-22).

## Tasks, stopping, channels and limits

**Tasks** (2026-12-20 and 2026-12-21)

- One thread and an event loop. Async functions become state machines in C, for about 1 KB per connection instead of 16 KB with a stack each.
- A `Task` only lives in the function that spawned it, and is awaited there, with no `try` nor `return` in between. This is how no error is lost.
- `await tasks.all()` gives what each task gave, failed or not. Refused: stopping at the first error.
- A list of tasks is made with `spawn` inside the function given to `map`. Refused: a `spawn_each` function.

**Stopping** (2026-12-21)

- Ctrl-C, SIGTERM and SIGHUP cancel every task at its next `await`, free everything, then the program ends by that same signal (130, 143 or 129), as shells expect. Nothing is printed.
- A second signal ends the program at once. A signal ignored at the start, like with `nohup`, stays ignored.

**Channels** (2026-12-21)

- Always bounded: the capacity is a number written in the code, at least 1.
- Two ends: `Channel<T>` receives, and stays in variables and parameters. `Sender<T>` goes anywhere. A channel can then never hold itself, which would leak in a server.
- State shared by several tasks is owned by one task, which receives messages. Refused: a shared cell.
- A program whose tasks all wait for each other says so, and ends with 1.

**Limits** (2026-12-21)

- `within =` is on what waits. It gives a `TimeoutError`. Refused: a general function around any call.
- **On a channel, it is 30 seconds when it is left out** (2026-12-30). It was required until default values existed. A forgotten limit then ends with an error instead of blocking a program that looks alive. Refused: no limit by default, and keeping it required, which made every call longer for a value that is nearly always the same.
- **On the console's input, it is 1 minute when it is left out** (2027-01-01), for `Input.line` and for the `next` of an `InputReader`, in [its spec](spec/0014-limit-on-console-input.md). A program that asks a question nobody answers ends, and a minute is enough to read one and answer. The cost is accepted: a program fed from time to time by another one needs `Duration.forever()`. Refused: `Duration.forever()` by default, as it was before limits, since a forgotten limit would still wait forever.
- **`TimeoutError` is in `InputError`** (2027-01-01), even for a program that writes no limit, which has one anyway. `HttpError` holds it too, and the compiler shows each `match` to complete.
- **Reading a file has no limit** (2027-01-01): a file does not wait for someone.
- **An `InputReader` keeps the line it read, not a `TimeoutError`** (2027-01-01), so the same reader can try again.
- **No limit is written `Duration.forever()`** (2026-12-30), the longest `Duration`, so waiting forever shows in the code. Refused: a `Maybe<Duration>`, a second way to give a limit, and `0`, which already means to take only what is there.
- `await task(within = ...)` cancels the task when the time is over. It never goes on with its result lost.
- When a value and the limit come at the same moment, the value wins.

## HTTP

**Server** (2026-12-21)

- The handler gives an `HttpResponse`, never a `Result`, so every error gets an answer.
- Routing is a `match` in the handler. A router may come later.
- The server listens on every address, and HTTPS is done by a proxy in front.
- **Only `port` is required** (2026-12-30). By default, `max_connections` is 1000, `max_body_size` is 1 MB, and `header_timeout` and `stop_timeout` are 30 seconds. Every setting was written until default values existed. They are all limits, never "no limit": a server that says nothing cannot fill its memory, nor wait forever for a client. `port` has none, since none is expected: 80 needs rights, and 8080 is only a habit.
- A query with the same key twice is answered 400, instead of keeping the last one.
- `until` says what stops the server: `Stop.on_signal()` for signals, or a `Stop()` that a program fires with `await stop.now()`, like in a test. Requests in progress get up to `stop_timeout`, then are cancelled.
- `Stop.on_signal()` stays as it is, for Ctrl-C, SIGTERM and SIGHUP, with no plan to change it (2026-12-26). Refused:
  - `Signal.stop()`: it looks like SIGSTOP, a signal that pauses a program and cannot be caught, and reads like stopping something now;
  - a list of signals in `until`: a program could no longer stop its own server, like a test does, and a signal forgotten in the list would cut the requests in progress.
- A full server makes new connections wait, and closes the one that is idle for the longest time first (2026-12-25). Refused: answering 503, since a short peak then only makes people wait. An open WebSocket is never closed for that. A limit per address belongs to the proxy.

**Requests and responses**

- `HttpStatus`, `HttpMethod` and `HttpHeader` are enumerables. `with_header` refuses the headers that the server writes itself (2026-12-22).
- Every response takes `content =`: `HttpResponse.text`, `html`, `json` and `bytes` (2026-12-22).
- **`content_type` will only take a `Mime`** (2027-01-02, for 0.4), in [its spec](spec/0085-mime-type.md), so `"aplication/json"` no longer compiles. Another type can still be sent with `with_header`. Opening it to a `String` can come later, if people need it.
- **`Mime` is an enumerable of the most used types** (2027-01-02), to keep it small, and one more can be added when people need it. Refused: all those of IANA.
- **A `Mime` is read with `text.to_mime()`** (2027-01-02). A text with parameters, like `text/html; charset=utf-8`, is an error, since nothing is left out in silence. `text.to_content_type()` reads the type and its parameters apart, in a `ContentType`. Refused: `Mime.parse(value = text)`, since [reading a text starts from the text](#bytes).
- **`headers()` will give an `HttpHeaders`** (2027-01-02, for 0.4), in [its spec](spec/0086-headers.md). Today, it gives a `Map` with its names in lowercase, so `get(key = "Content-Type")` compiles and never finds anything. Its `get` takes a union, `HttpHeaderName`: an `HttpHeader`, or an `HttpCustomHeader(name = "x-request-id")`. `with_header` takes it too, so it sends custom headers. A header sent twice has its values apart in `values`, since joining those of `set-cookie` with a comma breaks them. Refused:
  - a `String` in the union: it changes the language for every union, and a name of `HttpHeader` could be written in two ways;
  - two functions, `get` and `get_custom`;
  - the name `Headers`: every type of HTTP starts with `Http`.
- **`request.accepts(mime = ...)`** (2027-01-02, for 0.4), in [its spec](spec/0087-accepts.md), says whether the header `accept` allows a type, and `*/*` and `application/*` count. The cost is known: browsers send `*/*`, so a server asks for `Mime.TextHtml` first, or it answers JSON to them. A header that cannot be read is as if it were not there, so everything is accepted. Refused: `request.preferred(among = ...)`, which reads the weights and chooses, since its name is further from the one of the header.
- The client is built in, so a test can call the server it starts.
- `send` requires `max_body_size` (2026-12-25), so that no server can fill the memory of its client.

**Redirects** (2026-12-28)

- They are not followed, unless the request says so: `request.with_redirects(maximum = 5)`. `maximum` is a number written in the code, like `max_connections`, so a review sees it.
- The name follows `with_header`: it gives another request. Refused: `follow_redirects`, which reads like an action, and an argument of `send` or a setting that every request would have to write.
- What the program wrote is never dropped, changed or sent elsewhere in silence. A 303 makes a `GET`, as the standard says. The rest is a `RedirectError`: a 301 or a 302 on a `POST`, which clients read in two ways, `https` to `http`, and a header `authorization` or `cookie` for another server. Refused: dropping these headers in silence, as most clients do.
- A `WebSocketRequest` never follows one.

**URLs** (2026-12-29)

How they work is in the [README](README.md#urls), and why in [their spec](spec/0070-url.md).

- **`Url` is one type**, for the URL of a request, of a WebSocket and of `origins`, with its scheme as an enumerable, `UrlScheme`. It is checked once, where the text comes in. Refused: a `String`, where a value can change the request, and two types, `HttpUrl` and `WebSocketUrl`, with the same functions.
- **`with_path`, `with_query` and `Url(...)` write the values**, and a text with a value inside does not compile, like for [SQL queries](#sql-queries). Refused: a function that only encodes a text, which can be forgotten.
- **The wrong scheme does not compile when the URL is written in the request**, and is a `UrlSchemeError` otherwise. A request that a server received gives this error too when it is sent, since it has no URL.
- **`with_path` and `with_query` replace.** Adding to them would be another function, once it is needed.
- **A segment `.` or `..` is written `%2E` or `%2E%2E`.** Many servers read it as `..` all the same, and the documentation says so. Refused: an error for these two, which would make `with_path` give a `Result` for everyone.
- **The host has ASCII letters only.** Changing `été.com` to its form in `xn--` needs large tables, and lets a name look like another one. The message says which form to write.
- **No user name and no password**, as before: URLs end in logs.
- **Bytes that are no text are refused**, like `%FF`. Otherwise reading a path would give a `Result` each time.
- **`query()` gives a `DuplicateKeyError`** when a name comes twice. `query()` of an `HttpRequest` cannot fail, since a server answers 400 to such a request before the handler. For a request that the program makes, it gives an empty map then, and the documentation says so.
- **It is not the type of a column in a database**, for now, like [`Port`](#tcp).
- **`Url(...)` takes the parts of a URL** (2026-12-29), in [its spec](spec/0073-url-from-its-parts.md): `scheme`, `base`, `domain`, `port`, `path` and `query`, where only the first two are required. It replaced `Url.from_parts`, and `text.to_url()` replaced `Url(value = text)`. Refused:
  - `Url.parse(value = text)`: [reading a text starts from the text](#bytes);
  - only the scheme and the host, with the rest given by `with_port`, `with_path` and `with_query`.
- **What is given to `Url(...)` is not a field** (2026-12-31): a `Url` keeps its text, and `host()`, `port()` and the others read it. So one read from a text and one made from its parts are the same, and `url.value` is gone.
- **The domain is an enumerable, `Domain.Com`** (2026-12-29), from the list of IANA, like `Timezone`. So a misspelled one, like `.con`, does not compile. Refused: the host as one text, `Host(value = "example.com")`. The costs are known: `localhost`, an IP address and a private name have no domain, so it can be left out, and a new domain needs a new `vexc`, or `to_url()`.
- **A base written in the code is checked also when another part is only known while running** (2026-12-31), since it would be wrong each time. The same goes for a missing port after `tcp://`.
- **`Tcp` and `PostgreSqlConnection` take a whole `Url`** (2026-12-29), so one type says where to connect everywhere. It starts with `tcp://` or `postgresql://`, two schemes made for them, and holds the port. Refused: a type `Host`, with only a `base` and a `domain`, and a `port` next to the URL, since the two could differ. Replaced: the host as a `String`, where `"exa mple.com/evil"` compiled.
- **Nothing comes after the host and the port of a `Tcp` or a `PostgreSqlConnection`** (2026-12-31), not even a `/`, like in `origins`. Neither type can use it, and leaving it out in silence would be a hidden rule: the name of the database in `postgresql://localhost/library` would be dropped. The error is the `UrlSchemeError`, whose message says so, and not one more error to handle.
- **The path of a URL is a type, `UrlPath(segments = ["books", id])`** (2026-12-31), in [its spec](spec/0077-url-path.md): in a `Url`, in `with_path`, in `request.path()` and in `open_to_every_site`. So a wrong path no longer compiles, and a server lets in what its handler sees. The costs are known: comparing a path is longer, and servers written for 0.3 have to change. Replaced: a text that starts with `/`, like `path = Maybe.Some(value = "/books")`. Refused:
  - `Path`: it is for files, and accepts `../../books` or `/payments?id=42`;
  - one text, `UrlPath(value = "/books")`, where a missing `/` or a `//` is one more mistake to look for;
  - the name `parts`, which a `Path` of files had then: a URL has segments. A `Path` [has segments too](#files-and-folders) since 2027-01-02;
  - keeping `request.path()` a `String`.
- **Making a `UrlPath` never fails** (2026-12-31). A `/` in a value is written `%2F`, as `with_path` does. A `/` in a text written in the code does not compile, since it is a mistake there: the message gives the right list. Refused: a `Result`, with an error to handle for each path with an id.
- **The path `/` is `UrlPath.root()`** (2026-12-31), and an empty list written in the code does not compile. In `open_to_every_site`, it opens the whole server, so a review must see it.
- **A path is always written the same way** (2026-12-31): `/a:b` and `/a%3Ab` are equal, and `to_string()` gives `/a%3Ab` for both. Otherwise two paths with the same segments would not be equal. The text of a `Url` never changes.
- **The message for `path.starts_with(value = "/books/")` leaves out the last `/`** (2026-12-31), and says to write `UrlPath(segments = ["books"])`. With an empty text at the end, it would compile and never be true for `/books/42`. This is a line that servers written for 0.3 have.

**Forms** (2026-12-29)

How they work is in the [README](README.md#forms), and why in [their spec](spec/0071-forms-with-files.md).

- **`request.form<Upload>()` reads a form into a type**, like `json<Book>()`, with files or without. Refused: a value to ask, like `form.file(name = "photo")`, where a misspelled name is only seen while running, and a function for each kind of form, since a page changes from one to the other with one word.
- **A field is a text, a file, a number, a date, an enumerable, a `Boolean`, a `Port` or a `Url`.** Refused: only texts and files, since every number would be read by hand.
- **In a `Maybe`, a field left empty is `Maybe.None`**, also for a `String`, since browsers send an empty text for it. Refused: `Maybe.Some(value = "")` for texts, a second rule.
- **A missing `Boolean` is `Boolean.False`**, since browsers do not send a box that is not checked. Refused: only `true` and `false`, like in JSON.
- **The name of a file is `sent_name`**, given as the client wrote it. Refused: an error when it holds a `/`, which browsers send for a whole folder, and keeping only its last part, which changes a value in silence.
- **Pages of other sites are refused by the whole server, not by `form`**: `body()` and `text()` have the same problem.
- **What could be read in two ways is refused**, like a field that says its name twice, a line that continues the one before, or something after the last line. Another program in front of the server could read it the other way.
- **A file left empty is a wrong field where the type has a text**, not a missing one: the page has a file there. For the same reason, an empty text is an error in a `Maybe<FormFile>`, where it shows a forgotten `enctype`.
- **It is read by code written in Vex**, `FormBody` in `src/library`, so C, `--run` and the playground do the same. Refused: two readers, in C and in OCaml, like for JSON, since a form is easy to read wrong.
- **Sending a form with a file is another item, for later.**

**Origins of a server** (2026-12-29)

How they work is in [their spec](spec/0072-http-server-origins.md).

- **`origins` is one required list on `HttpServer`**, for every `POST`, `PUT`, `PATCH`, `DELETE` and WebSocket. A page of another site gets a 403 before the handler. Refused: a list that may be left out, since old programs would compile and refuse their own forms while running.
- **Your own site is written in the list.** Refused: comparing `Origin` with `Host`, which nginx changes by default.
- **`HttpResponse.websocket` has no `origins`**, since two lists can differ by mistake.
- **An origin is compared by its scheme, its host and its port**, which is what an origin is, and there is no `"*"`. A path is refused when the origin is written in the list, and not looked at otherwise, since making an `HttpServer` cannot fail. Replaced: texts compared exactly. Refused: the origin `null`, which any site can make its page send.
- **`open_to_every_site` lists the paths that any site may send to**, with what is below them, and may be left out. Refused: a function, where a mistake opens the server, and having no such list, which makes a public API impossible.
- **They are compared as `starts_with` of [`UrlPath`](#http) does** (2026-12-31), so the server and the handler read the same path. A path that has a `.` or a `..` is never open, also when it is inside a segment, as in `a%2F..%2Fb`: a program behind may read it as a folder.
- **A path of `open_to_every_site` that could never match does not compile** (2026-12-31), like one with a `*`, a `?` or an empty text at its end: it would look open, and be refused while running.
- **`GET`, `HEAD` and `OPTIONS` are not checked**, so a `GET` must change nothing.

## WebSockets

- **`receive` gives a union**, `WebSocketText` or `WebSocketBytes` (2026-12-21).
- **Who can connect is said by the `origins` of the server** (2026-12-29): see [HTTP](#http).
- **The handler returns the `WebSocketClose` to send**, and its code is checked while compiling.
- **Pings are automatic**, and `ping_every` is always written.
- **`receive` waits up to 1 hour when its limit is left out** (2026-12-30): people can listen for long without a word, and pings already see who is gone.
- **A send past its limit cuts the connection**, since half of a message may have left.
- **No compression and no subprotocols** for now.
- **`wss://` works like `https://`** (2026-12-28): see [TLS](#tls).

**Rooms** (2026-12-24 and 2026-12-25)

- `WebSocketRoom` came from the chat example: sockets, channels and tasks were too much code for a common need.
- `broadcast` gives `Nothing` and waits for nobody. A failure is seen in one place, the `join` of the person who lost the connection. Refused: a `Result` listing who missed a message.
- `capacity` is how many texts wait in the whole room. When it is full, those still waiting for the oldest text are cut, so one slow reader cannot fill the memory.
- Refused for now: sending to one person by name, until people using rooms ask for it. To answer first: what happens when two people join with the same name.

## TLS

All of 2026-12-28. How it works is in the [README](README.md#tls), and what it does not do yet at the end of [its spec](spec/0003-tls.md).

- **OpenSSL 3, shared with the system.** A program gets its security fixes without being built again, and needs it where it runs. Refused: OpenSSL inside the program, which would keep an old one.
- **Building `vexc` needs OpenSSL**, where it only needed OCaml. Refused: no TLS in `vexc --run`, against the rule that it does the same as a compiled program.
- **Only programs that can use TLS are linked with it**: those that send a request, open a WebSocket to a server, connect a `Tcp` or read certificates. A URL is only known while running, so `http://` counts too. A program that is only a server does not need it. When it is missing, `vexc` says what to install.
- **`tls` may be left out of `HttpRequest` and `WebSocketRequest`**, and is then `Tls.system()`. It is what people expect without looking, and it is the safe choice. It is an ordinary [default value](#types-and-functions) since 2026-12-30. Refused: writing `tls = Tls.system()` in every request.
- **The errors of TLS are in `HttpError` and `WebSocketConnectError`**, one by one. A limit that ends during TLS gives the `TimeoutError` of the request, since `within` covers everything.
- **A connection that is cut is a `ConnectionLostError`**, also for a body that lasts until the end of the connection. With plain HTTP nobody can tell, so this end is taken for the end of the body.
- **`Tls.system()` and `Tls.trusting(certificates = ...)`**: a program only says which certificates it trusts.
- **Nothing turns the check of the certificate off.** Trusting the certificate of one server is enough to reach it, even when an authority that is not in the text signed it. Refused: an option for tests, which ends in real programs.
- **`Tls.trusting` refuses what it cannot read**: a block that is no certificate, like a private key, and a first line that is not alone on its line. OpenSSL leaves out both in silence.
- **The common name of a certificate is not looked at**, like in browsers: only its list of hosts. Refused: taking the name when there is no list, as OpenSSL does. The error says that the list is missing.
- **The settings of the computer cannot loosen these rules**: what its `openssl.cnf` may change is set again, like the oldest version, or taking a connection that is cut for one that ended.
- **`Tls.trusting` stops the program in the playground**, like `send`. Refused: reading certificates without OpenSSL there, a second reader for something of no use without a network.

## Tcp

All of 2026-12-28. How it works is in the [README](README.md#tcp), and [its spec](spec/0004-tcp.md) has the rules.

- **A client only.** `Tcp(url =)` says where, and `connect` gives a `TcpConnection`. Refused for now: a server, and UDP, which no database needs.
- **Three ways to receive**: `receive` gives what came, `receive_exactly` a number of bytes, and `receive_until` everything up to a byte. The third one is there because each protocol with lines would write it again, and its `max_size` is required so that no server can fill the memory.
- **`receive_until` gives the byte it waited for too**, so nothing is dropped in silence.
- **A second task that receives gets a `ConnectionBusyError` at once.** Refused: waiting for its turn, since each task would then get a part of the answers with no way to know which.
- **Tasks that send take turns**, since what each one sends is whole.
- **What came is never lost**: after an error or a limit, it stays for the next call.
- **A `send` past its limit, or cancelled in the middle, cuts the connection**, like with a WebSocket. A part may have left, and nobody knows which.
- **`secure` gives another connection**, and the first one then only gives errors. When TLS does not start, the connection is closed. Refused: changing the connection in place, where a program that forgets to look at the error goes on in plain text.
- **What came before TLS and was not received is refused**: somebody on the way could have added it.
- **No `close`**: a connection closes after its last use, like a `FileWriter`. `vexc --run` counts no references, so it closes one a little later.
- **The new errors are `TcpConnectError`, `TcpError` and `ConnectionBusyError` only.** The others were there: a negative `length` is a `NegativeLengthError`, and a `byte` over 255 a `ConversionError`, like in `Bytes.from_integers`. Written in the code, both do not compile.
- **`Port` is a type** (2026-12-29), taken by `Tcp`, `HttpServer` and `PostgreSqlConnection`, in [its spec](spec/0069-port.md). It is checked once, where the number comes in, so `connect` has no error for a wrong port. It came in 0.4, since two of the three types are new there. Refused:
  - `TcpPort`: an `HttpServer` has a port too, and nobody calls it a TCP port there. UDP uses the same numbers;
  - names for the usual ports, like `Port.PostgreSql`: the number is what people know, and what the documentation of each server gives;
  - port 0, which means "any free port" for the computer: the program would not know which one it got;
  - a column of a database that is a `Port`, for now: the column is an `Integer`, which `Port(value = row.port)` checks.

## SQL queries

- **Queries are built with functions, before any client of a database** (2026-12-29): a misspelled column, or a number compared with a text, does not compile. The text of each query was run on a real PostgreSQL first. Replaced: a text and a list of values given to `query`, as the only way.
- **A type is the list of the columns**: `SqlTable<Book>`, then `books.pages`. Refused: `Column(name = "pages")`, which can name a column that does not exist, and columns listed by hand next to the type, which can differ from it.
- **`select()` comes last and takes no column**: they are the fields of the row, found from where the query goes. Refused: `select(columns = [...])` first, which says the columns twice, and leaves the compiler with no way to know the type of the rows.
- **A step only has the functions that make sense there**: `limit` needs an `order_by`, `delete` and `update` need a `where`, and `delete_all()` says what it does.
- **`is` and `is_not`, on the column** (2026-12-29): `books.pages.is(value = 150)` is a condition, and not a `Boolean`. Refused: `equals`, which every type already has, and `where_column(name = ..., operator = SqlOperator.GreaterThan, value = ...)`, where nothing ties the value to the type of the column.
- **`Maybe.None` is the `null`**, in a row, a condition and a change. `is` then writes `is null`, and `is_not` writes `is distinct from`, which keeps the rows where the value is missing. Replaced: a type `SqlNull`, a second way to say that a value is missing.
- **Missing values always come last in an order**, and the query says it with `nulls last`. Refused: leaving it to the database, since PostgreSQL and SQLite do the reverse of each other.
- **`sql "page_count"` on a field names its column**, like `json "..."`, and also its name in the rows. A row that gives another name than its table does not compile.
- **`contains` and `starts_with` take plain characters**: a `%` in the value is a `%`. Refused: a function `like`, whose pattern hides what `%` and `_` do.
- **A query can be a text** (2026-12-29), with `SqlQuery.from_text(sql = "...", values = [...])`: without it, a join would not be possible at all. The text and the list of values are written in the code, so the compiler counts them, and no value ever becomes a part of the text.
- **Only the library makes a query from a text it was given.** `SqlQuery(...)` and `parse_json<SqlQuery<Book>>()` do not compile: each would be a door for SQL injection.
- **A change says its table**, `SqlChange<Book>`, so `returning()` checks its columns. A text that changes no table of the program is a `SqlChange<Nothing>`. Replaced: `SqlChange` alone, for which `returning()` could check nothing.
- **The contract `SqlValue` is for the values of a text**, so a type of the program can be one. Its `to_sql()` gives a `String`. Refused: a union, which your own types could not join, and a `Maybe<String>`, since a missing value is already a `Maybe.None`.
- **A query keeps the type of each value** (2026-12-29), and a message shows it: `values = ["Integer 150", "String Dune", "Null"]`. SQLite needs it, since `length(title) > '5'` compares a number with a text there, and finds wrong rows. Replaced: texts alone, enough for PostgreSQL, which reads them with the type of the column.

## PostgreSQL

All of 2026-12-29. [Its spec](spec/0009-postgresql.md) has the rules.

- **`PostgreSqlConnection`** is the type that runs the [queries](#sql-queries), and a variable or a field that holds one is named `connection`. Its name starts like those of its errors and its transaction, `PostgreSqlQueryError` and `PostgreSqlTransaction`. Replaced: `PostgreSql` and `database`, which did not say what the value is, then `PostgreDatabaseConnection`, longer and with no "Sql" in it.
- **The first query connects**. Refused: a step that connects, with a `Result` of its own, since a connection can be lost at any time and every query has to open it again anyway.
- **The type of a column goes into one type of Vex**, with nothing converted. `uuid`, `json`, `jsonb` and the enumerations of PostgreSQL are a `String`. Refused for now: arrays and intervals.
- **What the errors of a database hold**: `SqlUniqueError` has its `constraint`, and `SqlQueryError` its `code`. Refused: the details of the server in the message, since they show the values, like an email address, and a message often ends in a log.
- **A text of SQL cannot start a transaction nor change a setting**: the connections are shared, so the next query to use this one would run there. It does not compile. `set local` does, since it ends with its transaction.
- **A connection closed by the server is replaced before a query, never after**. Refused: sending a query again when its answer never came, since it could make a change twice.
- **`password = Maybe.None`** is a server that asks for none, which PostgreSQL does by default for the programs of the same computer. Refused: an empty text for it, and refusing such a server, which stops many people on their own computer and protects little.
- **Two unions of errors**, `PostgreSqlQueryError` for `query` and `PostgreSqlExecuteError` for `execute`, so a match on a change has no arm for rows that it never reads.
- **`max_connections` is written in the code**, like the one of an `HttpServer`, so a review sees how many connections a program can take from its server.
- **The server is told the limit of each query**, with its setting `statement_timeout`. It stops the query by itself, also when the task was cancelled or the program is gone. Refused: asking the server to cancel it, which needs a second connection at the worst time, and somebody still there to ask.
- **A connection is only kept when its state is known**: after an answer read to the end, outside a transaction, and with no setting that the server says changed on the way. Any other is closed.
- **Only SCRAM-SHA-256 proves the password**, and the server must prove that it knows it too. Refused: MD5 and the password sent as it is, which a false server could use. The message says what to change.
- **More than 1,000,000 rounds are refused.** The server chooses how many, and they block the other tasks: a false one could stop the program.
- **The client asks how values are written** when it connects: dates in ISO, the time in UTC, every digit of a `Float`. A setting of the database then changes nothing. A text cannot change them either, but a function like `set_config` can: the documentation says so.
- **How a transaction ends**: a function given to `transaction` ends with a `SqlCommit` or a `SqlRollback`, and each holds a value of the program. A built-in function knows nothing of the program, so `transaction` only fails with errors of the database: an error of the program goes through as the value of a `SqlRollback`, and the program gives it back after. Refused:
  - a transaction that also fails with the errors of the program, which needed [unions with no name](#enumerables-unions-contracts-and-generics);
  - a function whose `Result.Ok` always commits, as the only way: a refusal by the program is no error of the database, so what came before it would be kept;
  - `begin()`, then `commit()` on the transaction: a forgotten `commit()` compiles, and `vexc --run` would undo later than a compiled program;
  - an enumerable for the outcome: its variants hold no value, so nothing could come out of the transaction.
- **`commit_all`** is for transactions that only undo on an error of the database: `Result.Ok` commits. Its name says so, and `transaction` stays for the others.
- **The isolation level of a transaction is always `read committed`**, and the client asks for it by name: each query sees what was committed before it started. It is the default of PostgreSQL, so what people know. Refused: leaving it to a setting of the server, which the code would not show. An `isolation` argument can come later.
- **The first error ends a transaction**, and a commit after it is an error. Refused: what PostgreSQL does alone, which is to undo everything without a word when it is asked to commit.
- **The functions of a transaction give a `PostgreSqlTransactionError`**, so those of the connection never name a `SqlTransactionEndedError`, which they cannot give.
- **Any error ends a transaction**, also those that PostgreSQL knows nothing about: a row that does not fit its type, a query that waited too long for its turn, or one whose task was cancelled. Refused: going on after them, since the program would commit without what it asked for.
- **The function of a transaction runs as a task**, so its limit stops it anywhere it waits, not only in a query. A transaction that is late or cancelled has its connection cut at once: its locks would stop other programs.
- **The server is told the limit of the transaction too**, with its setting `idle_in_transaction_session_timeout`, and undoes everything by itself when the program is gone. Its `transaction_timeout` says it better, but came with PostgreSQL 17.
- **A transaction ended by a deadlock is not run again**: it is a `SqlQueryError`, whose documentation says what to do. Refused: running the function a second time in silence, since it may have done something else than queries.
- **It is written in Vex**, on `Tcp`, except what lends the connections to the tasks. Values never change in Vex, so this part is in C and in OCaml: `SqlPool` and `SqlPlace`, which programs do not see. A cancelled task then gives its place back by itself.
- **A program that only writes queries is not checked with the client**: `vexc` reads the files of each client when an import names one of its types.

## SQLite

All of 2026-12-29, unless another date is given. [Its spec](spec/0010-sqlite.md) has the rules.

- **The SQLite of the system**, for compiled programs and for `vexc`, like OpenSSL. Refused: SQLite inside `vexc`. Every program would have the same version, with nothing to install, but compiling it takes much longer than a usual program.
- **SQLite 3.39 or newer**, since `is_not` writes `is distinct from`, which came with it. Refused: another text for the older ones, since a query has the same text everywhere.
- **`Sqlite(path = ...)` says where, and `open()` gives a `SqliteConnection`** (2027-01-02), in [its spec](spec/0089-sqlite-connection.md), like a `Tcp` and its `TcpConnection`. Replaced: `Sqlite.open(path = ...)`, which gave a `Sqlite`, the only thing opened that way. Refused:
  - a function given to the connection, like `Sqlite(path = ...).connect(with = ...)`, which closes the file at its end. The file already closes after its last use, so nothing can be forgotten. The function could also give its connection back, so every query would need an error for one that is closed, and a server would run inside it, one level deeper for each database;
  - `connect` as the only name, which does not say whether a missing file is made.
- **`create` and `open` are two functions**, like those of a `File`. Refused: what SQLite does alone, which is to make an empty database when a name is misspelled.
- **Dates are texts, in ISO 8601**, which its functions read. An `Instant` always has 6 digits after the seconds, so the order of the texts is the one of time. Refused: numbers, smaller, but nobody can read them in the file, and a number does not say what it counts.
- **A `Decimal` that SQLite would round is an error**, and nothing is sent. Refused: rounding it without a word, and a text, which keeps every digit but sorts 10 before 9 and cannot be added.
- **Each value is checked when it is read**, since a column of SQLite can hold anything. Refused: converting, like the text `12` into an `Integer`.
- **The settings follow PostgreSQL where they change what a query finds**: `like` sees a difference between uppercase and lowercase letters, foreign keys are checked, and a name between `"` is never a text. The order of the texts still differs, and the documentation says so. Refused: an order of our own, which another program that opens the file would not have.
- **One query at a time for each `SqliteConnection`**, on a thread apart, so the other tasks go on. Refused: several connections to the same file, since only one can write anyway, and a database in memory has only one.
- **`within` counts the wait**: for the other queries, and for another program that uses the file. This last one is a `SqliteBusyError`, apart from a `TimeoutError`, since trying again later can work.
- **A `TimeoutError` means that nothing was changed**: the program waits until SQLite says that it undid the change. A change that ended just in time is a `Result.Ok`.
- **A transaction starts with `begin immediate`**. Refused: what `begin` does alone, where two programs that both read, then write, can fail in the middle.
- **It has its own errors and its own `SqliteTransaction`**, so a match has no arm for a password or a network. `SqlTransactionOutcome`, and the errors that both can give, are shared.
- **The playground has no SQLite**: opening a database stops the program with a message. Refused for now: SQLite compiled for browsers, which every visitor would load.

## Memory

- **Reference counting** (2026-12-19). Values never change, so none can point back to itself, and counting frees everything at once, with no pause. Refused: the Boehm garbage collector, even for a while, and the garbage collector once planned for 1.0.
- **A function owns its parameters**, and a value is handed over at its last use. This is what lets a list grow in place.
- **Every test program must free everything**, checked under AddressSanitizer at each run of the tests.
- **Without memory left, the program says so and ends with 134** (2026-12-25), without the crash file that a signal would leave, since it could hold secrets.
- **Maps and sets use SipHash with a random key** (2026-12-25), so nobody can choose keys that slow a server down. The order of the entries never depends on it.

Measured, and not worth it for now: short texts kept in the variable, writing `${...}` straight into the output, and SIMD.

## Compiler and generated C

- **Vex compiles to C** (2026-12-25 to 2026-12-27). Refused after measuring:
  - OCaml: 5 million additions into a list took 214 to 322 ms and 190 MB, against 6 ms and 43 MB in C;
  - LLVM's format: it would save 8 to 9 % of Clang's time at most, and lose portability and a runtime that people can read;
  - C++: the same programs, made valid C++ and built with Clang on a Mac, took 6 to 30 % longer to build (14 to 26 ms), for the same size and memory, and ran no faster. C++ also refuses some of the jumps that async functions resume with. Its `shared_ptr` is twice as large as a pointer, and its destructors run at the end of a block, not at the last use of a value. Not measured: GCC, and a runtime rewritten in C++ style.
- **`vexc` is one executable, with no file beside it** (2026-12-26). The C runtime is in `src/runtime`, and `src/build.ml` puts it inside `vexc`. It uses the OpenSSL of the system: see [TLS](#tls).
- **`CC` chooses the C compiler** (2026-12-26). Every test passes with GCC and with Clang.
- **`--quick` is `-O1` with fewer passes, not `-O0`** (2026-12-25). At `-O0`, each call takes 2 to 3 times more stack, so a program could stop only in quick mode. Both modes must behave the same.
- **To compile sooner, `vexc` writes less C** (2026-12-25): the time of GCC follows the size of the program it makes. Refused after measuring:
  - `-fno-inline-functions`: 25 % less time, but programs up to 40 % slower;
  - leaving out some passes of `-O2`: 20 % less time, but channels about 10 % slower, and larger small programs;
  - `-flto` in parallel: it needs `make`, and is slower without it;
  - `-fno-tree-sra` in `--quick`: each call takes twice as much stack;
  - the C of one program split in several files.
- **`vexc --run`, compiled programs and the playground give the same output and exit code.** One interpreter runs programs and checks constructors (2026-12-25).
- **`vexc --run` waits with `select`**, so it holds about 1,000 connections (2026-12-21). It is for trying programs. Compiled ones use epoll or kqueue.
- **The language server is the compiler** (2026-12-19), with `vexc --lsp`, never a second implementation.
- **Every syntax error at once, each one once** (2026-12-30). One mistake gives one message: showing fewer errors is better than showing a wrong one.
  - After a mistake, the compiler leaves out the smallest part that holds it: a statement, an arm, a field, an argument or an item of a list. The lines show where it ends, as they are indented. When the brackets around it are then not closed as they should, the whole declaration is left out, up to the next line that starts one.
  - An error that can come from the one before it is not shown.
  - A bracket that is never closed is shown where it opens.
  - 20 errors are shown for each file at most, then how many are left out: a file that is not Vex could give hundreds.
  - Refused: checking the types when a file has a syntax error. What was left out would give wrong errors everywhere it is used.
- **Every error has a name, and a link to the documentation** (2027-01-01), in [its spec](spec/0035-named-errors.md): `error: missing_arm`, then `message:`, then `documentation:`.
  - A name is for a kind of mistake, so the errors that are corrected the same way share one. Refused: a name for each of the 570 texts, since a message split in two would need a new one, and about 30 families, which say little.
  - The link leads to the section that exists already, in the README or in the standard library. An error that no section explains has none. Refused: a page for each error, over 100 to keep right when the message already says what to write.
  - The sentences of a message have no colon, and the code that has one is between brackets or quotes, or takes its own line, indented: only `error:`, `message:` and `documentation:` start a line with one. Replaced: messages like "Write: ...".
  - The link comes last, so it shows where a long message ends. Refused: before the message, where it separates the name from what people read first, and a message with no `message:` in front of it.
- **A type that exists nowhere is listed with the missing imports** (2026-12-31), in every file of the project. It is wrong whatever the imports are. Before, a missing import in one file hid it in the others, and an editor showed no error where it was. The other errors about types still wait for the imports, since what a name means is not known without them.
- **Autocomplete asks the checker** (2026-12-30): the name at the cursor is replaced by one that the file does not have, and the checker stops when it meets it, knowing what is expected there. Even the arguments of a built-in come from checking a call of it, so a new one is suggested with nothing to add. Refused: a list of the built-ins and their functions, written a second time for the editor.
- **What a suggestion writes** (2026-12-30):
  - A function writes its call with the arguments it needs. Those with a default are left out, as the editor can show them in gray. Inside the call, they are suggested with their default, like `size = 20`, so anyone can choose to change them or to leave them.
  - A name that is not imported is suggested too, and choosing it adds its import. The import is in the code, so nothing is hidden.
  - All the arms missing in a `match` are one suggestion. Each one is also suggested alone.
  - A function shows its signature only. Its text comes with hover.
  - The function given to `each` has the error that goes there, like the one of the function around a `try`, and `async` after `await` or `spawn` (2027-01-02). When nothing says the error, it is `SomeError`, selected, to be replaced. Hover shows it too, until there is a function. Refused: `Type`, which does not say that an error goes there, and `Error`, a contract: left in the code, it asked for an import, then was no type.
- **What a hover shows** (2026-12-30), in [its spec](spec/0060-language-server.md): the declaration, its `doc`, then each parameter or field that has one.
  - A function that is called shows the types of this call: `List<String>`, not `List<U>`.
  - A built-in shows the first paragraph of its section in the documentation, or its line in a table of errors, then a link to the section. The build puts these texts in `vexc`, so they are written once. A test refuses a built-in that has none.
  - The name of an argument of a built-in only has the link: the text is about the function, not about this argument.
  - A field shows its `json`, `sql` and `form` everywhere, also on the argument that fills it, as in `User(first_name = "Ada")` (2026-12-31). It is the same field, so it looks the same.
  - A function that a contract asks for, with no `doc`, shows the one of the contract, and says it: "From the contract Shape". Refused: showing nothing, when the text is one line away.
  - `match`, `try` and the other words of the language show nothing, and neither does a type parameter.
  - A `doc` is shown as it is written, and not read as Markdown.
  - 20 fields, variants or types are shown at most, then how many more there are: `HttpStatus` has 58.
- **Where going to a declaration leads** (2026-12-31), in [its spec](spec/0060-language-server.md): the place that a hover already finds, so both always speak of the same declaration.
  - A type that is made goes to its `new`, when it has one: this is the function that runs.
  - Through a contract, it goes to the line of the contract. Refused: going to one of the types that keep it, which would be a guess.
  - What is built in goes nowhere. Refused: a file made by `vexc` for each built-in, which can only be read. The hover links to the documentation, which says more.
- **The Zed extension** (2027-01-01), in `editors/zed`, starts `vexc --lsp`, and colors code with a Tree-sitter grammar, the only kind that Zed reads.
  - The grammar is in `editors/tree-sitter`, apart from the extension, so Neovim and Helix can use it too. Refused: a repository of its own, where it could fall behind the compiler. The build of the extension tries it on every program of the tests that compiles.
  - The grammar accepts more than the compiler: saying what is wrong is the work of `vexc --lsp`.
  - Docker Compose builds it. Refused: only "Install Dev Extension", which needs Rust on your computer. What is built is not in the repository.
  - It never downloads `vexc`: it starts the one of your `PATH`, or the one that your settings name, and says so when there is none.
- **Only OCaml 5.5 and newer** (2026-12-25). Vex 1.0 will come ready built, so only the project itself builds the source.

- **Built-in types can be written in Vex** (2026-12-29), in `src/library`, a file for each one. A program that imports one is checked with them, as if they were its own, so C, `--run` and the playground do the same with nothing more to write. The compiler only adds what needs the fields of a type. The types that only the library uses have a name with a `_`, which no program can declare: `SqlPart` stays free for yours. Refused: writing them in C and in OCaml, twice the work for each function.

## Tests, documentation and distribution

- **The tests live in the repository**, in `tests/`, and each program runs compiled and with `--run`.
- **The documentation is two files** (2027-01-01): the README explains Vex, and [STANDARD_LIBRARY.md](STANDARD_LIBRARY.md) has the functions of every built-in type, which were its section "API". GitHub only shows the first 512,000 bytes of a file: the README had 522,013, so its last sections, the roadmap too, were missing with nothing to say so. A test now fails when one of them has more than 500,000. Refused: shorter texts, which only wait for the next feature, and for now a file for each type, where nobody can search all of them at once on the page.
- **The samples of the documentation compile**: a test tries each of them (2026-12-28). `<!-- skip -->` leaves one out, and `<!-- error -->` marks one that must fail. A sample may store a `Result` or a `Maybe` it never reads, the one mistake the test lets pass: handling it each time would hide what the sample shows.
- **The roadmap only lists what is left** (2026-12-24), one short line for each item (2026-12-28). What a finished feature does belongs to its own section.
- **Each item of the roadmap has a spec**, in [spec](spec/README.md) (2026-12-28), like `spec/0004-tcp.md`. It is reviewed before any code is written. Its number never changes, even when the roadmap does.
- **Two versions in the roadmap, 0.4 and later** (2026-12-28). Replaced: a list for each of 0.5, 1.0, 1.1 and 2.0.
- **No ready-built compiler in the repository or on tags** before 1.0 (2026-12-18).
- **Windows goes through WSL** (2026-12-18): the generated C needs signals, `poll` and `getentropy`.

## Agreed for later

The details are in the [specs](spec/README.md). These are the choices already made:

- **Databases** (0.4, 2026-12-28): [`Tcp`](#tcp) came first, with TLS under it, then [`PostgreSqlConnection`](#postgresql). [`Sqlite`](#sqlite) came last, a type of its own. The password check of PostgreSQL needs an XOR on `Bytes`, which is public, and PBKDF2, which [is not](#bytes). Replaced: one `Sql` type with a `SqlDriver`.
- **Mail** (0.4, 2026-12-28): a client that only sends, in [its spec](spec/0064-mail.md). It is the last item of 0.4. Nothing waits for it, so it can move to the next version. Refused: reading a mailbox, a much larger protocol that few programs need, and a mail server.
- **Storing passwords** (2026-12-28) is an item of its own, in [its spec](spec/0066-storing-passwords.md): it needs a function that is slow on purpose, like Argon2id. Refused: SHA-256 for this, which is made to be fast, and making bcrypt texts (2026-12-29), since bcrypt uses little memory and most versions ignore what comes after 72 bytes. Checking the bcrypt texts of a site that moves to Vex can come later, if someone needs it.
- **Capabilities** (2026-12-23): the compiler finds what a program does, and checks it against `platform console allow(file_writer = "./logs")`, written in the program. Refused: side effects given as parameters, `uses (File)` on functions, and permissions given to the command.
- **Fakes in tests**: `Test(...).with(fakes = [File.fake()])`, the same form for all of them.
- **Profiler, then debugger** (2026-12-25): the profiler on compiled programs, since true memory needs them, and the debugger on `--run`, since stepping needs the interpreter.
- **The profiler also gives the totals of the run** (2026-12-31), in [its spec](spec/0036-profiler.md): the time, the peak of memory, the allocations and the exit code. The number of allocations comes with their bytes in all, since two programs with the same number can ask for 1.7 MB or for 1 GB. A program stopped by a signal shows `Stopped by: SIGINT`, since it gave no exit code. The totals are built first, then the table of each line, since they are useful alone. Refused: a `--usage` option for `--run`, whose numbers would be those of the interpreter, 15 MB for a "Hello world" that only asks for 96 bytes once compiled, and `Exit code: 130` after Ctrl-C, which comes from the shell.
- **Packages are in `vex_packages`** (2026-12-31), at the root of the project, in [their spec](spec/0051-packages.md): `from claude.mcp import Server` is `vex_packages/claude/mcp/Server.vex`. Your own modules never have a dot, so a line tells whose code it is, and a folder of yours can be named `claude` too. One put there by hand works like one that was installed. Refused: packages at the root, where nothing tells them from your own folders, and the names `modules`, which the README uses for your own files, and `packages`, which a project can already have.
- **The `vex` command**: `vex build` makes the fastest program, and `--quick` compiles sooner (2026-12-28). Forgetting `--quick` only makes the author wait. Replaced: a quick `vex build` with `--production` (2026-12-26), where a forgotten option gave a slower program to users.
- **A REPL is not as strict as a program** (2026-12-28), in [its spec](spec/0063-repl-code-tester.md): a name can be declared twice, what is not used is not an error, and an expression alone shows its value. People try things there, one line at a time. In a program, all three stay errors.
- **The `javascript` platform** comes later (2026-12-14).
- **No proofs** (2026-12-23): generated tests and mutation tests instead.

## Still open

Most open questions are at the end of each [spec](spec/README.md). These are not written there:

- Before 1.0: whether the check value in front of each block of memory stays in every program, or only in the tests. It catches mistakes of the compiler, and takes 8 bytes with the room left in the block.
- Whether tests should fail when they do something for real that is not faked. For now, they do not.
