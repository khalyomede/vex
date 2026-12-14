# Vex

The programming language for humans who like to sleep at night.

## Summary

- [About](#about)
- [Installation](#installation)
- [Documentation](#documentation)
- [Roadmap](#roadmap)

## About

Vex is designed for mission-critical apps, and for developers who care about type safety.

Its syntax aims to feel modern and to read like plain English, while the compiler is strict enough that you can trust a compiled program not to crash unexpectedly. Everything that can fail says so in its type, and the compiler refuses a program that forgets to handle it.

In Vex, every value has a type, and every type has its own functions. A `Boolean`, a `String`, or your own `Invoice`: you call a function on the value itself, like `age.add(value = 1)`.

### How "Hello world" was designed

Every Vex program starts with a `main.vex` file. Here is how printing "Hello world" evolved, one rule at a time.

A first idea is a simple function call.

<!-- skip -->
```typescript
log("Hello world")
```

But in Vex, every function belongs to a type. Printing is about the program's output, so `log` belongs to `Output`.

<!-- skip -->
```typescript
Output.log("Hello world")
```

Every type a file uses must be imported, even built-in ones. This way, the top of a file tells you everything it depends on.

<!-- skip -->
```typescript
from vex import Output

Output.log("Hello world")
```

A program runs somewhere: here, in a console. The first line names that platform.

<!-- skip -->
```typescript
platform console

from vex import Output

Output.log("Hello world")
```

A console program ends with an exit code, which tells the system whether it worked: `0` means success.

<!-- skip -->
```typescript
platform console

from vex import Output

Output.log("Hello world")

return 0
```

Writing to the output takes time, so `Output.log` is asynchronous: the program must `await` it.

<!-- skip -->
```typescript
platform console

from vex import Output

await Output.log("Hello world")

return 0
```

Writing can also fail, for example when the disk is full, or when the program reading the output stopped. Vex makes you handle that, here by returning a different exit code.

<!-- skip -->
```typescript
platform console

from vex import Output
from vex import Result

return match await Output.log("Hello world") {
  Result.Ok -> 0
  Result.Error -> 1
}
```

Lastly, every argument is named, so a call reads on its own, without looking up the function.

```typescript
platform console

from vex import Output
from vex import Result

return match await Output.log(message = "Hello world") {
  Result.Ok -> 0
  Result.Error -> 1
}
```

### What Vex is for

Vex is well suited for programs like:

- Web APIs and server-side rendered web apps
- Command line tools
- Scheduled tasks and queue workers

### Key ideas

- **Safety**: No `null`/`nil`, no unexpected throwed exceptions, no `undefined`, no `Any`, no `panic()`, no `mut`
- **Immutability**: a value never changes. To change something, build a new value from the old one.
- **Explicit errors**: a function that can fail returns a `Result`, and the compiler refuses a program that ignores it. There are no exceptions and no `null`.
- **Readability**: arguments are always named, and there are no symbols for operations: you write `price.add(value = tax)`, not `price + tax`.
- **Checked early**: values written in the code are checked while compiling. An impossible value is a compile error, not a crash in production.
- **No memory management**: you never allocate or free memory yourself.
- **Safe parallelism** (planned): since values never change, parallel code will not be able to corrupt shared memory.

Vex favors safety and clarity over raw speed. Programs compile to native code, through C.

## Installation

To try Vex without installing anything, open the [playground](https://khalyomede.github.io/vex/playground/): write a program in your browser, and the compiler checks it as you type. Running programs in the playground comes next.

Vex is not packaged yet. Its compiler, `vexc`, is written in OCaml, and the easiest way to try it is with Docker, from this folder:

```bash
docker compose build
docker compose run --rm ocaml main.vex
docker compose run --rm --entrypoint ./main ocaml
```

The first command builds the compiler, the second compiles `main.vex` into a `main` program, and the third runs it.

### Working on the compiler

The compiler is a single OCaml file, [src/vexc.ml](src/vexc.ml). Its tests live in [tests](tests):

- `tests/programs`: programs in one file, like `recursion_ok.vex`.
- `tests/projects`: programs split into modules, one folder each.
- `tests/examples`: the results of the examples at the root, and of the `places` project.

Next to each test, a `.expected` file holds what must happen: the compiler's message when the program must not compile, or what the program prints, followed by its exit code. To run every test, or only those whose name contains a word:

```bash
docker compose run --rm --entrypoint sh ocaml tests/run.sh
docker compose run --rm --entrypoint sh ocaml tests/run.sh maybe
```

The tests build the compiler from `src/vexc.ml` themselves, so they never run an outdated one. After changing a message or a behavior on purpose, rewrite the `.expected` files, then review the changes with `git diff`:

```bash
docker compose run --rm --entrypoint sh ocaml tests/run.sh --update
```

### The playground

The playground is a static page in [docs/playground](docs/playground), published by GitHub Pages. It runs the real compiler: [js_of_ocaml](https://ocsigen.org/js_of_ocaml/) turns `src/vexc.ml` into JavaScript, and [src/playground.ml](src/playground.ml) gives the page a `vexCheck(code)` function. After changing the compiler, rebuild `docs/playground/vexc.js`:

```bash
docker compose run --rm playground
```

The examples in its menu come from the `.vex` files at the root, plus [docs/playground/examples/mistake.vex](docs/playground/examples/mistake.vex). After changing one, rewrite `docs/playground/examples.js`:

```bash
sh docs/playground/examples.sh
```

To try the page on your computer, serve `docs` like GitHub Pages does, then open <http://localhost:8417/playground/>:

```bash
docker compose up docs
```

### Editor support

Vex has syntax highlighting for Visual Studio Code, in [editors/vscode](editors/vscode). To try it, copy that folder into your extensions folder, and restart VS Code:

```bash
cp -r editors/vscode ~/.vscode/extensions/vex
```

## Documentation

- [Hello world](#hello-world)
- [Commands](#commands)
- [Programs and modules](#programs-and-modules)
- [Comments](#comments)
- [Variables](#variables)
- [Built-in types](#built-in-types)
- [Functions](#functions)
- [Async functions](#async-functions)
- [Errors](#errors)
- [Your own types](#your-own-types)
- [Unions](#unions)
- [Contracts](#contracts)
- [match](#match)
- [Equality](#equality)
- [Projects and imports](#projects-and-imports)
- [Tests](#tests)
- [Examples](#examples)

### Hello world

Here is how to print "Hello world" in the console.

```typescript
// main.vex
platform console

from vex import Output
from vex import Result

return match await Output.log(message = "Hello world") {
  Result.Ok -> 0
  Result.Error -> 1
}
```

### Commands

Today, the compiler is a single command: `vexc` turns a `.vex` file into a program you can run.

```bash
vexc main.vex
./main
```

It also leaves the generated C code next to it, in `main.c`.

A `vex` command is planned, with `vex run main.vex` to try a program, and `vex build --os linux main.vex` to build it for a given system.

### Programs and modules

Every file starts by saying what it is.

- `platform console` starts a **program**: a file you compile and run. It ends with `return` and an exit code between `0` and `255`, where `0` means success.
- `module app` starts a **module**: a file that a program imports. See [Projects and imports](#projects-and-imports).

The smallest program does nothing, and succeeds.

```typescript
platform console

return 0
```

### Comments

Comments explain your code to other humans. A comment starts with `//` and takes its own line.

```typescript
from vex import String

// The name printed on the invoice.
variable customer: String = "Ada"
```

### Variables

A variable gives a name to a value, so you can reuse it. You write its name, its type and its value.

Names are written in `snake_case`: lowercase words joined by `_`.

```typescript
from vex import String

variable first_name: String = "Ada"
```

A value never changes, and a name cannot be reused. To get a different value, give it a new name.

<!-- error -->
```typescript
// Does not compile: "retries" already exists.
from vex import Integer

variable retries: Integer = 3
variable retries: Integer = 4
```

### Built-in types

Vex comes with these types. Like every type, they must be imported before you use them, with `from vex import ...`.

- [Boolean](#boolean)
- [Integer](#integer)
- [Float](#float)
- [String](#string)
- [List](#list)
- [Maybe](#maybe)
- [Result](#result)
- [Nothing](#nothing)

Each function is shown with its signature: the value it is called on comes first, in parentheses, then the function's name, its parameters, and the type it gives back. In `List<T>`, `T` stands for the type of the items.

<!-- skip -->
```typescript
function (number: Integer) add(value: Integer): Result<Integer, OverflowError>
```

#### Boolean

A Boolean is either `Boolean.True` or `Boolean.False`. You check it with [match](#match).

```typescript
from vex import Boolean
from vex import String

variable conditions_accepted: Boolean = Boolean.True

variable message: String = match conditions_accepted {
  Boolean.True -> "Your account has been created."
  Boolean.False -> "Please accept the conditions first."
}
```

##### Boolean functions

- [not (Boolean)](#not-boolean)
- [and (Boolean)](#and-boolean)
- [or (Boolean)](#or-boolean)
- [equals (Boolean)](#equals-boolean)

###### not (Boolean)

Gives the opposite value.

<!-- skip -->
```typescript
function (boolean: Boolean) not(): Boolean
```

```typescript
from vex import Boolean

variable is_banned: Boolean = Boolean.False

// Boolean.True
variable is_allowed: Boolean = is_banned.not()
```

###### and (Boolean)

Gives `Boolean.True` when both values are true.

<!-- skip -->
```typescript
function (boolean: Boolean) and(value: Boolean): Boolean
```

```typescript
from vex import Boolean

variable is_adult: Boolean = Boolean.True
variable has_card: Boolean = Boolean.False

// Boolean.False
variable can_borrow: Boolean = is_adult.and(value = has_card)
```

###### or (Boolean)

Gives `Boolean.True` when at least one of the values is true.

<!-- skip -->
```typescript
function (boolean: Boolean) or(value: Boolean): Boolean
```

```typescript
from vex import Boolean

variable is_admin: Boolean = Boolean.False
variable is_author: Boolean = Boolean.True

// Boolean.True
variable can_edit: Boolean = is_admin.or(value = is_author)
```

###### equals (Boolean)

Gives `Boolean.True` when both values are the same.

<!-- skip -->
```typescript
function (boolean: Boolean) equals(value: Boolean): Boolean
```

```typescript
from vex import Boolean

variable wants_newsletter: Boolean = Boolean.True
variable subscribed: Boolean = Boolean.False

// Boolean.False
variable up_to_date: Boolean = wants_newsletter.equals(value = subscribed)
```

#### Integer

An Integer is a whole number, from -2⁶³ to 2⁶³ - 1 (about 9 billion billion).

```typescript
from vex import Integer

variable max_retries: Integer = 5
```

Arithmetic can fail: a result too large for an Integer is an `OverflowError`, and dividing by zero is a `DivisionByZeroError`. So these functions return a [Result](#result).

##### Integer functions

- [add (Integer)](#add-integer)
- [subtract (Integer)](#subtract-integer)
- [multiply (Integer)](#multiply-integer)
- [divide (Integer)](#divide-integer)
- [remainder (Integer)](#remainder-integer)
- [equals (Integer)](#equals-integer)
- [is_less_than (Integer)](#is_less_than-integer)
- [is_greater_than (Integer)](#is_greater_than-integer)
- [is_between (Integer)](#is_between-integer)
- [to_string (Integer)](#to_string-integer)
- [to_float (Integer)](#to_float-integer)

###### add (Integer)

Adds a number.

<!-- skip -->
```typescript
function (number: Integer) add(value: Integer): Result<Integer, OverflowError>
```

```typescript
from vex import Integer
from vex import Result

variable age: Integer = 25

// 35
variable age_in_ten_years: Integer = match age.add(value = 10) {
  Result.Ok(older) -> older
  Result.Error -> age
}
```

###### subtract (Integer)

Subtracts a number.

<!-- skip -->
```typescript
function (number: Integer) subtract(value: Integer): Result<Integer, OverflowError>
```

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result

variable stock: Integer = 12

// Result.Ok(9)
variable left: Result<Integer, OverflowError> = stock.subtract(value = 3)
```

###### multiply (Integer)

Multiplies by a number.

<!-- skip -->
```typescript
function (number: Integer) multiply(value: Integer): Result<Integer, OverflowError>
```

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result

variable delay: Integer = 5

// Result.Ok(10)
variable next_delay: Result<Integer, OverflowError> = delay.multiply(value = 2)
```

###### divide (Integer)

Divides by a number, and rounds toward zero: `7` divided by `2` is `3`. It fails with a `DivisionError`, which is either a `DivisionByZeroError` or an `OverflowError`.

<!-- skip -->
```typescript
function (number: Integer) divide(value: Integer): Result<Integer, DivisionError>
```

```typescript
from vex import DivisionError
from vex import Integer
from vex import Result

variable minutes: Integer = 135

// Result.Ok(2)
variable hours: Result<Integer, DivisionError> = minutes.divide(value = 60)
```

###### remainder (Integer)

What is left after dividing, with the sign of the divided number.

<!-- skip -->
```typescript
function (number: Integer) remainder(value: Integer): Result<Integer, DivisionByZeroError>
```

```typescript
from vex import DivisionByZeroError
from vex import Integer
from vex import Result

variable minutes: Integer = 135

// Result.Ok(15)
variable minutes_left: Result<Integer, DivisionByZeroError> = minutes.remainder(value = 60)
```

###### equals (Integer)

Gives `Boolean.True` when both numbers are the same.

<!-- skip -->
```typescript
function (number: Integer) equals(value: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable answer: Integer = 42

// Boolean.True
variable is_right: Boolean = answer.equals(value = 42)
```

###### is_less_than (Integer)

Gives `Boolean.True` when the number is smaller than the other.

<!-- skip -->
```typescript
function (number: Integer) is_less_than(value: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable age: Integer = 16

// Boolean.True
variable is_minor: Boolean = age.is_less_than(value = 18)
```

###### is_greater_than (Integer)

Gives `Boolean.True` when the number is larger than the other.

<!-- skip -->
```typescript
function (number: Integer) is_greater_than(value: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable cart_total: Integer = 120

// Boolean.True
variable free_shipping: Boolean = cart_total.is_greater_than(value = 100)
```

###### is_between (Integer)

Gives `Boolean.True` when the number is between the minimum and the maximum, both included.

<!-- skip -->
```typescript
function (number: Integer) is_between(minimum: Integer, maximum: Integer): Boolean
```

```typescript
from vex import Boolean
from vex import Integer

variable rating: Integer = 5

// Boolean.True
variable is_valid: Boolean = rating.is_between(minimum = 1, maximum = 5)
```

###### to_string (Integer)

Gives the number as a text.

<!-- skip -->
```typescript
function (number: Integer) to_string(): String
```

```typescript
from vex import Integer
from vex import String

variable year: Integer = 2026

// "2026"
variable text: String = year.to_string()
```

###### to_float (Integer)

Gives the number as a Float. It is exact up to 2⁵³, about 9 million billion.

<!-- skip -->
```typescript
function (number: Integer) to_float(): Float
```

```typescript
from vex import Float
from vex import Integer

variable quantity: Integer = 3

// 3.0
variable amount: Float = quantity.to_float()
```

#### Float

A Float is a number with decimals, precise to about 15 digits. It is always written with a dot: `2.0`, not `2`.

```typescript
from vex import Float

variable grade: Float = 17.79
```

A Float is always a real number: a result too large to fit, or a division by zero, is an error, never "infinity". So arithmetic returns a [Result](#result), like for Integers.

##### Float functions

- [add (Float)](#add-float)
- [subtract (Float)](#subtract-float)
- [multiply (Float)](#multiply-float)
- [divide (Float)](#divide-float)
- [equals (Float)](#equals-float)
- [is_less_than (Float)](#is_less_than-float)
- [is_greater_than (Float)](#is_greater_than-float)
- [is_between (Float)](#is_between-float)
- [round (Float)](#round-float)
- [floor (Float)](#floor-float)
- [ceil (Float)](#ceil-float)
- [to_string (Float)](#to_string-float)

###### add (Float)

Adds a number.

<!-- skip -->
```typescript
function (number: Float) add(value: Float): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import Result

variable price: Float = 9.5

// 11.5
variable with_shipping: Float = match price.add(value = 2.0) {
  Result.Ok(total) -> total
  Result.Error -> price
}
```

###### subtract (Float)

Subtracts a number.

<!-- skip -->
```typescript
function (number: Float) subtract(value: Float): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import OverflowError
from vex import Result

variable balance: Float = 100.0

// Result.Ok(75.5)
variable after_payment: Result<Float, OverflowError> = balance.subtract(value = 24.5)
```

###### multiply (Float)

Multiplies by a number.

<!-- skip -->
```typescript
function (number: Float) multiply(value: Float): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import OverflowError
from vex import Result

variable price: Float = 20.0

// Result.Ok(24.0)
variable with_tax: Result<Float, OverflowError> = price.multiply(value = 1.2)
```

###### divide (Float)

Divides by a number. It fails with a `DivisionError`, which is either a `DivisionByZeroError` or an `OverflowError`.

<!-- skip -->
```typescript
function (number: Float) divide(value: Float): Result<Float, DivisionError>
```

```typescript
from vex import DivisionError
from vex import Float
from vex import Result

variable bill: Float = 90.0

// Result.Ok(30.0)
variable share: Result<Float, DivisionError> = bill.divide(value = 3.0)
```

###### equals (Float)

Gives `Boolean.True` when both numbers are the same.

<!-- skip -->
```typescript
function (number: Float) equals(value: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable temperature: Float = 0.0

// Boolean.True
variable is_freezing_point: Boolean = temperature.equals(value = 0.0)
```

###### is_less_than (Float)

Gives `Boolean.True` when the number is smaller than the other.

<!-- skip -->
```typescript
function (number: Float) is_less_than(value: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable grade: Float = 9.5

// Boolean.True
variable failed: Boolean = grade.is_less_than(value = 10.0)
```

###### is_greater_than (Float)

Gives `Boolean.True` when the number is larger than the other.

<!-- skip -->
```typescript
function (number: Float) is_greater_than(value: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable temperature: Float = 38.5

// Boolean.True
variable has_fever: Boolean = temperature.is_greater_than(value = 38.0)
```

###### is_between (Float)

Gives `Boolean.True` when the number is between the minimum and the maximum, both included.

<!-- skip -->
```typescript
function (number: Float) is_between(minimum: Float, maximum: Float): Boolean
```

```typescript
from vex import Boolean
from vex import Float

variable latitude: Float = 48.85

// Boolean.True
variable is_valid: Boolean = latitude.is_between(minimum = -90.0, maximum = 90.0)
```

###### round (Float)

Gives the nearest Integer. Halves go away from zero: `2.5` gives `3`, and `-2.5` gives `-3`. A Float too large for an Integer is an `OverflowError`.

<!-- skip -->
```typescript
function (number: Float) round(): Result<Integer, OverflowError>
```

```typescript
from vex import Float
from vex import Integer
from vex import OverflowError
from vex import Result

variable grade: Float = 17.79

// Result.Ok(18)
variable rounded: Result<Integer, OverflowError> = grade.round()
```

###### floor (Float)

Gives the nearest Integer below, or equal.

<!-- skip -->
```typescript
function (number: Float) floor(): Result<Integer, OverflowError>
```

```typescript
from vex import Float
from vex import Integer
from vex import OverflowError
from vex import Result

variable age: Float = 17.9

// Result.Ok(17)
variable full_years: Result<Integer, OverflowError> = age.floor()
```

###### ceil (Float)

Gives the nearest Integer above, or equal.

<!-- skip -->
```typescript
function (number: Float) ceil(): Result<Integer, OverflowError>
```

```typescript
from vex import Float
from vex import Integer
from vex import OverflowError
from vex import Result

variable boxes_needed: Float = 4.2

// Result.Ok(5)
variable boxes: Result<Integer, OverflowError> = boxes_needed.ceil()
```

###### to_string (Float)

Gives the number as a text.

<!-- skip -->
```typescript
function (number: Float) to_string(): String
```

```typescript
from vex import Float
from vex import String

variable price: Float = 9.5

// "9.5"
variable text: String = price.to_string()
```

#### String

A String is a piece of text, written between double quotes. Inside it, `${...}` inserts a variable, or one of its fields.

```typescript
from vex import String

variable first_name: String = "Ada"
variable greeting: String = "Hello ${first_name}"
```

> [!WARNING]
> Only `String`, `Integer` and `Float` values can go inside `${...}` for now. For a Boolean, a union or your own type, build the text first, for example with [match](#match).

##### String functions

- [length (String)](#length-string)
- [is_empty (String)](#is_empty-string)
- [equals (String)](#equals-string)
- [contains (String)](#contains-string)
- [starts_with (String)](#starts_with-string)
- [ends_with (String)](#ends_with-string)
- [split (String)](#split-string)
- [to_integer (String)](#to_integer-string)
- [to_float (String)](#to_float-string)

###### length (String)

Gives the number of characters, not bytes: `"été"` has a length of `3`.

<!-- skip -->
```typescript
function (text: String) length(): Integer
```

```typescript
from vex import Integer
from vex import String

variable city: String = "Orléans"

// 7
variable letters: Integer = city.length()
```

###### is_empty (String)

Gives `Boolean.True` when the text has no characters.

<!-- skip -->
```typescript
function (text: String) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable comment: String = ""

// Boolean.True
variable no_comment: Boolean = comment.is_empty()
```

###### equals (String)

Gives `Boolean.True` when both texts are the same, character for character.

<!-- skip -->
```typescript
function (text: String) equals(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable answer: String = "yes"

// Boolean.True
variable agreed: Boolean = answer.equals(value = "yes")
```

###### contains (String)

Gives `Boolean.True` when the other text appears in this one.

<!-- skip -->
```typescript
function (text: String) contains(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable email: String = "ada@example.com"

// Boolean.True
variable has_at_sign: Boolean = email.contains(value = "@")
```

###### starts_with (String)

Gives `Boolean.True` when the text begins with the other one.

<!-- skip -->
```typescript
function (text: String) starts_with(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable url: String = "https://example.com"

// Boolean.True
variable is_secure: Boolean = url.starts_with(value = "https://")
```

###### ends_with (String)

Gives `Boolean.True` when the text ends with the other one.

<!-- skip -->
```typescript
function (text: String) ends_with(value: String): Boolean
```

```typescript
from vex import Boolean
from vex import String

variable file_name: String = "invoice.pdf"

// Boolean.True
variable is_pdf: Boolean = file_name.ends_with(value = ".pdf")
```

###### split (String)

Cuts the text at each separator, and gives the pieces. An empty separator gives each character.

<!-- skip -->
```typescript
function (text: String) split(separator: String): List<String>
```

```typescript
from vex import List
from vex import String

variable tags: String = "vex,compiler,ocaml"

// ["vex", "compiler", "ocaml"]
variable each_tag: List<String> = tags.split(separator = ",")
```

###### to_integer (String)

Reads a whole number. The text must be written like an Integer in Vex, like `"-12"`, without spaces or a `+`. Otherwise, or when the number is too large, the result is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_integer(): Result<Integer, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

variable typed: String = "42"

// Result.Ok(42)
variable age: Result<Integer, ConversionError> = typed.to_integer()
```

###### to_float (String)

Reads a number with or without decimals, like `"2.5"` or `"3"`. Otherwise, the result is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_float(): Result<Float, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Float
from vex import Result
from vex import String

variable typed: String = "19.99"

// Result.Ok(19.99)
variable price: Result<Float, ConversionError> = typed.to_float()
```

#### List

A List holds several values of the same type, in order. Its type says what it holds: `List<String>` is a list of texts.

```typescript
from vex import List
from vex import String

variable languages: List<String> = ["rust", "go", "javascript"]
```

A list never changes: `append` gives a new list. Functions like `filter` and `map` take a [function](#functions), which they call on each item.

##### List functions

- [length (List)](#length-list)
- [is_empty (List)](#is_empty-list)
- [get (List)](#get-list)
- [first (List)](#first-list)
- [last (List)](#last-list)
- [find (List)](#find-list)
- [append (List)](#append-list)
- [map (List)](#map-list)
- [filter (List)](#filter-list)
- [aggregate (List)](#aggregate-list)
- [sum (List)](#sum-list)
- [join (List)](#join-list)
- [equals (List)](#equals-list)

###### length (List)

Gives the number of items.

<!-- skip -->
```typescript
function (list: List<T>) length(): Integer
```

```typescript
from vex import Integer
from vex import List
from vex import String

variable guests: List<String> = ["Ada", "Grace", "Alan"]

// 3
variable count: Integer = guests.length()
```

###### is_empty (List)

Gives `Boolean.True` when the list has no items.

<!-- skip -->
```typescript
function (list: List<T>) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import List
from vex import String

variable cart: List<String> = []

// Boolean.True
variable nothing_to_pay: Boolean = cart.is_empty()
```

###### get (List)

Gives the item at a position, counting from `0`. Since there may be no item there, it gives a [Maybe](#maybe).

<!-- skip -->
```typescript
function (list: List<T>) get(index: Integer): Maybe<T>
```

```typescript
from vex import List
from vex import Maybe
from vex import String

variable podium: List<String> = ["Ada", "Grace", "Alan"]

// Maybe.Some("Grace")
variable second: Maybe<String> = podium.get(index = 1)
```

###### first (List)

Gives the first item, if there is one.

<!-- skip -->
```typescript
function (list: List<T>) first(): Maybe<T>
```

```typescript
from vex import List
from vex import Maybe
from vex import String

variable queue: List<String> = ["Ada", "Grace"]

// Maybe.Some("Ada")
variable next: Maybe<String> = queue.first()
```

###### last (List)

Gives the last item, if there is one.

<!-- skip -->
```typescript
function (list: List<T>) last(): Maybe<T>
```

```typescript
from vex import List
from vex import Maybe
from vex import String

variable queue: List<String> = ["Ada", "Grace"]

// Maybe.Some("Grace")
variable latest: Maybe<String> = queue.last()
```

###### find (List)

Gives the first item for which the function gives `Boolean.True`, if there is one.

<!-- skip -->
```typescript
function (list: List<T>) find(with: function (item: T): Boolean): Maybe<T>
```

```typescript
from vex import Boolean
from vex import Integer
from vex import List
from vex import Maybe

variable scores: List<Integer> = [8, 14, 19]

// Maybe.Some(14)
variable first_pass: Maybe<Integer> = scores.find(with = function (score: Integer): Boolean {
  return score.is_greater_than(value = 10)
})
```

###### append (List)

Gives a new list, with one more item at the end.

<!-- skip -->
```typescript
function (list: List<T>) append(value: T): List<T>
```

```typescript
from vex import List
from vex import String

variable guests: List<String> = ["Ada", "Grace"]

// ["Ada", "Grace", "Alan"]
variable more_guests: List<String> = guests.append(value = "Alan")
```

###### map (List)

Gives a new list, made of what the function gives for each item.

<!-- skip -->
```typescript
function (list: List<T>) map(with: function (item: T): U): List<U>
```

```typescript
from vex import Integer
from vex import List
from vex import String

variable names: List<String> = ["Ada", "Grace"]

// [3, 5]
variable lengths: List<Integer> = names.map(with = function (name: String): Integer {
  return name.length()
})
```

###### filter (List)

Gives a new list, with only the items for which the function gives `Boolean.True`.

<!-- skip -->
```typescript
function (list: List<T>) filter(with: function (item: T): Boolean): List<T>
```

```typescript
from vex import Boolean
from vex import Integer
from vex import List

variable scores: List<Integer> = [12, 18, 9]

// [12, 18]
variable passed: List<Integer> = scores.filter(with = function (score: Integer): Boolean {
  return score.is_greater_than(value = 10)
})
```

###### aggregate (List)

Combines the items into one value. It starts from `start`, then calls the function with each item and the total so far, to get the next total.

<!-- skip -->
```typescript
function (list: List<T>) aggregate(start: U, with: function (item: T, total: U): U): U
```

```typescript
from vex import Integer
from vex import List
from vex import Result
from vex import String

variable words: List<String> = ["a", "cup", "of", "tea"]

// 9
variable letters: Integer = words.aggregate(start = 0, with = function (word: String, total: Integer): Integer {
  return match total.add(value = word.length()) {
    Result.Ok(sum) -> sum
    Result.Error -> total
  }
})
```

When the function returns a Result, `aggregate` stops at the first error, and gives it back.

###### sum (List)

Adds up a `List<Integer>` or a `List<Float>`. The total can be too large, so it returns a Result.

<!-- skip -->
```typescript
function (list: List<Integer>) sum(): Result<Integer, OverflowError>
function (list: List<Float>) sum(): Result<Float, OverflowError>
```

```typescript
from vex import Float
from vex import List
from vex import OverflowError
from vex import Result

variable prices: List<Float> = [2.5, 4.75]

// Result.Ok(7.25)
variable total: Result<Float, OverflowError> = prices.sum()
```

###### join (List)

Joins a `List<String>` into one text, with the separator between each item.

<!-- skip -->
```typescript
function (list: List<String>) join(separator: String): String
```

```typescript
from vex import List
from vex import String

variable ingredients: List<String> = ["flour", "eggs", "milk"]

// "flour, eggs, milk"
variable text: String = ingredients.join(separator = ", ")
```

###### equals (List)

Gives `Boolean.True` when both lists hold the same items, in the same order.

<!-- skip -->
```typescript
function (list: List<T>) equals(value: List<T>): Boolean
```

```typescript
from vex import Boolean
from vex import Integer
from vex import List

variable drawn: List<Integer> = [4, 8, 15]
variable played: List<Integer> = [4, 8, 15]

// Boolean.True
variable won: Boolean = drawn.equals(value = played)
```

#### Maybe

A Maybe is a value that may be missing: either `Maybe.Some(value)` or `Maybe.None`. It replaces `null`, found in other languages: since the type says the value may be missing, you cannot forget to check.

The usual way to read it is [match](#match).

```typescript
from vex import List
from vex import Maybe
from vex import String

variable names: List<String> = ["Ada", "Grace"]

variable third_name: String = match names.get(index = 2) {
  Maybe.Some(name) -> name
  Maybe.None -> "nobody"
}
```

##### Maybe functions

- [value_or (Maybe)](#value_or-maybe)
- [or_error (Maybe)](#or_error-maybe)
- [equals (Maybe)](#equals-maybe)

###### value_or (Maybe)

Gives the value, or the default when there is none.

<!-- skip -->
```typescript
function (maybe: Maybe<T>) value_or(default: T): T
```

```typescript
from vex import List
from vex import String

variable names: List<String> = []

// "nobody"
variable shown: String = names.first().value_or(default = "nobody")
```

###### or_error (Maybe)

Turns it into a [Result](#result): the value, or the given error when there is none. Useful with [try](#passing-an-error-on-with-try).

<!-- skip -->
```typescript
function (maybe: Maybe<T>) or_error(error: E): Result<T, E>
```

```typescript
from vex import Error
from vex import List
from vex import Result
from vex import String

type NoGuestError implement Error {}

function (error: NoGuestError) message(): String {
  return "Nobody is invited."
}

variable guests: List<String> = []

// Result.Error(NoGuestError())
variable host: Result<String, NoGuestError> = guests.first().or_error(error = NoGuestError())
```

###### equals (Maybe)

Gives `Boolean.True` when both are `Maybe.None`, or both hold the same value.

<!-- skip -->
```typescript
function (maybe: Maybe<T>) equals(value: Maybe<T>): Boolean
```

```typescript
from vex import Boolean
from vex import List
from vex import String

variable today: List<String> = ["Ada", "Grace"]
variable yesterday: List<String> = ["Ada"]

// Boolean.True
variable same_first: Boolean = today.first().equals(value = yesterday.first())
```

#### Result

A Result is the outcome of something that can fail: either `Result.Ok(value)`, or `Result.Error(error)`. `Result<Integer, ConversionError>` is an Integer, or a `ConversionError`.

A Result has no functions: you read it with [match](#match), or pass its error on with [try](#passing-an-error-on-with-try).

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

variable typed: Result<Integer, ConversionError> = "12".to_integer()

variable message: String = match typed {
  Result.Ok(number) -> "You typed ${number}."
  Result.Error(error) -> error.message()
}
```

See [Errors](#errors) for everything about failing and handling failures.

#### Nothing

`Nothing` is the type of "no value". A function that does something, but gives nothing back, returns `Result<Nothing, ...>`, and succeeds with a plain `Result.Ok`.

### Functions

A function gives a name to a piece of work. In Vex, every function belongs to a type: the value it works on, called its receiver, comes first, in parentheses. Then come the function's name, its parameters with their types, and the type it gives back. `return` gives the value.

```typescript
from vex import String

type Customer {
  name: String
}

function (customer: Customer) greeting(): String {
  return "Hello ${customer.name}"
}

variable ada: Customer = Customer(name = "Ada")
variable text: String = ada.greeting()
```

Every argument is named, so they can be written in any order. Function names are written in `snake_case`.

For now, `new` is the only function declared on a type itself rather than on its values: see [Checking values with new](#checking-values-with-new). Other functions on the type itself, and your own functions on built-in types like Integer, are planned: see the [Roadmap](#roadmap).

#### Choosing the type of a function

Before writing a function, find the concept it works on, and give it a type with the fields it needs. A function that prints a receipt belongs to a `Receipt`, and a function that checks an order belongs to an `Order`.

Two habits defeat this, so avoid them:

- **Catch-all types**, like `type Utils {}` or `type Helpers {}`, that only exist to hold unrelated functions. Each function belongs with the concept it works on.
- **Super types**, like an `App` or a `Manager` holding every value of the program. A type with many unrelated fields holds several concepts: split it, one type per concept.

#### Functions without a name

A function without a name can be given to another function, like to the functions of a [List](#list). It can use the values around it.

```typescript
from vex import Float
from vex import List
from vex import Result

variable prices: List<Float> = [9.5, 12.0]
variable discount: Float = 0.9

variable discounted: List<Float> = prices.map(with = function (price: Float): Float {
  return match price.multiply(value = discount) {
    Result.Ok(total) -> total
    Result.Error -> price
  }
})
```

### Async functions

Some work takes time, like writing to the output. Such functions are `async`, and their result must be awaited with `await`: the compiler refuses a call that is never awaited, since it would never run.

A function that awaits must itself be `async`.

```typescript
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

type Customer {
  name: String
}

async function (customer: Customer) greet(): Result<Nothing, OutputError> {
  try await Output.log(message = "Hello ${customer.name}")
  return Result.Ok
}

variable ada: Customer = Customer(name = "Ada")
variable greeted: Result<Nothing, OutputError> = await ada.greet()
```

### Errors

In Vex, a function that can fail says so: it returns a [Result](#result). There are no exceptions that jump out of nowhere.

- [Handling an error](#handling-an-error)
- [Passing an error on with try](#passing-an-error-on-with-try)
- [Your own errors](#your-own-errors)
- [Unions of errors](#unions-of-errors)
- [Built-in errors](#built-in-errors)

#### Handling an error

A Result must be handled: the compiler refuses a program that ignores one. The usual way is [match](#match).

```typescript
from vex import Integer
from vex import Result

variable year: Integer = 2026

variable next_year: Integer = match year.add(value = 1) {
  Result.Ok(next) -> next
  Result.Error -> year
}
```

#### Passing an error on with try

Inside a function that returns a Result, `try` takes the value out of a Result, or, on an error, stops the function and returns the error to its caller.

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result

type Invoice {
  price: Integer
  tax: Integer
}

function (invoice: Invoice) total(): Result<Integer, OverflowError> {
  variable sum: Integer = try invoice.price.add(value = invoice.tax)
  return Result.Ok(sum)
}
```

#### Your own errors

An error is a type that fulfills the `Error` [contract](#contracts): it has a `message()` function that describes the problem to a human.

```typescript
from vex import Error
from vex import String

type OutOfStockError implement Error {
  product: String
}

function (error: OutOfStockError) message(): String {
  return "${error.product} is out of stock."
}
```

#### Unions of errors

A function that can fail in several ways returns a union of errors: the error types joined with `|`.

To react to each error, match it: name the errors you care about, then `Error` for every other one.

```typescript
from vex import Boolean
from vex import Error
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

type OutOfStockError implement Error {
  product: String
}

function (error: OutOfStockError) message(): String {
  return "${error.product} is out of stock."
}

union OrderError { OutOfStockError | OverflowError }

type Order {
  product: String
  quantity: Integer
}

// Gives what is left in stock once the order is taken.
function (order: Order) take_from(stock: Integer): Result<Integer, OrderError> {
  variable left: Integer = try stock.subtract(value = order.quantity)
  return match left.is_less_than(value = 0) {
    Boolean.True -> Result.Error(OutOfStockError(product = order.product))
    Boolean.False -> Result.Ok(left)
  }
}

variable tea: Order = Order(product = "tea", quantity = 3)

variable message: String = match tea.take_from(stock = 2) {
  Result.Ok(left) -> "${left} left."
  Result.Error(error) -> match error {
    OutOfStockError(out_of_stock) -> out_of_stock.message()
    Error -> "Something went wrong."
  }
}
```

`Error` is also a type: `Result<Nothing, Error>` can fail with any error.

#### Built-in errors

| Error | When |
|---|---|
| `OverflowError` | A number is too large for its type. |
| `DivisionByZeroError` | A number is divided by zero. |
| `DivisionError` | Either of the two above, from `divide`. |
| `ConversionError` | A text is not a number, or the number does not fit. |
| `AssertionError` | A [test](#tests) assertion fails. |
| `OutputError` | Writing to the output fails: `DiskFullError`, `BrokenPipeError`, `PermissionDeniedError`, and other errors of the system. |

Every error has a `message()`.

### Your own types

A type gives a name to a concept of your program, made of fields. Its name is written in `PascalCase`: capitalized words joined together.

```typescript
from vex import Float
from vex import String

type Book {
  title: String
  price: Float
}

variable dune: Book = Book(title = "Dune", price = 9.5)
variable title: String = dune.title
```

#### Functions of a type

Every function belongs to a type, and goes next to it: the value it is called on comes first, in parentheses. See [Functions](#functions).

```typescript
from vex import Float
from vex import String

type Book {
  title: String
  price: Float
}

function (book: Book) label(): String {
  return "${book.title} (${book.price} €)"
}

variable dune: Book = Book(title = "Dune", price = 9.5)
variable text: String = dune.label()
```

#### Checking values with new

Some values make no sense, like a longitude of 200 degrees. A type can refuse them with a `new` function: every `Longitude(...)` then goes through it, and gets a Result.

When every argument is written in the code, the compiler runs `new` itself: a wrong value does not compile, and a good one gives the value directly, without a Result.

```typescript
from vex import Boolean
from vex import Error
from vex import Float
from vex import Result
from vex import String

type Longitude {
  value: Float
}

type OutOfBoundError implement Error {
  value: Float
}

function (error: OutOfBoundError) message(): String {
  return "A longitude is between -180 and 180, not ${error.value}."
}

function Longitude.new(value: Float): Result<Longitude, OutOfBoundError> {
  return match value.is_between(minimum = -180.0, maximum = 180.0) {
    Boolean.True -> Result.Ok(Longitude { value = value })
    Boolean.False -> Result.Error(OutOfBoundError(value = value))
  }
}

// Checked while compiling: Longitude(value = 200.0) would not compile.
variable paris: Longitude = Longitude(value = 2.35)

// Known only when the program runs: the result can be an error.
variable typed: Float = 2.35
variable checked: Result<Longitude, OutOfBoundError> = Longitude(value = typed)
```

Inside `new`, the value is built with its fields, written with braces: `Longitude { value = value }`. Only the file of the type can do this, so no one else can skip the check.

### Unions

A union is a value that is one of a few possibilities, called variants. Each variant is written on its own line.

```typescript
from vex import String

union InvoiceStatus {
  Pending
  Sent
  Paid
  Canceled
}

variable status: InvoiceStatus = InvoiceStatus.Sent

variable message: String = match status {
  InvoiceStatus.Pending -> "Invoice not sent yet."
  InvoiceStatus.Sent -> "Invoice sent."
  InvoiceStatus.Paid -> "Invoice paid."
  InvoiceStatus.Canceled -> "Invoice canceled."
}
```

A variant can hold values, each with its type. When you match it, you give it a name, to reach its values.

```typescript
from vex import String

union DatabaseDriver {
  MySql(host: String, user: String, password: String)
  Sqlite(path: String)
}

variable driver: DatabaseDriver = DatabaseDriver.Sqlite(path = "database.sqlite")

variable message: String = match driver {
  DatabaseDriver.MySql(mysql) -> "MySQL on ${mysql.host}"
  DatabaseDriver.Sqlite(sqlite) -> "SQLite in ${sqlite.path}"
}
```

Like a type, a union can have functions.

```typescript
from vex import Boolean

union InvoiceStatus {
  Pending
  Sent
  Paid
  Canceled
}

function (status: InvoiceStatus) is_open(): Boolean {
  return match status {
    InvoiceStatus.Pending -> Boolean.True
    InvoiceStatus.Sent -> Boolean.True
    InvoiceStatus.Paid -> Boolean.False
    InvoiceStatus.Canceled -> Boolean.False
  }
}
```

The built-in `Boolean`, `Maybe` and `Result` work the same way.

Errors are grouped differently, by joining existing error types with `|`: see [Unions of errors](#unions-of-errors).

### Contracts

A contract is a promise that a type has certain functions, so different types can be used the same way.

For now, Vex has one contract: `Error`. A type that writes `implement Error` must have a `message()` function, and it can then be used as an error anywhere.

```typescript
from vex import Error
from vex import String

type PaymentRefusedError implement Error {
  reason: String
}

function (error: PaymentRefusedError) message(): String {
  return "The payment was refused: ${error.reason}."
}
```

Declaring your own contracts is planned: see the [Roadmap](#roadmap).

### match

`match` is how a Vex program makes choices: Vex has no `if`. It checks a value against each possibility, and gives the value of the arm that fits.

A match must cover every possibility, so adding a variant to a union shows you every place to update. It works with Booleans, unions, `Maybe`, `Result` and errors.

```typescript
from vex import Boolean
from vex import Integer
from vex import String

variable age: Integer = 34

variable label: String = match age.is_greater_than(value = 17) {
  Boolean.True -> "adult"
  Boolean.False -> "minor"
}
```

When an arm needs several steps, write them between braces, and give the arm its value with `yield`.

```typescript
from vex import Boolean
from vex import Integer
from vex import String

variable price: Integer = 120

variable shipping: String = match price.is_greater_than(value = 100) {
  Boolean.True -> {
    variable saved: Integer = 5
    yield "Free shipping: you save ${saved} €."
  }
  Boolean.False -> "Shipping costs 5 €."
}
```

### Equality

`equals(value =)` compares two values of the same type. It works on numbers, texts, Booleans, lists, `Maybe`, your own types and unions, and compares everything inside them.

```typescript
from vex import Boolean
from vex import Float

type Point {
  x: Float
  y: Float
}

variable a: Point = Point(x = 1.0, y = 2.0)
variable b: Point = Point(y = 2.0, x = 1.0)
variable same: Boolean = a.equals(value = b)
```

Errors cannot be compared, and so cannot the types that hold them.

### Projects and imports

A larger program is split into files: the program, and its modules. Each module holds one thing, a type or a union, with its functions, and is named after it.

<!-- skip -->
```text
places/
├── main.vex                    the program
├── Place.vex                   a type, with its functions
├── PlaceError.vex              a union
└── geography/
    ├── Longitude.vex           a type, with its functions
    ├── Longitude_test.vex      its tests
    └── OutOfBoundError.vex     an error
```

The project's folder is the one holding the program, here `places/`: its name does not matter. Every other file of the project starts with `module app`. A folder is a part of the module, so `geography/Longitude.vex` starts with `module app.geography`.

<!-- skip -->
```typescript
// geography/OutOfBoundError.vex
module app.geography

from vex import Error
from vex import Float
from vex import String

type OutOfBoundError implement Error {
  value: Float
}

function (error: OutOfBoundError) message(): String {
  return "Longitude must be between -180 and 180 (${error.value} provided)."
}
```

Another file imports it by its name. The program, too, says `module app` when it imports from the project.

<!-- skip -->
```typescript
// PlaceError.vex
module app

from vex import OutputError

from app.geography import OutOfBoundError

union PlaceError { OutOfBoundError | OutputError }
```

The compiler refuses an import that is never used, so the top of a file is always the exact list of what it depends on.

### Tests

Tests live next to the code they check, in a file ending with `_test.vex`, like `Longitude_test.vex`. A test file is a program that lists tests with `Test(name =, run =)`, and runs them with `Test.run(tests =)`.

Inside a test, `Assert` checks values: `Assert.true(value =)`, `Assert.false(value =)`, `Assert.equal(actual =, expected =)` and `Assert.fail(message =)`.

<!-- skip -->
```typescript
// geography/Longitude_test.vex
platform console
module app.geography

from vex import Assert
from vex import Error
from vex import Nothing
from vex import Result
from vex import Test
from app.geography import Longitude

return await Test.run(tests = [
  Test(name = "keeps a valid longitude", run = function (): Result<Nothing, Error> {
    variable paris: Longitude = Longitude(value = 2.3522)
    try Assert.equal(actual = paris.value, expected = 2.3522)
    return Result.Ok
  }),
  Test(name = "is east of Greenwich", run = function (): Result<Nothing, Error> {
    variable paris: Longitude = Longitude(value = 2.3522)
    try Assert.true(value = paris.is_east())
    return Result.Ok
  })
])
```

Running the compiled test file prints each result, and exits with `0` when every test passed, `1` otherwise.

```text
✓ keeps a valid longitude
✓ is east of Greenwich
2 passed, 0 failed
```

### Examples

#### A shopping receipt

Prints the items of a basket and their total. Adding prices can overflow, and printing can fail, so the program handles both.

```typescript
platform console

from vex import Float
from vex import List
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import OverflowError
from vex import Result
from vex import String

type Item {
  name: String
  price: Float
}

type Receipt {
  items: List<Item>
}

union ReceiptError { OutputError | OverflowError }

async function (receipt: Receipt) print(): Result<Nothing, ReceiptError> {
  variable names: String = receipt.items.map(with = function (item: Item): String {
    return item.name
  }).join(separator = ", ")
  variable prices: List<Float> = receipt.items.map(with = function (item: Item): Float {
    return item.price
  })
  variable total: Float = try prices.sum()
  try await Output.log(message = "${names}: ${total} €")
  return Result.Ok
}

variable receipt: Receipt = Receipt(items = [
  Item(name = "bread", price = 2.5),
  Item(name = "tea", price = 4.75)
])

return match await receipt.print() {
  Result.Ok -> 0
  Result.Error -> 1
}
```

```text
bread, tea: 7.25 €
```

#### Reading a number

Reads a quantity typed as text, and explains the problem when it is not a number.

```typescript
platform console

from vex import Output
from vex import Result
from vex import String

variable typed: String = "12"

variable message: String = match typed.to_integer() {
  Result.Ok(quantity) -> "You ordered ${quantity} items."
  Result.Error(error) -> error.message()
}

return match await Output.log(message = message) {
  Result.Ok -> 0
  Result.Error -> 1
}
```

## Roadmap

Where Vex is going, version by version. Nothing here is frozen: items can move as the design evolves.

- **0.1** (today)
  - Everything in this documentation: types, unions, errors, `match`, lists, `Maybe`, projects with modules, and tests.
  - Values written in the code are checked while compiling.
- **0.2**
  - **Side effects as capabilities.** A function that writes to the console, reads files or calls the network receives that power as a parameter, like `files: Files`. What a function can do is visible in its signature, tests can pass a fake instead, and a capability can be narrowed before you give it away, like `files.only(folder = "./invoices")`. `Output.log` changes accordingly.
  - **Your own contracts**, like a `Logger` contract implemented by a `FileLogger` and a `SentryLogger`. Capabilities and their fakes rely on them.
  - **Functions stored in variables**.
  - **Functions on built-in types**, in a file named after the type, like `Integer.vex`.
  - **Functions on the type itself**, like `Receipt.from_text(text =)`, next to `new`.
  - **A `Rune` type**, for single characters.
  - **Any value in a text**: `${...}` accepts Booleans, and any type that has a `to_string()` function.
- **0.3**
  - **Files, HTTP and JSON**, built on capabilities: reading and writing files, `Request.get(url =)`, `response.json<Book>()`.
  - **Your own generic types**, like a `Page<T>`.
  - **`Map<K, V>` and `Set<T>`**: values found by a key, and values without duplicates.
  - **`Decimal`**: exact numbers for money, where `0.1` plus `0.2` is exactly `0.3`.
  - **`Bytes`**: raw data, for files and HTTP bodies.
  - **`Random`**: secure random numbers by default, given as a `random` capability so tests can fix them: `random.integer(minimum =, maximum =)`, `random.pick(list =)`, `random.bytes(length =)`.
- **0.4**
  - **Dates and times**: `Date`, `Time`, `Instant` and `Duration`, with the current time given by a `clock` capability, so tests can fix it.
- **1.0**
  - **The `vex` command**: `vex run`, `vex build --os linux`, and a standard project layout.
  - **A language server**, for every editor: errors as you type, the type of a value on hover, going to a definition, and completion.
  - **Breaking change detection**: a command that compares the public types and functions between two commits, and says whether the new version breaks the code using it.
  - **A garbage collector**, to free memory while a program runs.
  - **Parallelism**, safe since values never change.
- **2.0**
  - **The `javascript` platform**: compiling Vex to JavaScript, to run in browsers and on Node.js, with capabilities suited to the browser, like the page and network requests.
