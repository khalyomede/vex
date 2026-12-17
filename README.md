# Vex

The programming language for humans who like to sleep at night.

## Summary

- [About](#about)
- [Installation](#installation)
- [Documentation](#documentation)
- [Follow us](#follow-us)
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

[Back to About](#about)

### What Vex is for

Vex is well suited for programs like:

- Web APIs and server-side rendered web apps
- Command line tools
- Scheduled tasks and queue workers

[Back to About](#about)

### Key ideas

- **Safety**: No `null`/`nil`, no unexpected throwed exceptions, no `undefined`, no `Any`, no `panic()`, no `mut`
- **Immutability**: a value never changes. To change something, build a new value from the old one.
- **Explicit errors**: a function that can fail returns a `Result`, and the compiler refuses a program that ignores it.
- **Readability**: arguments are always named, and there are no symbols for operations: you write `price.add(value = tax)`, not `price + tax`.
- **Checked early**: values written in the code are checked while compiling. An impossible value is a compile error, not a crash in production.
- **No memory management**: you never allocate or free memory yourself.
- **Safe parallelism** (planned): since values never change, parallel code will not be able to corrupt shared memory.

Vex favors safety and clarity over raw speed. Programs compile to native code, through C.

[Back to About](#about)

[Back to summary](#summary)

## Installation

To try Vex without installing anything, open the [playground](https://khalyomede.github.io/vex/playground/): write a program in your browser, and the compiler checks it as you type. Running programs in the playground comes next.

Vex is not packaged yet. Its compiler, `vexc`, is written in OCaml, and the easiest way to try it is with Docker, from this folder:

```bash
docker compose build
docker compose run --rm ocaml examples/main.vex
docker compose run --rm --entrypoint ./examples/main ocaml
```

The first command builds the compiler, the second compiles [examples/main.vex](examples/main.vex) into an `examples/main` program, and the third runs it.

### Working on the compiler

The compiler is a single OCaml file, [src/vexc.ml](src/vexc.ml). Its tests live in [tests](tests):

- `tests/programs`: programs in one file, like `recursion_ok.vex`.
- `tests/projects`: programs split into modules, one folder each.
- `tests/examples`: the results of the programs in [examples](examples), and of the [places](examples/places) project.

Next to each test, a `.expected` file holds what must happen: the compiler's message when the program must not compile, or what the program prints, followed by its exit code. To run every test, or only those whose name contains a word:

```bash
docker compose run --rm --entrypoint sh ocaml tests/run.sh
docker compose run --rm --entrypoint sh ocaml tests/run.sh maybe
```

The tests build the compiler from `src/vexc.ml` themselves, so they never run an outdated one. After changing a message or a behavior on purpose, rewrite the `.expected` files, then review the changes with `git diff`:

```bash
docker compose run --rm --entrypoint sh ocaml tests/run.sh --update
```

[Back to Installation](#installation)

### The playground

The playground is a static page in [docs/playground](docs/playground), published by GitHub Pages. It runs the real compiler: [js_of_ocaml](https://ocsigen.org/js_of_ocaml/) turns `src/vexc.ml` into JavaScript, and [src/playground.ml](src/playground.ml) gives the page a `vexCheck(code)` function. After changing the compiler, rebuild `docs/playground/vexc.js`:

```bash
docker compose run --rm playground
```

The examples in its menu come from the `.vex` files in [examples](examples), plus [docs/playground/examples/mistake.vex](docs/playground/examples/mistake.vex). After changing one, rewrite `docs/playground/examples.js`:

```bash
sh docs/playground/examples.sh
```

To try the page on your computer, serve `docs` like GitHub Pages does, then open <http://localhost:8417/playground/>:

```bash
docker compose up docs
```

[Back to Installation](#installation)

### Editor support

Vex has syntax highlighting for Visual Studio Code, in [editors/vscode](editors/vscode). To try it, copy that folder into your extensions folder, and restart VS Code:

```bash
cp -r editors/vscode ~/.vscode/extensions/vex
```

[Back to Installation](#installation)

[Back to summary](#summary)

## Documentation

- [Hello world](#hello-world)
- [Commands](#commands)
- [Platforms](#platforms)
- [Comments](#comments)
- [Variables](#variables)
- [Types](#types)
- [Functions](#functions)
- [Conditions](#conditions)
- [Repeating](#repeating)
- [Enumerables](#enumerables)
- [Unions](#unions)
- [Contracts](#contracts)
- [Generics](#generics)
- [Error handling](#error-handling)
- [Modules and imports](#modules-and-imports)
- [Testing](#testing)
- [Examples](#examples)
- [API](#api)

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

[Back to Documentation](#documentation)

### Commands

Today, the compiler is a single command: `vexc` turns a `.vex` file into a program you can run.

```bash
vexc main.vex
./main
```

It also leaves the generated C code next to it, in `main.c`.

`vexc --todos main.vex` lists the [todos](#todos) left in a program, and `vexc --todos --fail main.vex` fails while any is left.

A `vex` command is planned, with `vex run main.vex` to try a program, and `vex build --os linux main.vex` to build it for a given system.

[Back to Documentation](#documentation)

### Platforms

Every program starts by saying where it runs, with its platform. The platform decides what the program can use: a console program can print to the output with `Output`, and gives an exit code when it ends.

- `platform console` starts a **program**: a file you compile and run. It ends with `return` and an exit code between `0` and `255`, where `0` means success.
- `module app` starts a **module** instead: a file that a program imports. See [Modules and imports](#modules-and-imports).

The smallest program does nothing, and succeeds.

```typescript
platform console

return 0
```

`console` is the only platform for now. Others, like a `javascript` platform to run in browsers, are on the [Roadmap](#roadmap).

[Back to Documentation](#documentation)

### Comments

Comments explain your code to other humans. A comment starts with `//` and takes its own line.

```typescript
from vex import String

// The name printed on the invoice.
variable customer: String = "Ada"
```

#### Todos

A comment starting with `@todo` notes something left to do. The program still compiles, and `vexc --todos` lists every todo of the program and of the files it imports:

```typescript
from vex import Decimal

// @todo Read the rate from the configuration.
variable rate: Decimal = Decimal(value = 0.20)
```

<!-- skip -->
```
$ vexc --todos main.vex
main.vex:3        Read the rate from the configuration.
src/Order.vex:12  Handle refunds once the payment provider supports them.
2 todos left.
```

With `--fail`, it exits with 1 while any todo is left, to stop a release or a CI pipeline: `vexc --todos --fail main.vex`.

A todo is always written `// @todo` followed by what is left to do. A comment that looks like one, such as `// TODO handle refunds`, `// @todo: handle refunds` or `// FIXME`, does not compile, so that no todo is ever missed.

[Back to Documentation](#documentation)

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

[Back to Documentation](#documentation)

### Types

Every value has a type, and the compiler checks that each value is used as its type allows.

- [Built-in types](#built-in-types)
- [Custom types](#custom-types)
- [Functions in fields](#functions-in-fields)
- [Check at instantiation (new)](#check-at-instantiation-new)
- [Equality](#equality)

#### Built-in types

Vex comes with these types. Like every type, they must be imported before you use them, with `from vex import ...`. Their functions are listed in the [API](#api).

| Type | What it holds | Example |
|---|---|---|
| [`Boolean`](#boolean) | `Boolean.True` or `Boolean.False`. | `Boolean.True` |
| [`Integer`](#integer) | A whole number, from -2⁶³ to 2⁶³ - 1 (about 9 billion billion). | `42` |
| [`Float`](#float) | A number with decimals, precise to about 15 digits, always written with a dot. | `2.0` |
| [`Decimal`](#decimal) | An exact number with decimals, for money: `0.1` plus `0.2` is exactly `0.3`. | `Decimal(value = 19.90)` |
| [`String`](#string) | A piece of text, between double quotes. | `"Ada"` |
| [`Symbol`](#symbol) | One character as people see it, like `é`, `😇` or `🇫🇷`. | `Symbol(value = "é")` |
| [`List`](#list) | Several values of the same type, in order. `List<String>` holds texts. | `["rust", "go"]` |
| [`Set`](#set) | Values without duplicates. `Set<String>` holds each tag once. | `Set<String>.empty().with(value = "new")` |
| [`Map`](#map) | Values found by a key. `Map<String, Decimal>` gives a price for each name. | `["apple": 2]` |
| [`Maybe`](#maybe) | A value that may be missing. See [Absent values](#absent-values-maybe). | `Maybe.None` |
| [`Result`](#result) | The outcome of something that can fail. See [Errors](#errors-result). | `Result.Ok(42)` |
| `Nothing` | No value: a function that gives nothing back returns `Result<Nothing, ...>`, and succeeds with a plain `Result.Ok`. | `Result.Ok` |

```typescript
from vex import Boolean
from vex import Decimal
from vex import Float
from vex import Integer
from vex import List
from vex import String

variable conditions_accepted: Boolean = Boolean.True
variable max_retries: Integer = 5
variable grade: Float = 17.79
variable price: Decimal = Decimal(value = 19.90)
variable first_name: String = "Ada"
variable languages: List<String> = ["rust", "go", "javascript"]
```

Inside a String, `${...}` inserts a variable, or one of its fields.

```typescript
from vex import String

variable first_name: String = "Ada"
variable greeting: String = "Hello ${first_name}"
```

Any value that has a `to_string()` function can go inside `${...}`. Every built-in has one: a Boolean reads `true` or `false`. Your own types, enumerables and contracts choose how they read by declaring theirs:

```typescript
from vex import Integer
from vex import String

type Money {
  cents: Integer
}

function (money: Money) to_string(): String {
  variable cents: Integer = money.cents
  return "${cents} cents"
}

variable price: Money = Money(cents = 250)

// "Price: 250 cents"
variable label: String = "Price: ${price}"
```

A type without `to_string()` cannot go inside `${...}`: the compiler shows the function to write.

[Back to Types](#types)

#### Custom types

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

A custom type has functions too, written next to it: see [Type functions](#type-functions).

[Back to Types](#types)

#### Functions in fields

A field can hold a function, to give each value its own behavior, like what a button does when clicked. Its type is written like an [anonymous function](#anonymous-functions), without the body: `function (clicks: Integer): Result<String, ConversionError>`.

The field is called like a function of the value, with named arguments: `save.on_click(clicks = 2)`.

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

type Button {
  label: String
  on_click: function (clicks: Integer): Result<String, ConversionError>
}

variable greeting: String = "Saved"

variable save: Button = Button(label = "Save", on_click = function (clicks: Integer): Result<String, ConversionError> {
  return Result.Ok("${greeting} after ${clicks} clicks")
})

// Result.Ok("Saved after 2 clicks")
variable clicked: Result<String, ConversionError> = save.on_click(clicks = 2)
```

- The function given must have the same parameters as the field, with the same names and types, in the same order, and the same return type. It can use the values around it, which it keeps for as long as the value lives.
- An async function is written `async function (message: String): Result<Nothing, OutputError>`, and calling it needs `await`, as for any [async function](#async-functions).
- The field is only called, never read: `variable handler = save.on_click` does not compile. A type cannot have a function with the same name as one of these fields.
- A value holding a function cannot be compared, with `equals` or `Assert.equal`: two functions cannot be told equal.
- A function type is only the type of a field, or of a [parameter](#function-parameters): variables, lists and returned values cannot hold one. To pass behavior around otherwise, use a [contract](#contracts).

[Back to Types](#types)

#### Check at instantiation (new)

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

[Back to Types](#types)

#### Equality

`equals(value =)` compares two values of the same type. It works on numbers, texts, Booleans, lists, `Maybe`, your own types and enumerables, and compares everything inside them.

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

[Back to Types](#types)

[Back to Documentation](#documentation)

### Functions

- [Type functions](#type-functions)
- [Async functions](#async-functions)
- [Anonymous functions](#anonymous-functions)
- [Function parameters](#function-parameters)

#### Type functions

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

A function can also belong to the type itself rather than to one of its values. It has no receiver: its name follows the type's, and it is called on the type's name. It suits the work that makes a value, like reading one from a text.

```typescript
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

type Receipt {
  total: Integer
}

function Receipt.from_text(text: String): Result<Receipt, ConversionError> {
  variable total: Integer = try text.to_integer()
  return Result.Ok(Receipt(total = total))
}

variable receipt: Result<Receipt, ConversionError> = Receipt.from_text(text = "42")
```

`new` is one of these functions, with a role of its own: it checks every value of the type, and is called as `Receipt(...)`. See [Check at instantiation](#check-at-instantiation-new).

`Integer`, `Float`, `Decimal`, `Symbol`, `String` and `Boolean` accept your own functions too, as long as their names are not already taken by a built-in function:

```typescript
from vex import Boolean
from vex import Integer
from vex import Result

function (number: Integer) is_even(): Boolean {
  return match number.remainder(value = 2) {
    Result.Ok(rest) -> rest.equals(value = 0)
    Result.Error -> Boolean.False
  }
}

variable count: Integer = 4

// Boolean.True
variable even: Boolean = count.is_even()
```

In a project, they go in a file named after the type: see [Modules and imports](#modules-and-imports).

##### Choosing the type of a function

Before writing a function, find the concept it works on, and give it a type with the fields it needs. A function that prints a receipt belongs to a `Receipt`, and a function that checks an order belongs to an `Order`.

Two habits defeat this, so avoid them:

- **Catch-all types**, like `type Utils {}` or `type Helpers {}`, that only exist to hold unrelated functions. Each function belongs with the concept it works on.
- **Super types**, like an `App` or a `Manager` holding every value of the program. A type with many unrelated fields holds several concepts: split it, one type per concept.

[Back to Type functions](#type-functions)

[Back to Functions](#functions)

#### Async functions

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

[Back to Functions](#functions)

#### Anonymous functions

An anonymous function, written without a name, can be given to another function, like to the functions of a [List](#list). It can use the values around it.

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

[Back to Functions](#functions)

#### Function parameters

A function of a type can take a function as a parameter, written like a [function in a field](#functions-in-fields). Inside, the parameter is called by its name, with named arguments.

```typescript
from vex import Boolean
from vex import ConversionError
from vex import Integer
from vex import Result
from vex import String

function (attempts: Integer) retry(action: function (attempt: Integer): Result<String, ConversionError>): Result<String, ConversionError> {
  return match action(attempt = attempts) {
    Result.Ok(text) -> Result.Ok(text)
    Result.Error(error) -> match attempts.is_greater_than(value = 1) {
      Boolean.True -> match attempts.subtract(value = 1) {
        Result.Ok(fewer) -> fewer.retry(action = action)
        Result.Error -> Result.Error(error)
      }
      Boolean.False -> Result.Error(error)
    }
  }
}

variable result: Result<String, ConversionError> = 3.retry(action = function (attempt: Integer): Result<String, ConversionError> {
  return Result.Ok("succeeded at ${attempt}")
})
```

- The function given must have the same parameters, with the same names and types, in the same order, and the same return type, as for a field.
- The parameter can be called, given along to another parameter or field of the same type, like `fewer.retry(action = action)`, and used inside an anonymous function.
- It cannot be read as a value: `variable copy = action` does not compile.
- A [contract](#contracts) can promise a function taking one: `run(task: function (step: Integer): String): String`.
- The receiver and the parameters of an anonymous function cannot be functions.

[Back to Functions](#functions)

[Back to Documentation](#documentation)

### Conditions

Vex has no `if`: a program makes choices with `match`. It checks a value against each possibility, and gives the value of the arm that fits. A Boolean is matched like any other value, and the match must cover both `Boolean.True` and `Boolean.False`.

A match must cover every possibility, so adding a variant to an enumerable shows you every place to update. It works with Booleans, enumerables, unions, `Maybe`, `Result` and errors.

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

#### Blocks: yield or return

When an arm needs several steps, write them between braces: this is a block. A block ends in one of two ways.

- `yield` gives the arm its value. Only the block ends: the match takes that value, and the code after the match goes on.
- `return` leaves the whole function, right away. The match gives no value, and the rest of the function never runs. At the top level of a program, `return` ends the program with its exit code.

| | `yield` | `return` |
|---|---|---|
| What ends | The block | The whole function, or the program |
| Where the value goes | To the match, so to the variable it fills | To the caller of the function |
| What runs next | The code after the match | Nothing more in this function |

Here, `yield` gives the price a text, and the program goes on.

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

Here, an adult gets a drink with `yield`, then the welcome message. A minor gets a polite refusal, and `return` leaves `welcome` at once, so the welcome message is never printed for them.

```typescript
from vex import Boolean
from vex import Integer
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import Result
from vex import String

type Guest {
  name: String
  age: Integer
}

async function (guest: Guest) welcome(): Result<Nothing, OutputError> {
  variable drink: String = match guest.age.is_greater_than(value = 17) {
    Boolean.True -> {
      try await Output.log(message = "Checking the ID of ${guest.name}: ok.")
      yield "a glass of wine"
    }
    Boolean.False -> {
      try await Output.log(message = "Sorry ${guest.name}, the bar is for adults.")
      return Result.Ok
    }
  }
  try await Output.log(message = "Welcome ${guest.name}, here is ${drink}.")
  return Result.Ok
}

variable ada: Guest = Guest(name = "Ada", age = 34)
variable sam: Guest = Guest(name = "Sam", age = 12)

variable first: Result<Nothing, OutputError> = await ada.welcome()
variable second: Result<Nothing, OutputError> = await sam.welcome()
```

It prints:

```text
Checking the ID of Ada: ok.
Welcome Ada, here is a glass of wine.
Sorry Sam, the bar is for adults.
```

The compiler checks three rules, so a block always says clearly how it ends:

- A block must end with `yield` or `return`.
- Nothing can come after them in the block, since it would never run.
- `yield` only ends a block of a match. To leave a function, use `return`.

[Back to Conditions](#conditions)

[Back to Documentation](#documentation)

### Repeating

Vex has no loop keyword. Since values never change, repeating is written in two ways.

To work on each item of a list, give a function to the list's functions, like `map`, `filter` or `aggregate`: see [List](#list).

```typescript
from vex import Boolean
from vex import Float
from vex import Integer
from vex import List

variable prices: List<Float> = [9.5, 12.0, 30.0]

variable cheap: List<Float> = prices.filter(with = function (price: Float): Boolean {
  return price.is_less_than(value = 20.0)
})
variable count: Integer = cheap.length()
```

For anything else, a function calls itself, each time with a value closer to the end.

```typescript
from vex import Boolean
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

type Rocket {
  name: String
}

// Gives "3, 2, 1, Apollo takes off!" for 3 seconds.
function (rocket: Rocket) countdown(seconds: Integer): Result<String, OverflowError> {
  variable text: String = match seconds.is_greater_than(value = 0) {
    Boolean.True -> {
      variable next: Integer = try seconds.subtract(value = 1)
      variable rest: String = try rocket.countdown(seconds = next)
      yield "${seconds}, ${rest}"
    }
    Boolean.False -> "${rocket.name} takes off!"
  }
  return Result.Ok(text)
}

variable apollo: Rocket = Rocket(name = "Apollo")
variable launch: Result<String, OverflowError> = apollo.countdown(seconds = 3)
```

Repeating without end, like a server waiting for requests, is still to design: see the [Roadmap](#roadmap).

[Back to Documentation](#documentation)

### Enumerables

An enumerable is a value that is one of a few possibilities, called variants, that it declares itself. Each variant is written on its own line.

```typescript
from vex import String

enumerable InvoiceStatus {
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

enumerable DatabaseDriver {
  MySql(host: String, user: String, password: String)
  Sqlite(path: String)
}

variable driver: DatabaseDriver = DatabaseDriver.Sqlite(path = "database.sqlite")

variable message: String = match driver {
  DatabaseDriver.MySql(mysql) -> "MySQL on ${mysql.host}"
  DatabaseDriver.Sqlite(sqlite) -> "SQLite in ${sqlite.path}"
}
```

Like a type, an enumerable can have functions.

```typescript
from vex import Boolean

enumerable InvoiceStatus {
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

[Back to Documentation](#documentation)

### Unions

A union joins types that already exist, with `|`: its value is a value of one of them. For now, these types are errors.

```typescript
from vex import ConversionError
from vex import OverflowError

union NumberError { ConversionError | OverflowError }
```

A `ConversionError` can then be given where a `NumberError` is expected, and a match names the types themselves: see [Custom errors](#custom-errors).

To declare new names, use an [enumerable](#enumerables). To join types you already have, use a union.

[Back to Documentation](#documentation)

### Contracts

A contract is a promise that a type has certain functions, so different types can be used the same way.

A contract lists its functions, one per line, written like a function without its receiver and its body:

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

contract Shape {
  name(): String
  area(): Result<Integer, OverflowError>
}
```

A type keeps the promise by writing `implement Shape` and declaring each of these functions, with the same parameters and the same result. If one is missing or different, the program does not compile, and the compiler shows the function to write.

```typescript
from vex import Integer
from vex import OverflowError
from vex import Result
from vex import String

contract Shape {
  name(): String
  area(): Result<Integer, OverflowError>
}

type Square implement Shape {
  side: Integer
}

function (square: Square) name(): String {
  return "square"
}

function (square: Square) area(): Result<Integer, OverflowError> {
  return square.side.multiply(value = square.side)
}

type Rectangle implement Shape {
  width: Integer
  height: Integer
}

function (rectangle: Rectangle) name(): String {
  return "rectangle"
}

function (rectangle: Rectangle) area(): Result<Integer, OverflowError> {
  return rectangle.width.multiply(value = rectangle.height)
}
```

A contract is then used like a type: a parameter, a field or a list of `Shape` accepts squares and rectangles alike. Calling `shape.area()` runs the function of the type the value really is.

```typescript
from vex import Integer
from vex import List
from vex import String

contract Shape {
  name(): String
}

type Square implement Shape {
  side: Integer
}

function (square: Square) name(): String {
  return "square"
}

type Circle implement Shape {
  radius: Integer
}

function (circle: Circle) name(): String {
  return "circle"
}

variable shapes: List<Shape> = [Square(side = 3), Circle(radius = 2)]

// "square and circle"
variable names: String = shapes.map(with = function (shape: Shape): String { return shape.name() }).join(separator = " and ")
```

The example [Printing shapes](#printing-shapes) prints the area of any shape.

A few rules:

- A function that waits is `async` in the contract, and in every type that implements it: `async log(message: String): Result<Nothing, OutputError>`.
- When a function of the contract can fail, a type may fail with fewer errors: a contract that promises `Result<Nothing, Error>` accepts a function that returns `Result<Nothing, OutputError>`.
- A contract only promises functions. A `Shape` has no fields, and two shapes cannot be compared with `equals`, since they can be of different types.
- A single value is given as its contract, but a list is not converted: a `List<Square>` is not a `List<Shape>`. Give a list its type where it is made: `variable shapes: List<Shape> = [...]`.
- In a [project](#modules-and-imports), a contract goes in its own file, named like it (`Shape.vex`), and each type that implements it imports it.

An [enumerable](#enumerables) keeps promises the same way, with one function for all its variants:

```typescript
from vex import String

contract Describable {
  describe(): String
}

enumerable InvoiceStatus implement Describable {
  Pending
  Paid
}

function (status: InvoiceStatus) describe(): String {
  return match status {
    InvoiceStatus.Pending -> "waiting for payment"
    InvoiceStatus.Paid -> "paid"
  }
}
```

A [union](#unions) cannot: it is already an `Error`, through its members.

`Error` is the contract built into Vex: a type that writes `implement Error` has a `message()` function, and it can then be used as an error anywhere (see [Custom errors](#custom-errors)). A type can keep several promises, separated by commas:

```typescript
from vex import Error
from vex import String

contract Describable {
  describe(): String
}

type PaymentRefusedError implement Error, Describable {
  reason: String
}

function (error: PaymentRefusedError) message(): String {
  return "The payment was refused: ${error.reason}."
}

function (error: PaymentRefusedError) describe(): String {
  return "a refused payment"
}
```

[Back to Documentation](#documentation)

### Generics

A type can leave some of its types open, as type parameters written after its name, like `T` in `Page<T>`. Each use names them: a `Page<Book>` holds books, a `Page<String>` holds texts. Lists, maps and `Maybe` work this way already.

```typescript
from vex import Integer
from vex import List
from vex import String

type Page<T> {
  items: List<T>
  number: Integer
}

type Book {
  title: String
}

variable books: Page<Book> = Page(items = [Book(title = "Dune")], number = 1)
variable words: Page<String> = Page(items = ["hello", "world"], number = 2)
```

A type parameter is any capitalized name that is not already a type: `T`, `Item`, `Key`. A type can have several, separated by commas, like `Pair<A, B>`.

The functions of a generic type name its type parameters again: on the receiver, like `(page: Page<T>)`, and after the type's name for the functions of the type itself, like `function Page<T>.empty()`. They are written once and work for every `Page`.

```typescript
from vex import Integer
from vex import List
from vex import Maybe
from vex import String

type Page<T> {
  items: List<T>
  number: Integer
}

function Page<T>.empty(): Page<T> {
  return Page { items = [], number = 1 }
}

function (page: Page<T>) first(): Maybe<T> {
  return page.items.first()
}

variable titles: Page<String> = Page.empty()
variable first: String = titles.first().value_or(default = "none")
```

The compiler works out what each type parameter stands for, from the arguments, or from where the value goes: in `variable titles: Page<String> = Page.empty()`, `T` is `String`. When nothing tells it, write the types after the name: `Page<String>.empty()`. Nothing is guessed: if `T` cannot be worked out, the program does not compile and the message says where to write it.

A function can also have its own type parameters, after its name. Here `map` turns a `Page<T>` into a `Page<U>`, and `U` comes from the function given:

```typescript
from vex import Integer
from vex import List
from vex import String

type Page<T> {
  items: List<T>
  number: Integer
}

function (page: Page<T>) map<U>(change: function (item: T): U): Page<U> {
  return Page {
    items = page.items.map(with = function (item: T): U { return change(item = item) }),
    number = page.number
  }
}

variable words: Page<String> = Page(items = ["a", "bb"], number = 1)
variable lengths: Page<Integer> = words.map(change = function (item: String): Integer { return item.length() })
```

[Enumerables](#enumerables) can be generic too. A variant that holds no value, like `Tree.Leaf`, takes its type from where it goes, or from the types written after the name: `Tree<Integer>.Leaf`.

```typescript
from vex import Boolean
from vex import String

enumerable Tree<T> {
  Leaf
  Node(value: T, left: Tree<T>, right: Tree<T>)
}

function (tree: Tree<T>) is_leaf(): Boolean {
  return match tree {
    Tree.Leaf -> Boolean.True
    Tree.Node -> Boolean.False
  }
}

variable tree: Tree<String> = Tree.Node(value = "root", left = Tree.Leaf, right = Tree.Leaf)
```

Inside generic code, a `T` can be stored, passed and given back, but it has no functions, cannot go inside `${...}` and cannot be compared, since it stands for any type. Saying what a type parameter must allow, like being comparable or implementing a contract, comes later, with constraints. Until then, a generic type cannot implement a contract, and an error cannot be generic.

[Back to Documentation](#documentation)

### Error handling

In Vex, a function that can fail says so: it returns a [Result](#result). There are no exceptions that jump out of nowhere.

- [Absent values (Maybe)](#absent-values-maybe)
- [Errors (Result)](#errors-result)
- [Error bubbling (try)](#error-bubbling-try)
- [Custom errors](#custom-errors)
- [Built-in errors](#built-in-errors)

#### Absent values (Maybe)

A Maybe is a value that may be missing: either `Maybe.Some(value)` or `Maybe.None`. It replaces `null`, found in other languages: since the type says the value may be missing, you cannot forget to check.

The usual way to read it is [match](#conditions).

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

To give a default value instead, or to turn a missing value into an error, see the functions of [Maybe](#maybe).

[Back to Error handling](#error-handling)

#### Errors (Result)

A Result is the outcome of something that can fail: either `Result.Ok(value)`, or `Result.Error(error)`. `Result<Integer, ConversionError>` is an Integer, or a `ConversionError`.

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

A Result must be handled: the compiler refuses a program that ignores one. The usual way is [match](#conditions).

```typescript
from vex import Integer
from vex import Result

variable year: Integer = 2026

variable next_year: Integer = match year.add(value = 1) {
  Result.Ok(next) -> next
  Result.Error -> year
}
```

[Back to Error handling](#error-handling)

#### Error bubbling (try)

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

[Back to Error handling](#error-handling)

#### Custom errors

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

[Back to Error handling](#error-handling)

#### Built-in errors

| Error | When |
|---|---|
| `OverflowError` | A number is too large for its type. |
| `DivisionByZeroError` | A number is divided by zero. |
| `DivisionError` | Either of the two above, from `divide`. |
| `DuplicateValueError` | A list made into a [Set](#set) holds a value twice: see [unique](#unique-list). |
| `DuplicateKeyError` | A list of entries made into a [Map](#map) holds a key twice. |
| `EmptyRangeError` | A [Random](#random) range holds no value: its minimum is above its maximum, or no value with the digits asked lies between them. |
| `RandomDecimalError` | Either an `EmptyRangeError` or an `OverflowError`, from [Random.decimal](#decimal-random). |
| `ConversionError` | A value cannot be converted: a text that is not a number, a number that does not fit, or codes that do not make one symbol. |
| `AssertionError` | A [test](#testing) assertion fails. |
| `OutputError` | Writing to the output fails: `DiskFullError`, `BrokenPipeError`, `PermissionDeniedError`, and other errors of the system. |

Every error has a `message()`.

[Back to Error handling](#error-handling)

[Back to Documentation](#documentation)

### Modules and imports

A larger program is split into files: the program, and its modules. Each module holds one thing, a type, an enumerable, a union or a contract, with its functions, and is named after it. Here is the [places](examples/places) example:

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

Your own functions on `Integer`, `Float`, `Decimal`, `Symbol`, `String` or `Boolean` go in a file named after the type, like `Integer.vex`, which holds only them. A file that uses them imports it from the project, instead of from `vex`: it gets the built-in `Integer` with these functions.

<!-- skip -->
```typescript
// Integer.vex
module app

from vex import Boolean

from vex import Result

function (number: Integer) is_even(): Boolean {
  return match number.remainder(value = 2) {
    Result.Ok(rest) -> rest.equals(value = 0)
    Result.Error -> Boolean.False
  }
}
```

<!-- skip -->
```typescript
// main.vex
platform console
module app

from vex import Boolean

from app import Integer

variable count: Integer = 4
variable even: Boolean = count.is_even()
```

Each folder can have its own `Integer.vex`, like `geography/Integer.vex`, imported with `from app.geography import Integer`. A file sees only the functions of the files it imports, and a function is declared once in a project: two files that both add `is_even` to `Integer` do not compile, and the message names both files.

[Back to Documentation](#documentation)

### Testing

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

[Back to Documentation](#documentation)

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

[Back to Examples](#examples)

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

[Back to Examples](#examples)

#### Printing shapes

Prints squares and rectangles with the same function, thanks to a [contract](#contracts): `print` takes any `Shape`.

```typescript
platform console

from vex import Integer
from vex import List
from vex import Nothing
from vex import Output
from vex import OutputError
from vex import OverflowError
from vex import Result
from vex import String

// A Shape is any type that has these two functions.
contract Shape {
  name(): String
  area(): Result<Integer, OverflowError>
}

type Square implement Shape {
  side: Integer
}

function (square: Square) name(): String {
  return "square"
}

function (square: Square) area(): Result<Integer, OverflowError> {
  return square.side.multiply(value = square.side)
}

type Rectangle implement Shape {
  width: Integer
  height: Integer
}

function (rectangle: Rectangle) name(): String {
  return "rectangle"
}

function (rectangle: Rectangle) area(): Result<Integer, OverflowError> {
  return rectangle.width.multiply(value = rectangle.height)
}

union PrintError { OutputError | OverflowError }

type Printer {
  prefix: String
}

// Any shape can be printed: area() runs the function of the shape's own type.
async function (printer: Printer) print(shape: Shape): Result<Nothing, PrintError> {
  variable name: String = shape.name()
  variable area: Integer = try shape.area()
  try await Output.log(message = "${printer.prefix}The ${name} has an area of ${area}.")
  return Result.Ok
}

variable printer: Printer = Printer(prefix = "- ")

// A list of shapes can hold squares and rectangles.
variable shapes: List<Shape> = [Square(side = 3), Rectangle(width = 2, height = 5)]
variable names: String = shapes.map(with = function (shape: Shape): String { return shape.name() }).join(separator = " and ")

return match await Output.log(message = "Shapes: ${names}.") {
  Result.Error -> 1
  Result.Ok -> match await printer.print(shape = Square(side = 3)) {
    Result.Error -> 1
    Result.Ok -> match await printer.print(shape = Rectangle(width = 2, height = 5)) {
      Result.Error -> 1
      Result.Ok -> 0
    }
  }
}
```

[Back to Examples](#examples)

[Back to Documentation](#documentation)

### API

The functions of every built-in type.

- [Boolean](#boolean)
- [Integer](#integer)
- [Float](#float)
- [Decimal](#decimal)
- [String](#string)
- [Symbol](#symbol)
- [List](#list)
- [Map](#map)
- [Set](#set)
- [Maybe](#maybe)
- [Result](#result)
- [Random](#random)

Each function is shown with its signature: the value it is called on comes first, in parentheses, then the function's name, its parameters, and the type it gives back. In `List<T>`, `T` stands for the type of the items.

<!-- skip -->
```typescript
function (number: Integer) add(value: Integer): Result<Integer, OverflowError>
```

#### Boolean

A Boolean is either `Boolean.True` or `Boolean.False`. See [Conditions](#conditions).

- [not (Boolean)](#not-boolean)
- [and (Boolean)](#and-boolean)
- [or (Boolean)](#or-boolean)
- [equals (Boolean)](#equals-boolean)
- [to_string (Boolean)](#to_string-boolean)

##### not (Boolean)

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

[Back to Boolean](#boolean)

##### and (Boolean)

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

[Back to Boolean](#boolean)

##### or (Boolean)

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

[Back to Boolean](#boolean)

##### equals (Boolean)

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

[Back to Boolean](#boolean)

##### to_string (Boolean)

Gives `"true"` or `"false"`. It is what `${...}` writes for a Boolean.

<!-- skip -->
```typescript
function (boolean: Boolean) to_string(): String
```

```typescript
from vex import Boolean
from vex import String

variable is_paid: Boolean = Boolean.True

// "true"
variable text: String = is_paid.to_string()
```

[Back to Boolean](#boolean)

[Back to API](#api)

#### Integer

An Integer is a whole number. Arithmetic can fail: a result too large for an Integer is an `OverflowError`, and dividing by zero is a `DivisionByZeroError`. So these functions return a [Result](#result).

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
- [to_decimal (Integer)](#to_decimal-integer)

##### add (Integer)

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

[Back to Integer](#integer)

##### subtract (Integer)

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

[Back to Integer](#integer)

##### multiply (Integer)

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

[Back to Integer](#integer)

##### divide (Integer)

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

[Back to Integer](#integer)

##### remainder (Integer)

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

[Back to Integer](#integer)

##### equals (Integer)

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

[Back to Integer](#integer)

##### is_less_than (Integer)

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

[Back to Integer](#integer)

##### is_greater_than (Integer)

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

[Back to Integer](#integer)

##### is_between (Integer)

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

[Back to Integer](#integer)

##### to_string (Integer)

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

[Back to Integer](#integer)

##### to_float (Integer)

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

[Back to Integer](#integer)

##### to_decimal (Integer)

Gives the number as a [Decimal](#decimal), always exactly, with no digit after the dot.

<!-- skip -->
```typescript
function (number: Integer) to_decimal(): Decimal
```

```typescript
from vex import Decimal
from vex import Integer

variable quantity: Integer = 3

// 3
variable amount: Decimal = quantity.to_decimal()
```

[Back to Integer](#integer)

[Back to API](#api)

#### Float

A Float is always a real number: a result too large to fit, or a division by zero, is an error, never "infinity". So arithmetic returns a [Result](#result), like for Integers.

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
- [to_decimal (Float)](#to_decimal-float)

##### add (Float)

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

[Back to Float](#float)

##### subtract (Float)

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

[Back to Float](#float)

##### multiply (Float)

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

[Back to Float](#float)

##### divide (Float)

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

[Back to Float](#float)

##### equals (Float)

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

[Back to Float](#float)

##### is_less_than (Float)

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

[Back to Float](#float)

##### is_greater_than (Float)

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

[Back to Float](#float)

##### is_between (Float)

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

[Back to Float](#float)

##### round (Float)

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

[Back to Float](#float)

##### floor (Float)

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

[Back to Float](#float)

##### ceil (Float)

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

[Back to Float](#float)

##### to_string (Float)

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

##### to_decimal (Float)

Gives the number as a [Decimal](#decimal), rounded to `scale` digits after the dot. The Float is read as [to_string](#to_string-float) writes it, with 15 digits: `0.1` gives `0.1`, and not the `0.1000000000000000055` a Float really holds. It fails with an `OverflowError` when the number does not fit in a Decimal.

<!-- skip -->
```typescript
function (number: Float) to_decimal(scale: Integer, rounding: Rounding): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import Float
from vex import OverflowError
from vex import Result
from vex import Rounding

variable ratio: Float = 2.675

// Result.Ok(2.68)
variable rounded: Result<Decimal, OverflowError> = ratio.to_decimal(scale = 2, rounding = Rounding.HalfUp)
```

[Back to Float](#float)

[Back to API](#api)

#### Decimal

A Decimal is an exact number, for money and anything counted in fixed units: `0.1` plus `0.2` is exactly `0.3`, where Floats give `0.30000000000000004`.

It is written `Decimal(value = 2.50)`, with a number written directly in the code. The compiler reads its digits as they are written, so `2.50` keeps its last `0` and reads `"2.50"`. To make a Decimal from a value, use `to_decimal` on an [Integer](#to_decimal-integer), a [String](#to_decimal-string) or a [Float](#to_decimal-float).

```typescript
from vex import Decimal

variable price: Decimal = Decimal(value = 2.50)
variable discount: Decimal = Decimal(value = -0.05)
```

Each Decimal keeps its own number of digits after the dot, its scale: `2.50` has a scale of 2, and `1.2` a scale of 1. Its digits, without the dot, fit in 64 bits, like an [Integer](#integer), and the scale goes from 0 to 18.

- `add`, `subtract` and `multiply` keep every digit: `2.50` times `1.2` is `3.000`. When the result does not fit, it is an `OverflowError`. That is also the case when a multiplication would need more than 18 digits after the dot: round first.
- `divide` and `round` always say how many digits to keep, and how to round. Nothing is rounded without being written.
- Decimals are compared by their value: `2.5` equals `2.50`.

How to round is a `Rounding`, a built-in [enumerable](#enumerables):

| Rounding | Rounds | Example |
|---|---|---|
| `Rounding.HalfEven` | To the nearest, and a half to the even digit. Also called banker's rounding, the usual choice for accounting. | `2.5` gives `2`, `3.5` gives `4` |
| `Rounding.HalfUp` | To the nearest, and a half away from zero, as taught at school. | `2.5` gives `3`, `-2.5` gives `-3` |
| `Rounding.Up` | Away from zero. | `2.41` gives `2.5` |
| `Rounding.Down` | Toward zero. | `-2.49` gives `-2.4` |
| `Rounding.Ceiling` | Toward the larger number. | `-2.41` gives `-2.4` |
| `Rounding.Floor` | Toward the smaller number. | `-2.41` gives `-2.5` |

- [add (Decimal)](#add-decimal)
- [subtract (Decimal)](#subtract-decimal)
- [multiply (Decimal)](#multiply-decimal)
- [divide (Decimal)](#divide-decimal)
- [round (Decimal)](#round-decimal)
- [equals (Decimal)](#equals-decimal)
- [is_less_than (Decimal)](#is_less_than-decimal)
- [is_greater_than (Decimal)](#is_greater_than-decimal)
- [is_between (Decimal)](#is_between-decimal)
- [to_string (Decimal)](#to_string-decimal)
- [to_float (Decimal)](#to_float-decimal)

##### add (Decimal)

Adds a number. The result keeps the larger scale: `0.1` plus `0.20` is `0.30`.

<!-- skip -->
```typescript
function (number: Decimal) add(value: Decimal): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import Result

variable price: Decimal = Decimal(value = 0.1)

// 0.30
variable total: Decimal = match price.add(value = Decimal(value = 0.20)) {
  Result.Ok(sum) -> sum
  Result.Error -> price
}
```

[Back to Decimal](#decimal)

##### subtract (Decimal)

Subtracts a number. The result keeps the larger scale.

<!-- skip -->
```typescript
function (number: Decimal) subtract(value: Decimal): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result

variable balance: Decimal = Decimal(value = 100.00)

// Result.Ok(75.50)
variable after_payment: Result<Decimal, OverflowError> = balance.subtract(value = Decimal(value = 24.50))
```

[Back to Decimal](#decimal)

##### multiply (Decimal)

Multiplies by a number, keeping every digit: the result's scale is the sum of both scales. Past 18 digits after the dot, it is an `OverflowError`.

<!-- skip -->
```typescript
function (number: Decimal) multiply(value: Decimal): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result

variable price: Decimal = Decimal(value = 19.90)

// Result.Ok(23.880)
variable with_tax: Result<Decimal, OverflowError> = price.multiply(value = Decimal(value = 1.2))
```

[Back to Decimal](#decimal)

##### divide (Decimal)

Divides by a number, keeping `scale` digits after the dot, from 0 to 18, rounded with `rounding`. It fails with a `DivisionError`: a `DivisionByZeroError`, or an `OverflowError` when the result does not fit.

<!-- skip -->
```typescript
function (number: Decimal) divide(value: Decimal, scale: Integer, rounding: Rounding): Result<Decimal, DivisionError>
```

```typescript
from vex import Decimal
from vex import DivisionError
from vex import Result
from vex import Rounding

variable bill: Decimal = Decimal(value = 100.00)

// Result.Ok(33.33)
variable share: Result<Decimal, DivisionError> = bill.divide(value = Decimal(value = 3), scale = 2, rounding = Rounding.HalfEven)
```

[Back to Decimal](#decimal)

##### round (Decimal)

Keeps `scale` digits after the dot, from 0 to 18, rounded with `rounding`. A larger scale adds zeros: `2.5` rounded to a scale of 2 is `2.50`. That can make the digits too many for 64 bits, so it returns a Result.

<!-- skip -->
```typescript
function (number: Decimal) round(scale: Integer, rounding: Rounding): Result<Decimal, OverflowError>
```

```typescript
from vex import Decimal
from vex import OverflowError
from vex import Result
from vex import Rounding

variable with_tax: Decimal = Decimal(value = 23.885)

// Result.Ok(23.88)
variable charged: Result<Decimal, OverflowError> = with_tax.round(scale = 2, rounding = Rounding.HalfEven)
```

[Back to Decimal](#decimal)

##### equals (Decimal)

Checks that two numbers have the same value, whatever their scale.

<!-- skip -->
```typescript
function (number: Decimal) equals(value: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable price: Decimal = Decimal(value = 2.50)

// Boolean.True
variable same: Boolean = price.equals(value = Decimal(value = 2.5))
```

[Back to Decimal](#decimal)

##### is_less_than (Decimal)

Checks that the number is smaller than another.

<!-- skip -->
```typescript
function (number: Decimal) is_less_than(value: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable balance: Decimal = Decimal(value = 12.30)

// Boolean.True
variable low: Boolean = balance.is_less_than(value = Decimal(value = 20))
```

[Back to Decimal](#decimal)

##### is_greater_than (Decimal)

Checks that the number is larger than another.

<!-- skip -->
```typescript
function (number: Decimal) is_greater_than(value: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable total: Decimal = Decimal(value = 120.00)

// Boolean.True
variable free_shipping: Boolean = total.is_greater_than(value = Decimal(value = 100))
```

[Back to Decimal](#decimal)

##### is_between (Decimal)

Checks that the number is between a minimum and a maximum, both included.

<!-- skip -->
```typescript
function (number: Decimal) is_between(minimum: Decimal, maximum: Decimal): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal

variable rate: Decimal = Decimal(value = 0.055)

// Boolean.True
variable usual: Boolean = rate.is_between(minimum = Decimal(value = 0.05), maximum = Decimal(value = 0.20))
```

[Back to Decimal](#decimal)

##### to_string (Decimal)

Gives the number as a text, with every digit of its scale.

<!-- skip -->
```typescript
function (number: Decimal) to_string(): String
```

```typescript
from vex import Decimal
from vex import String

variable price: Decimal = Decimal(value = 2.50)

// "2.50"
variable text: String = price.to_string()
```

[Back to Decimal](#decimal)

##### to_float (Decimal)

Gives the number as the nearest Float, which may not be exact.

<!-- skip -->
```typescript
function (number: Decimal) to_float(): Float
```

```typescript
from vex import Decimal
from vex import Float

variable price: Decimal = Decimal(value = 2.50)

// 2.5
variable amount: Float = price.to_float()
```

[Back to Decimal](#decimal)

[Back to API](#api)

#### String

A String is a piece of text. It counts in [symbols](#symbol), characters as people see them, never in bytes: `"été🇫🇷"` has a length of 4.

- [length (String)](#length-string)
- [is_empty (String)](#is_empty-string)
- [equals (String)](#equals-string)
- [contains (String)](#contains-string)
- [starts_with (String)](#starts_with-string)
- [ends_with (String)](#ends_with-string)
- [split (String)](#split-string)
- [to_string (String)](#to_string-string)
- [to_integer (String)](#to_integer-string)
- [to_float (String)](#to_float-string)
- [to_decimal (String)](#to_decimal-string)
- [to_symbols (String)](#to_symbols-string)

##### length (String)

Gives the number of [symbols](#symbol), characters as people see them: `"été🇫🇷"` has a length of `4`, even though the flag is made of two Unicode code points.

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

[Back to String](#string)

##### is_empty (String)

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

[Back to String](#string)

##### equals (String)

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

[Back to String](#string)

##### contains (String)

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

[Back to String](#string)

##### starts_with (String)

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

[Back to String](#string)

##### ends_with (String)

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

[Back to String](#string)

##### split (String)

Cuts the text at each separator, and gives the pieces. An empty separator gives each [symbol](#symbol), as a String.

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

[Back to String](#string)

##### to_string (String)

Gives the same text. Every built-in has a `to_string()`, so any of them can go inside `${...}`.

<!-- skip -->
```typescript
function (text: String) to_string(): String
```

```typescript
from vex import String

variable name: String = "Ada"

// "Ada"
variable same: String = name.to_string()
```

[Back to String](#string)

##### to_integer (String)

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

[Back to String](#string)

##### to_float (String)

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

[Back to String](#string)

##### to_decimal (String)

Reads a [Decimal](#decimal), keeping every digit as written: `"2.50"` gives `2.50`. The text is written like a number in Vex, with at most 18 digits after the dot. Otherwise, the result is a `ConversionError`.

<!-- skip -->
```typescript
function (text: String) to_decimal(): Result<Decimal, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Decimal
from vex import Result
from vex import String

variable typed: String = "19.90"

// Result.Ok(19.90)
variable price: Result<Decimal, ConversionError> = typed.to_decimal()
```

[Back to String](#string)

##### to_symbols (String)

Cuts the text into its [symbols](#symbol).

<!-- skip -->
```typescript
function (text: String) to_symbols(): List<Symbol>
```

```typescript
from vex import List
from vex import Symbol
from vex import String

variable greeting: String = "😇🇫🇷🇫🇷"

// [😇, 🇫🇷, 🇫🇷]
variable symbols: List<Symbol> = greeting.to_symbols()
```

[Back to String](#string)

[Back to API](#api)

#### Symbol

A Symbol is one character as people see it: `é`, `😇` and `🇫🇷` are one symbol each. Some characters are made of several Unicode code points: the French flag is two regional letters, 🇫 then 🇷, and `👍🏽` is a thumb then a skin tone. A symbol holds all of them, following Unicode's extended grapheme clusters (Unicode 16).

A symbol is what people count on a screen, like a `Character` in Swift, and not a single Unicode code point like a rune in Go.

It is written `Symbol(value = "é")`, with a text written directly in the code, holding exactly one symbol. The compiler checks it: `Symbol(value = "🇫🇷🇧🇪")` does not compile, since it holds two. To make symbols from a value, use [to_symbols](#to_symbols-string) on a String, or [Symbol.from_codes](#from_codes-symbol).

```typescript
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")
```

Symbols are compared by their code points. `é` can be written as one code point, or as an `e` followed by an accent: both are one symbol, but two different symbols for now.

- [from_codes (Symbol)](#from_codes-symbol)
- [equals (Symbol)](#equals-symbol)
- [codes (Symbol)](#codes-symbol)
- [to_string (Symbol)](#to_string-symbol)

##### from_codes (Symbol)

Makes a symbol from its Unicode code points, called on the type itself. It fails with a `ConversionError` when a number is not a character, or when the codes do not make exactly one symbol.

<!-- skip -->
```typescript
function Symbol.from_codes(codes: List<Integer>): Result<Symbol, ConversionError>
```

```typescript
from vex import ConversionError
from vex import Result
from vex import Symbol

// Result.Ok(🇫🇷)
variable flag: Result<Symbol, ConversionError> = Symbol.from_codes(codes = [127467, 127479])
```

[Back to Symbol](#symbol)

##### equals (Symbol)

Checks that two symbols are the same.

<!-- skip -->
```typescript
function (symbol: Symbol) equals(value: Symbol): Boolean
```

```typescript
from vex import Boolean
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// Boolean.False
variable same: Boolean = flag.equals(value = Symbol(value = "🇧🇪"))
```

[Back to Symbol](#symbol)

##### codes (Symbol)

Gives the Unicode code points the symbol is made of.

<!-- skip -->
```typescript
function (symbol: Symbol) codes(): List<Integer>
```

```typescript
from vex import Integer
from vex import List
from vex import Symbol

variable flag: Symbol = Symbol(value = "🇫🇷")

// [127467, 127479]
variable codes: List<Integer> = flag.codes()
```

[Back to Symbol](#symbol)

##### to_string (Symbol)

Gives the symbol as a text.

<!-- skip -->
```typescript
function (symbol: Symbol) to_string(): String
```

```typescript
from vex import Symbol
from vex import String

variable flag: Symbol = Symbol(value = "🇫🇷")

// "🇫🇷"
variable text: String = flag.to_string()
```

[Back to Symbol](#symbol)

[Back to API](#api)

#### List

A list never changes: `append` gives a new list. Functions like `filter` and `map` take a [function](#functions), which they call on each item.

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
- [unique (List)](#unique-list)
- [to_map (List)](#to_map-list)
- [to_set (List)](#to_set-list)
- [equals (List)](#equals-list)

##### length (List)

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

[Back to List](#list)

##### is_empty (List)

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

[Back to List](#list)

##### get (List)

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

[Back to List](#list)

##### first (List)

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

[Back to List](#list)

##### last (List)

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

[Back to List](#list)

##### find (List)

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

[Back to List](#list)

##### append (List)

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

[Back to List](#list)

##### map (List)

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

[Back to List](#list)

##### filter (List)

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

[Back to List](#list)

##### aggregate (List)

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

[Back to List](#list)

##### sum (List)

Adds up a `List<Integer>`, a `List<Float>` or a `List<Decimal>`. The total can be too large, so it returns a Result.

<!-- skip -->
```typescript
function (list: List<Integer>) sum(): Result<Integer, OverflowError>
function (list: List<Float>) sum(): Result<Float, OverflowError>
function (list: List<Decimal>) sum(): Result<Decimal, OverflowError>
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

[Back to List](#list)

##### join (List)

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

[Back to List](#list)

##### unique (List)

Gives the list without its repeats: each value once, where it first appears. The values are the ones a [Set](#set) can hold.

<!-- skip -->
```typescript
function (list: List<T>) unique(): List<T>
```

```typescript
from vex import List
from vex import String

// ["new", "sale"]
variable tags: List<String> = ["new", "sale", "new"].unique()
```

[Back to List](#list)

##### to_map (List)

Makes a [Map](#map) from a list of entries, in one go. It fails with a `DuplicateKeyError` when two entries have the same key: Vex does not choose which value to keep. Entries that are exactly the same can be dropped first with [unique](#unique-list).

<!-- skip -->
```typescript
function (list: List<Entry<K, V>>) to_map(): Result<Map<K, V>, DuplicateKeyError>
```

```typescript
from vex import Entry
from vex import Integer
from vex import List
from vex import Map
from vex import Result
from vex import String

variable names: List<String> = ["Ada", "Grace", "Ada"]

// ["Ada": 3, "Grace": 5]: without unique(), "Ada" would be there twice, and to_map() would fail
variable lengths: Map<String, Integer> = match names.unique().map(with = function (name: String): Entry<String, Integer> {
  return Entry(key = name, value = name.length())
}).to_map() {
  Result.Ok(map) -> map
  Result.Error -> [:]
}
```

[Back to List](#list)

##### to_set (List)

Makes a [Set](#set) from the list, in order. It fails with a `DuplicateValueError` when a value is there twice: to drop the repeats on purpose, use [unique](#unique-list) first.

<!-- skip -->
```typescript
function (list: List<T>) to_set(): Result<Set<T>, DuplicateValueError>
```

```typescript
from vex import Result
from vex import Set
from vex import String

// "new" and "sale"
variable tags: Set<String> = match ["new", "sale", "new"].unique().to_set() {
  Result.Ok(set) -> set
  Result.Error -> Set<String>.empty()
}
```

[Back to List](#list)

##### equals (List)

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

[Back to List](#list)

[Back to API](#api)

#### Map

A map gives a value for each key, like a price for each fruit. It is written between brackets, each key followed by its value:

```typescript
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]
```

- **Keys** are Integer, String, Symbol, Boolean, Decimal, or an [enumerable](#enumerables) whose variants hold no values. `Decimal(value = 2.5)` and `Decimal(value = 2.50)` are the same key.
- **No key twice**: between brackets, keys are values written there, like `"apple"` or `3`, and the compiler refuses a key given twice. Keys known only when the program runs go through [to_map](#to_map-list), which gives a Result.
- **Order**: the entries stay in the order they were added.
- **A map never changes**: `with` and `without` give a new map. Each copies the map, so to build a large one from your data, make a list of entries first, then the map at once with [to_map](#to_map-list).
- **An empty map** is written `[:]`, with its type: `variable stock: Map<String, Integer> = [:]`.
- **An entry** is a key with its value, given by [entries](#entries-map): `entry.key` and `entry.value`. It is written `Entry(key = "apple", value = 1.20)`.

- [length (Map)](#length-map)
- [is_empty (Map)](#is_empty-map)
- [get (Map)](#get-map)
- [has (Map)](#has-map)
- [with (Map)](#with-map)
- [without (Map)](#without-map)
- [keys (Map)](#keys-map)
- [values (Map)](#values-map)
- [entries (Map)](#entries-map)
- [equals (Map)](#equals-map)

##### length (Map)

Gives how many entries it holds.

<!-- skip -->
```typescript
function (map: Map<K, V>) length(): Integer
```

```typescript
from vex import Decimal
from vex import Integer
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

// 2
variable count: Integer = prices.length()
```

[Back to Map](#map)

##### is_empty (Map)

Gives `Boolean.True` when it holds no entry.

<!-- skip -->
```typescript
function (map: Map<K, V>) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

// Boolean.False
variable empty: Boolean = prices.is_empty()
```

[Back to Map](#map)

##### get (Map)

Gives the value of a key, as a [Maybe](#maybe): `Maybe.None` when the map does not have the key.

<!-- skip -->
```typescript
function (map: Map<K, V>) get(key: K): Maybe<V>
```

```typescript
from vex import Decimal
from vex import Map
from vex import Maybe
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

// Maybe.Some(Decimal(value = 1.20))
variable apple: Maybe<Decimal> = prices.get(key = "apple")

// Maybe.None
variable kiwi: Maybe<Decimal> = prices.get(key = "kiwi")
```

[Back to Map](#map)

##### has (Map)

Gives `Boolean.True` when the map has the key.

<!-- skip -->
```typescript
function (map: Map<K, V>) has(key: K): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

// Boolean.True
variable sells_pears: Boolean = prices.has(key = "pear")
```

[Back to Map](#map)

##### with (Map)

Gives a new map where the key has this value. A new key goes at the end; a key it already has keeps its place.

<!-- skip -->
```typescript
function (map: Map<K, V>) with(key: K, value: V): Map<K, V>
```

```typescript
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

// apple at 1.20, pear at 1.90, then kiwi at 0.50
variable updated: Map<String, Decimal> = prices
  .with(key = "pear", value = Decimal(value = 1.90))
  .with(key = "kiwi", value = Decimal(value = 0.50))
```

[Back to Map](#map)

##### without (Map)

Gives a new map without the key. A key it does not have changes nothing.

<!-- skip -->
```typescript
function (map: Map<K, V>) without(key: K): Map<K, V>
```

```typescript
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

// pear at 2.10
variable no_apples: Map<String, Decimal> = prices.without(key = "apple")
```

[Back to Map](#map)

##### keys (Map)

Gives its keys, in order.

<!-- skip -->
```typescript
function (map: Map<K, V>) keys(): List<K>
```

```typescript
from vex import Decimal
from vex import List
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

// ["apple", "pear"]
variable fruits: List<String> = prices.keys()
```

[Back to Map](#map)

##### values (Map)

Gives its values, in the order of their keys.

<!-- skip -->
```typescript
function (map: Map<K, V>) values(): List<V>
```

```typescript
from vex import Decimal
from vex import List
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

// [1.20, 2.10]
variable amounts: List<Decimal> = prices.values()
```

[Back to Map](#map)

##### entries (Map)

Gives its entries, in order: each has a `key` and a `value`.

<!-- skip -->
```typescript
function (map: Map<K, V>) entries(): List<Entry<K, V>>
```

```typescript
from vex import Decimal
from vex import Entry
from vex import List
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

// ["apple at 1.20", "pear at 2.10"]
variable lines: List<String> = prices.entries().map(with = function (entry: Entry<String, Decimal>): String {
  return "${entry.key} at ${entry.value}"
})
```

[Back to Map](#map)

##### equals (Map)

Gives `Boolean.True` when both maps have the same keys, each with an equal value. The order does not matter.

<!-- skip -->
```typescript
function (map: Map<K, V>) equals(value: Map<K, V>): Boolean
```

```typescript
from vex import Boolean
from vex import Decimal
from vex import Map
from vex import String

variable prices: Map<String, Decimal> = [
  "apple": Decimal(value = 1.20),
  "pear": Decimal(value = 2.10),
]

variable same: Map<String, Decimal> = [
  "pear": Decimal(value = 2.1),
  "apple": Decimal(value = 1.2),
]

// Boolean.True
variable equal: Boolean = prices.equals(value = same)
```

[Back to Map](#map)

[Back to API](#api)

#### Set

A set holds values without duplicates, like the tags of a product. It starts empty, with what it will hold, or is made from a list with [to_set](#to_set-list), which fails when a value is there twice:

```typescript
from vex import Result
from vex import Set
from vex import String

variable labels: Set<String> = Set<String>.empty().with(value = "new")

// "new" and "sale": unique() drops the second "new", so to_set() cannot fail here
variable tags: Set<String> = match ["new", "sale", "new"].unique().to_set() {
  Result.Ok(set) -> set
  Result.Error -> Set<String>.empty()
}
```

- **Values** are Integer, String, Symbol, Boolean, Decimal, or an [enumerable](#enumerables) whose variants hold no values, like the keys of a [Map](#map). `Decimal(value = 2.5)` and `Decimal(value = 2.50)` are the same value.
- **Order**: the values stay in the order they were added.
- **A set never changes**: `with`, `without`, `union`, `intersection` and `difference` give a new set.
- **An empty set** is written with what it will hold: `Set<String>.empty()`.
- **A value given twice** is never dropped without you saying so: `to_set()` gives a `DuplicateValueError`, and [unique](#unique-list) drops the repeats when that is what you want. `with` a value already there and `union` give each value once, as a set always holds it.

- [length (Set)](#length-set)
- [is_empty (Set)](#is_empty-set)
- [has (Set)](#has-set)
- [with (Set)](#with-set)
- [without (Set)](#without-set)
- [union (Set)](#union-set)
- [intersection (Set)](#intersection-set)
- [difference (Set)](#difference-set)
- [values (Set)](#values-set)
- [equals (Set)](#equals-set)

##### length (Set)

Gives how many values it holds.

<!-- skip -->
```typescript
function (set: Set<T>) length(): Integer
```

```typescript
from vex import Integer
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// 2
variable count: Integer = tags.length()
```

[Back to Set](#set)

##### is_empty (Set)

Gives `Boolean.True` when it holds no value.

<!-- skip -->
```typescript
function (set: Set<T>) is_empty(): Boolean
```

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// Boolean.False
variable untagged: Boolean = tags.is_empty()
```

[Back to Set](#set)

##### has (Set)

Gives `Boolean.True` when it holds the value.

<!-- skip -->
```typescript
function (set: Set<T>) has(value: T): Boolean
```

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// Boolean.True
variable on_sale: Boolean = tags.has(value = "sale")
```

[Back to Set](#set)

##### with (Set)

Gives a new set that also holds the value, at the end. A value it already holds changes nothing.

<!-- skip -->
```typescript
function (set: Set<T>) with(value: T): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// "new", "sale", "gift"
variable more: Set<String> = tags.with(value = "gift")
```

[Back to Set](#set)

##### without (Set)

Gives a new set without the value. A value it does not hold changes nothing.

<!-- skip -->
```typescript
function (set: Set<T>) without(value: T): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// "new"
variable fewer: Set<String> = tags.without(value = "sale")
```

[Back to Set](#set)

##### union (Set)

Gives a new set with the values of both: its own, then the new ones of the other.

<!-- skip -->
```typescript
function (set: Set<T>) union(value: Set<T>): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// "new", "sale", "promo"
variable all: Set<String> = tags.union(value = Set<String>.empty().with(value = "sale").with(value = "promo"))
```

[Back to Set](#set)

##### intersection (Set)

Gives a new set with the values both hold, in its own order.

<!-- skip -->
```typescript
function (set: Set<T>) intersection(value: Set<T>): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// "sale"
variable shared: Set<String> = tags.intersection(value = Set<String>.empty().with(value = "sale").with(value = "promo"))
```

[Back to Set](#set)

##### difference (Set)

Gives a new set with its values that the other does not hold.

<!-- skip -->
```typescript
function (set: Set<T>) difference(value: Set<T>): Set<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// "new"
variable only_here: Set<String> = tags.difference(value = Set<String>.empty().with(value = "sale").with(value = "promo"))
```

[Back to Set](#set)

##### values (Set)

Gives its values, in order, as a [List](#list): to use `map`, `filter` and the other functions of a list.

<!-- skip -->
```typescript
function (set: Set<T>) values(): List<T>
```

```typescript
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// "new, sale"
variable shown: String = tags.values().join(separator = ", ")
```

[Back to Set](#set)

##### equals (Set)

Gives `Boolean.True` when both sets hold the same values. The order does not matter.

<!-- skip -->
```typescript
function (set: Set<T>) equals(value: Set<T>): Boolean
```

```typescript
from vex import Boolean
from vex import Set
from vex import String

variable tags: Set<String> = Set<String>.empty().with(value = "new").with(value = "sale")

// Boolean.True
variable same: Boolean = tags.equals(value = Set<String>.empty().with(value = "sale").with(value = "new"))
```

[Back to Set](#set)

[Back to API](#api)

#### Maybe

A Maybe is a value that may be missing. See [Absent values](#absent-values-maybe).

- [value_or (Maybe)](#value_or-maybe)
- [or_error (Maybe)](#or_error-maybe)
- [equals (Maybe)](#equals-maybe)

##### value_or (Maybe)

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

[Back to Maybe](#maybe)

##### or_error (Maybe)

Turns it into a [Result](#result): the value, or the given error when there is none. Useful with [try](#error-bubbling-try).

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

[Back to Maybe](#maybe)

##### equals (Maybe)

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

[Back to Maybe](#maybe)

[Back to API](#api)

#### Result

A Result has no functions: you read it with [match](#conditions), or pass its error on with [try](#error-bubbling-try). See [Errors](#errors-result).

#### Random

Random values come from the system's secure source, the one used for passwords and keys: there is no seed to guess, and every value is as likely as the others. Each call gives a new value, so none is known while compiling.

```typescript
from vex import Integer
from vex import Random
from vex import Result

variable dice: Integer = match Random.integer(minimum = 1, maximum = 6) {
  Result.Ok(face) -> face
  Result.Error -> 1
}
```

- **A range holds both its ends**: from `1` to `6` gives each face of a die.
- **A range with no value is an error**, an `EmptyRangeError`: a backwards range is never swapped silently, and the bounds of a Decimal are never rounded. That is why `integer` and `decimal` give a Result.
- **No `await`**: drawing a value does not wait for the outside world.

- [integer (Random)](#integer-random)
- [decimal (Random)](#decimal-random)
- [boolean (Random)](#boolean-random)
- [pick (Random)](#pick-random)
- [shuffle (Random)](#shuffle-random)

##### integer (Random)

Gives an Integer from `minimum` to `maximum`, both included. It fails with an `EmptyRangeError` when `minimum` is above `maximum`.

<!-- skip -->
```typescript
function Random.integer(minimum: Integer, maximum: Integer): Result<Integer, EmptyRangeError>
```

```typescript
from vex import EmptyRangeError
from vex import Integer
from vex import Random
from vex import Result

// 1, 2, 3, 4, 5 or 6
variable dice: Result<Integer, EmptyRangeError> = Random.integer(minimum = 1, maximum = 6)
```

[Back to Random](#random)

##### decimal (Random)

Gives a Decimal with `scale` digits after the dot, from 0 to 18, from `minimum` to `maximum`, both included: with `scale = 2`, from `0` to `10` gives cents. The bounds are never rounded, so the value always lies between them: from `0.005` to `0.019` with `scale = 2` can only give `0.01`.

It fails with a `RandomDecimalError`: an `EmptyRangeError` when no value with that many digits lies between the bounds, like from `0.011` to `0.019` with `scale = 2`, or an `OverflowError` when `scale` is not from 0 to 18, or a value that large does not fit a Decimal with that many digits.

<!-- skip -->
```typescript
function Random.decimal(minimum: Decimal, maximum: Decimal, scale: Integer): Result<Decimal, RandomDecimalError>
```

```typescript
from vex import Decimal
from vex import Random
from vex import RandomDecimalError
from vex import Result

// 0.00, 0.01, ... or 10.00
variable price: Result<Decimal, RandomDecimalError> = Random.decimal(minimum = Decimal(value = 0), maximum = Decimal(value = 10), scale = 2)
```

[Back to Random](#random)

##### boolean (Random)

Gives `Boolean.True` or `Boolean.False`, each half of the time.

<!-- skip -->
```typescript
function Random.boolean(): Boolean
```

```typescript
from vex import Boolean
from vex import Random

// Boolean.True or Boolean.False
variable heads: Boolean = Random.boolean()
```

[Back to Random](#random)

##### pick (Random)

Gives one item of the list, each as likely, or `Maybe.None` when the list is empty, like [first](#first-list).

<!-- skip -->
```typescript
function Random.pick(list: List<T>): Maybe<T>
```

```typescript
from vex import Maybe
from vex import Random
from vex import String

// Maybe.Some("Ada"), Maybe.Some("Grace") or Maybe.Some("Linus")
variable winner: Maybe<String> = Random.pick(list = ["Ada", "Grace", "Linus"])
```

[Back to Random](#random)

##### shuffle (Random)

Gives the same items in a random order, every order as likely.

<!-- skip -->
```typescript
function Random.shuffle(list: List<T>): List<T>
```

```typescript
from vex import List
from vex import Random
from vex import String

// ["Grace", "Linus", "Ada"], or any other order
variable order: List<String> = Random.shuffle(list = ["Ada", "Grace", "Linus"])
```

[Back to Random](#random)

[Back to API](#api)

[Back to Documentation](#documentation)

[Back to summary](#summary)

## Follow us

- [Discord](https://discord.gg/Sudcxunwp): Community discussion with the team
- [X (Twitter)](https://x.com/vex_lang): To follow the latest updates

## Roadmap

Where Vex is going, version by version. Nothing here is frozen: items can move as the design evolves.

- **0.1** (today)
  - Everything in this documentation: types, unions, errors, `match`, lists, `Maybe`, projects with modules, and tests.
  - Values written in the code are checked while compiling.
- **0.2**
  - **Capability analysis.** Side effects stay built-ins called directly, like `Output.log(message =)`, and the compiler follows every call, through files, functions given as values and contracts, to find what each function uses: logging, console input, reading or writing files, HTTP, TCP, SMTP. `vexc --capabilities` lists them, with where they are used, so a dependency that opens a connection cannot go unnoticed. A test can replace a built-in with a fake, like `fakes = [File.fake(path = "invoices/42.txt", content = "42;120.50")]`, and check what was logged with `Assert.logged(messages =)`.
  - **Enumerables**: `enumerable InvoiceStatus { ... }` declares its own variants, and `union` only joins existing types, like `union NumberError { ConversionError | OverflowError }`. Code written for 0.1 replaces `union` with `enumerable` where it declares variants.
  - **Your own contracts**, like a `Logger` contract implemented by a `FileLogger` and a `SentryLogger`.
  - **Functions in fields**: `on_click: function (clicks: Integer): Result<String, ConversionError>`, called as `save.on_click(clicks = 2)`.
  - **Symbols**: `Symbol(value = "🇫🇷")` is one character as people see it. `String.length()` and `split(separator = "")` now count symbols, so `"été🇫🇷".length()` is 4 instead of 5 in 0.1.
  - **Todos**: `// @todo Handle refunds`, listed by `vexc --todos`, and `--fail` to stop a release while any is left. Comments that look like todos do not compile.
  - **`Map<K, V>`**: values found by a key, like `["apple": 1.20]`. Keys are Integer, String, Symbol, Boolean, Decimal, or an enumerable whose variants hold no values.
  - **`Set<T>`**: values without duplicates, like `Set<String>.empty().with(value = "new")`, with `union`, `intersection` and `difference`.
  - **No hidden rule for repeats**: `list.unique()` drops them on purpose; `to_set()` and `to_map()` give a Result that fails on a repeat (`DuplicateValueError`, `DuplicateKeyError`), and the compiler refuses a key given twice in `["apple": 1.20]`.
  - **Function parameters**: `retry(action: function (attempt: Integer): Result<...>)`, on the functions of a type and in contracts.
  - **Your own generic types**, like `type Page<T> { items: List<T> }` and `enumerable Tree<T> { ... }`, with their functions, functions with their own type parameters, like `map<U>(...)`, and type parameters worked out by the compiler from the arguments or from where the value goes.
  - **`Random`**: secure random values by default, from the system's source: `Random.integer(minimum =, maximum =)`, `Random.decimal(minimum =, maximum =, scale =)`, `Random.boolean()`, `Random.pick(list =)`, `Random.shuffle(list =)`. A range with no value is an `EmptyRangeError`, never swapped or rounded.
- **0.3**
  - **Files, network and console input**, as built-ins the capability analysis finds and tests can fake: `File.read(path =)`, `File.write(path =, content =)`, `Http.get(url =)`, `Http.post(url =, body =)`, `Tcp.connect(host =, port =)`, `Smtp.send(server =, message =)`, `Input.read_line()`.
  - **JSON**: `response.json<Book>()`.
  - **Constraints on type parameters**: saying what a `T` must allow, like being compared or implementing a contract, so generic code can call its functions.
  - **`Bytes`**: raw data, for files and HTTP bodies.
  - **`Random.bytes(length =)`**, with `Bytes`, and fakes for `Random` in tests, to fix the values.
- **0.4**
  - **Dates and times**: `Date`, `Time`, `Instant` and `Duration`, with the current time given by a `Clock` built-in that tests can fake.
  - **Any comparable value as a Map key or a Set value**, like a type of yours, perhaps through a contract.
- **1.0**
  - **The `vex` command**: `vex run`, `vex build --os linux`, `vex todo` (replacing `vexc --todos`), and a standard project layout.
  - **A language server**, for every editor: errors as you type, the type of a value on hover, going to a definition, and completion.
  - **Breaking change detection**: a command that compares the public types and functions between two commits, and says whether the new version breaks the code using it.
  - **A garbage collector**, to free memory while a program runs.
  - **Parallelism**, safe since values never change.
- **2.0**
  - **The `javascript` platform**: compiling Vex to JavaScript, to run in browsers and on Node.js, with built-ins suited to the browser, like the page and network requests.
- **?** (to discuss, no version yet)
  - **Repeating indefinitely**: Vex has no loop keyword, and lists are handled with `map`, `filter` and `aggregate`. Some programs must run until they are stopped, like a server waiting for requests, or a program that checks something every minute. How to write that safely is still to design.
  - **Packages**: using code from other projects, without a central registry to host. Ideas to discuss:
    - a package comes from GitHub, or from any address that gives a folder;
    - versions follow [semantic versioning](https://semver.org), always;
    - an app freezes the exact version of everything it uses, a package can accept a range of versions;
    - a `vex outdated` command lists the newer versions available.
  - **Permissions**: a program saying what it may do, like `platform console allow(file_reader = "./invoices", http = "api.stripe.com")`, checked against what the capability analysis finds, and while running for paths and addresses built by the program.
  - **Modules with one level only**: every file of a project starts with `module app`, with no folders like `app.geography`. Since a name is already declared once per project, folders only sort files, and type names become the only way to tell things apart.

[Back to summary](#summary)
