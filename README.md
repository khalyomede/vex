# Vex

The programming language for humans that like to sleep at night.

## Summary

- [About](#about)
- [Installation](#installation)
- [Documentation](#documentation)

## About

Vex is designed for mission-critical apps and developpers that care about type safety.

The syntax should feel modern, yet secure enough to trust the compiler a compiled program will never crash unexpectedly.

Vex concept is that everything is represented by a type. From an HTTP `Request` to a `File` or a `Boolean`, every types have their own functions.

Here is how the language designed evolved. Every Vex program starts with a "main.vex" file.

```go
log("Hello world")
```

Functions are never called without a type. We want the log to be attach to the concept of "output".

```go
Output.log("Hello world")
```

Every types must be imported.

```go
from vex import Output

Output.log("Hello world")
```

As we want to run this program in a console, we must specify the platform.

```go
platform console

from vex import Output

Output.log("Hello world")
```

All console program must return a code.

```go
platform console

from vex import Output

Output.log("Hello world")

return 0
```

As logging is a non-blocking I/O operation, we shall await for its result.

```go
platform console

from vex import Output

await Output.log("hello world")

return 0
```

As logging can fail (for example if the program is interrupted midway, or if the disk space is insufficient), we shall handle these errors explicitly. We take opportunity of handling the outcome of the log to return a code that corresponds to the success state of this operation.

```go
platform console

from vex import Output
from vex import Result

return match await Output.log("Hello world") {
    Result.Ok -> 0
    Result.Error -> 1
}
```

Lastly, all function calls must specify the name of the parameters, for maximum readability.

```go
platform console

from vex import Output
from vex import Result

return match await Output.log(message = "Hello world") {
    Result.Ok -> 0
    Result.Error -> 1
}
```

Vex is well suited for programs like:

- Web APIs & server-side rendered web apps 
- Command line tools
- Scheduled tasks & queue workers
- ...

Here are the key main elements that defines Vex:

- **Immutability**: Variable cannot be modified, copy a variable and apply changes instead
- **Explictness**: All errors must be handled explicitly 
- **Auto freed memory**: Memory safety is guaranteed (using a "garbage collector") so you do not have to handle memory management, freeing memory manually, nor complicated "ownership" behavior yourself
- **Parallel memory safety**: As Vex forbid mutations, parallel programs in Vex are not subject to memory leak nor memory related issues.

Vex programs provides safer outcome, at the price of speed.

## Installation

_Coming in soon._

## Documentation

- [Hello world](#hello-world)
- [Commands](#commands)
- [Comments](#comments)
- [Variables](#variables)
- [Types](#types)
- [Enumerables](#enumerables)
- [Unions](#unions)
- [Contracts](#contracts)
- [Operators](#operators)
- [Examples](#examples)

### Hello world

Here is how to print "Hello world" in the console.

```go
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

Once you followed the [Installation](#installation) instructions, you can use the `vex` command line tool to interact with Vex programs.

- [run](#run)
- [build](#build)

#### run

Vex programs can be interpreted so you can verify their output before compiling them for production.

```bash
khalyomede my-project % vex run main.v
hello world
```

#### build

Vex programs must be built to run on the [platform](#platform) of your choice.

For example, here is how to compile a program to be run in the console of a Linux computer.

```go
platform console

from vex import Output
from vex import Result

return match await Output.log("Hello world") {
  Result.Ok -> 0
  Result.Error -> 1
}
```

```bash
khalyomede my-app % vex build --os linux main.v
khalyomede my-app % ls
main.vex
main
khalyomede my-app % ./main
Hello world
```

### Comments

Comments allow you to document your code. Only lines starting with `//` are considered comments.

```go
// This line is a comment.
// Comments can be spanned over multiple lines.
```

### Variables

Variables hold a value to be reused elsewhere. They must use a "camel case" casing.

```go
variable text: String = "Hello world"
```

### Types

Types represents concepts in your code. An HTTP `Request`, a `File`, a `Boolean`, etc...

- [Boolean](#boolean)
- [String](#string)
- [Integer](#integer)
- [Array](#array)
- [Maybe](#maybe)
- [Result](#result)

#### Boolean

Booleans represent True or False values.

```go
from vex import Boolean

variable conditions_accepted: Boolean = Boolean.True
```

Booleans are what we call an `Enumerable`. Booleans values accept either `True` or `False`. As they are enumerables, they can use the `match` operator to verify their value at runtime.

```go
from vex import Boolean
from vex import String

variable conditions_accepted: Boolean = Boolean.True

variable text: String = match conditions_accepted {
    Boolean.True -> "Your account has been created."
    Boolean.False -> "You must accept the conditions before."
}
```

#### String

A string represent a piece of text.

```go
from vex import String

variable first_name: String = "John"
```

#### Integer

Integers are numbers between -2^64 and 2^64. They don't accept floating points.

```go
from vex import Integer

variable max_retries: Integer = 5
```

#### Float

Floats are numbers between -2^64 and 2^64 that accept up to 14 numbers after the decimal point.

```go
from vex import Float

variable grade: Float = 17.79
```

#### List

A list is a special type that takes advantage of a Generic to define the type of item in the list.

```go
from vex import List

variable languages: List<String> = ["rust", "go", "javascript"]
```

#### Maybe

Maybe represent a value that can either be nothing or a value. This is the equivalent of a `null` value in other language.

```go
from vex import Maybe
from vex import String

type Book {
    title: String
}

variable first_book: Maybe<Book> = Maybe.Some(Book(title = "Real World OCaml"))
variable second_book: Maybe<Book> = Maybe.None()
```

#### Result

A result represent an operation that succeeded or not.

```go
from vex import HttpError
from vex import HttpNotFound
from vex import Result
from vex import String
from vex import HttpStatus

variable home_page: Result<String, HttpError> = Result.Ok("<h1>Hello world</h1>")
variable unknown_page: Result<String, HttpError> = Result.Error(HttpError(status = HttpStatus.NotFound))
```

### Enumerables

Enumerables represent a value that can only take a fixed list of possibilities.

- [Classic enumerables](#classic-enumerables)
- [Generic enumerables](#generic-enumerables)
- [Matching enumerables](#matching-enumerables)

#### Classic enumerables

Each values are **unique** (at the difference of an [union](#unions)).

```go
union InvoiceStatus {
  Pending
  Sent
  Paid
  Canceled
}   
```

You can match their values using the [match](#match) operator.

```go
union InvoiceStatus {
  Pending
  Sent
  Paid
  Canceled
}
```

#### Generic enumerables

Generic enumerables are values that can take a finite list of possibilities, with each possibilities unique for the use of this enumerable.

For example, the built-in [Result](#result) type is a generic enumerable.

```go
enumerable Result<T, E> {
  Ok(value: T)
  Error(value: E)
}
```

### Matching enumerables

To match an enumerable, use the [match](#operator).

```go
union InvoiceStatus {
  Pending
  Sent
  Paid
  Canceled
}

variable server_invoice_status: InvoiceStatus = InvoiceStatus.Sent

variable message: String = match server_invoice_status {
  InvoiceStatus.Pending -> "Invoice not sent."
  InvoiceStatus.Sent -> "Invoice sent."
  InvoiceStatus.Paid -> "Invoice paid."
  InvoiceStatus.Canceled -> "Invoice aborted."
}
```

### Unions

Unions represent a value that can take a finite list of **existing** types (at the difference of [enumerables](#enumerables)).

- [Classic unions](#classic-unions)
- [Generic unions](#generic-unions)
- [Matching unions](#matching-unions)

Classic unions allow no [generics](#generics) for their possible values.

```go
from vex import String

type MySqlDriver {
  host: String
  user: String
  password: String
}

type SqliteDriver {
  path: String
}

union DatabaseDriver {
  MySqlDriver
  SqliteDriver
}
```

You can test unions' values using the [match](#match) operator.

```go
from vex import String

type MySqlDriver {
  host: String
  user: String
  password: String
}

type SqliteDriver {
  path: String
}

union DatabaseDriver {
  MySqlDriver
  SqliteDriver
}
```

#### Generic unions

A generic union is a value that can take a finite list of values, where each values can hold a [generic](#generics), or a concrete value.

Here is an example of a generic union with one of the possible value holding a concrete value.

```go
from vex import String

type Http {}
type Https {}

type Other {
  name: String
}

union HttpScheme {
  Http
  Https
  Other
}

variable scheme: HttpScheme = Other(name = "facebook") // facebook://...
```

Here is an example of discriminated union using a generic.

```go
type Ok<T> {
  value: T
}

type Error<T> {
  error: T
}

union Result<T, E> {
  Ok<T>
  Error<E>
}
```

#### Matching unions

To match a union, use the [match](#match) operator.

```go
from vex import String

type MySqlDriver {
  host: String
  user: String
  password: String
}

type SqliteDriver {
  path: String
}

union DatabaseDriver {
  MySqlDriver
  SqliteDriver
}

variable database_driver: DatabaseDriver = SqliteDriver("database.sqlite")

variable message: String = match database_driver {
  MySqlDriver -> "MySQL driver used."
  SqliteDriver -> "SQLite driver used."
}
```

### Contracts

Contracts allow you to share behavior across multiple types to ensure they all act the same.

Contracts can enforce properties and functions. All types that implement a contract must follow the exact same name and signature for properties and functions.

Here is the syntax to declare a contract:

```go
contract Logger {
  log(message = String)
}
```

And here is how to implement the contract:

```go
from app import Logger
from vex import File

type FileLogger implements Logger {}

function (logger: FileLogger) log(message: String) {
  // Write to app.log file...
}

type SentryLogger implements Logger {}

function (logger: SentryLogger) log(message: String) {
  // Send HTTP request to Sentry-compatible endpoint...
}
```

### Operators

- [platform](#platform)
- [match](#match)

#### match

Test a value against an [Enumerable](#enumerable), a [Union](#union) (like a [Boolean](#boolean)), a [Tagged union](#tagged-union).

```go
enumerable InvoiceStatus {
  Pending
  Sent
  Paid
}

variable aws_invoice_status: InvoiceStatus = Pending

variable message: String = match aws_invoice_status {
  InvoiceStatus.Pending -> "The invoice has not been generated."
  InvoiceStatus.Sent -> "The invoice has been sent and is awaiting payment."
  InvoiceStatus.Paid -> "The invoice has been paid."
}
```

#### platform

A "platform" is a target where your program will run. For example, here is how to compile your program to be ran in a console on a Linux computer.

```go
platform console

from vex import Output
from vex import Result

return match await Output.log(message = "Hello world") {
  Result.Ok -> 0
  Result.Error -> 1
}
```

### Examples

Learn Vex through concrete examples.

- [Get the content of a file](#get-the-content-of-a-file)
- [Get a book from a JSON API](#get-a-book-from-a-json-api)

#### Get the content of a file

```go
platform console

from vex import File
from vex import Result
from vex import String
from vex import Output
from vex import FileNotFound
from vex import FileLocked

variable file_content: String = match await File.get(path = "package.json") {
    Result.Ok(content: String) -> content 
    Result.Error(exception) -> match exception {
        FileNotFound -> "File not found"
        FileLocked -> "File is locked"
        else -> "Could not get file content"
    }
}

return match await Output.log(file_content) {
    Ok -> 1
    Error -> 0
}
```

#### Get a book from a JSON API

```go
from vex import Integer
from vex import String
from vex import Maybe
from vex import Response
from vex import HttpStatus

type Book {
  id: Integer
  title: String
}

variable book: Maybe<Book> = match await Request.get(url = "https://api.example.com/books/1") {
  Result.Ok(response: Response) => match await response.status() {
    HttpStatus.Ok -> match await response.json<Book>() {
      Result.Ok(book: Book) -> Maybe.Some(book)
      Result.Error -> Maybe.None
    }
  }
  Result.Error -> Maybe.None
}
```