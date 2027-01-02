# Changelog

All notable changes to Vex are written in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and Vex follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html): before 1.0, a version like 0.3 can break programs written for the one before.

## [Unreleased]

### Added

- **`try` at the top level of a program**: `variable text: String = try await notes.content()`. On an error, the program writes its message on the error output, and ends with the exit code 1. A short program no longer needs a `match` inside another for each call that can fail.
- **An `HttpServer` refuses what the pages of other sites send**, with the cookies of their visitors. This attack is called CSRF. A `POST`, a `PUT`, a `PATCH`, a `DELETE` or a WebSocket from the page of a site that is not in its `origins` gets a 403, before your handler. `open_to_every_site = [UrlPath(segments = ["payments", "return"])]` opens some paths to every site, like the page where a bank sends a customer back.
- **Default values**, for a field or a parameter: `size: Integer = 20`. `Page(number = 1)` then has a size of 20. A default is written in the code, so the compiler checks it once, where it is declared. A field missing in JSON, in a form or in a row stays an error.
- **An `HttpServer` made with few settings**: `HttpServer(port = ..., origins = ...)`. It then holds up to 1000 connections, reads bodies of up to 1 MB, and gives 30 seconds to `header_timeout` and to `stop_timeout`.
- **Limits that can be left out**: `within` is then 30 seconds for the `receive` and the `send` of a channel, and 1 hour for the `receive` of a `WebSocket`.
- **A limit on reading the console**: `Input.line(within = Duration(value = 10, unit = DurationUnit.Seconds))`, and the same for the `next` of an `InputReader`. Once it is over, you get a `TimeoutError`. The start of a line typed before the limit is not lost: the next read goes on with it.
- **`Duration.forever()`**, to wait with no limit: `inbox.receive(within = Duration.forever())`.
- **The default values that a call leaves out**, in gray at its end: in the VS Code extension while you hold `Ctrl+Option` on macOS or `Ctrl+Alt` elsewhere, and in any editor that shows the inlay hints of `vexc --lsp`.
- **Autocomplete**, in the VS Code extension and in any editor that uses `vexc --lsp`. It suggests the fields and the functions of a value, the arguments left in a call with their default value, every arm missing in a `match`, the whole function where one is wanted, with its error and its `async`, and names that are not imported yet: choosing one adds its import. It also works while the code around is not finished.
- **`doc`**, to say what something is, just after it: `title: String doc "The title on its cover."`. A type, a field, a function, a parameter, a contract, an enumerable, a variant and a union can have one. It changes nothing in the program, and editors show it on hover.
- **Two types with the same name**, in two folders: `from mcp import Server as McpServer` gives one another name, in this file only. Any import can have another name, those from `vex` too.
- **Hover**, in the VS Code extension and in any editor that uses `vexc --lsp`: with the mouse over a name, how it is declared, with the types of this call, then its `doc`. A field shows its annotations, like `json "firstName"`, also on the argument that fills it. For what is built in, it is the start of its section in the documentation, with a link to the rest.
- **Going to a declaration**, in the VS Code extension and in any editor that uses `vexc --lsp`: `Cmd+click`, `Ctrl+click` or `F12` on a name opens the line that declares it, in any file of the project. It works on your types, functions, fields, variants, arguments and variables.
- **An extension for Zed**, in `editors/zed`: highlighting, every error as you type, autocomplete, hover, going to a declaration, default values and formatting. Docker Compose builds it, so you do not need Rust.
- **Every syntax error at once**: a missing `)` no longer hides the mistakes after it, in the same function, in the rest of the file or in the other files of the project. Each mistake is shown once, and 20 at most for each file. VS Code and other editors underline them all too.
- **A type that does not exist is shown with the missing imports**: `Unknown type 'Book'` no longer waits until every import is there, in every file of the project.
- **The bracket that is never closed**: a missing `}` is now shown where its `{` is, instead of an error about the function that comes after.
- **Dates and times**: `Clock.now()` gives an `Instant`, and a `Timezone` tells what a calendar and a clock show there: a `Date`, a `Time`, or both in a `DateTime`. The rules of every timezone come with `vexc`, and a program only holds those it names.
- **Days, weeks, months and years**: `date.plus(value = Period(value = 1, unit = PeriodUnit.Months))`. One month after 31 January is an error holding both 28 February and 1 March, and a time that the clocks jump over, or show twice, is one too. Vex never chooses for you.
- **Dates and times as texts**, in ISO 8601: in `"${...}"`, in JSON, and with `to_date()`, `to_time()`, `to_date_time()` and `to_instant()`.
- **`DurationUnit.Microseconds`**, for a pause or a limit shorter than a millisecond.
- **Durations added and taken away**: `pause.plus(value = ...)` and `pause.minus(value = ...)`.
- **Durations and file sizes inside `"${...}"`**: `1 min 30 s`, `1.5 MB`.
- **`Clock.stopwatch()`**, to measure how long something takes. The time does not depend on the clock of the computer, which can be corrected at any time.
- **`https://` and `wss://`** in `HttpRequest` and `WebSocketRequest`. The certificate of the server is always checked, against those that the computer trusts.
- **`Tls`**, to trust other certificates: `HttpRequest(..., tls = tls)`, with `Tls.trusting(certificates = ...)` for yours. `tls` is `Tls.system()` when it is left out: those of the computer.
- **`Tcp`**, to speak any protocol: `Tcp(url = "tcp://localhost:6379".to_url()).connect(within = ...)` gives a `TcpConnection` that sends and receives `Bytes`. It can wait for a number of bytes, or up to a byte like the end of a line, and `secure` starts TLS, also in the middle of a connection. It closes after its last use.
- **`Port`**, a number from 1 to 65535. One written in the code is checked by the compiler, and `Port(value = number)` gives a `Result` for the others. `HttpServer` takes one, and so does a `Url`, so a wrong port is found where it comes in, not when the program connects.
- **`Url`**, for a request, a WebSocket, `origins`, a `Tcp` and a `PostgreSqlConnection`. It is made from its parts, and what it does not need is left out: `Url(scheme = UrlScheme.Https, base = "example", domain = Maybe.Some(value = Domain.Com))`. `Domain` has the 1,435 domains of IANA, so `Domain.Con` does not compile. A whole URL is read from a text. One written in the code, like `"https://example.com/books".to_url()`, is checked by the compiler, and `text.to_url()` gives a `Result` for the others. Its functions write the values of your program the way a URL needs, so a value cannot change the request: `url.with_query(values = ["title": "Dune&author=Herbert"])` sends one title. `with_path`, `with_port` and `Url(...)` do the same, and `scheme`, `host`, `port`, `path` and `query` read a URL.
- **Texts read while compiling**: `"1990-02-28".to_date()` gives a `Date`, with no `Result` to handle, and `"1990-02-30".to_date()` does not compile. The twelve functions that read a text do it when the text is written in the code: `to_url`, `to_date`, `to_time`, `to_date_time`, `to_instant`, `to_timezone`, `to_path`, `to_integer`, `to_float`, `to_decimal`, `parse_hex` and `parse_base64`. The message says what is wrong in the text.
- **`UrlPath`**, the path of a URL, made from its segments: `UrlPath(segments = ["books", title])`. A value always stays one segment, so a link leads where your code says: a `/` in a title is written `%2F`. A mistake written in the code, like `["books/new"]`, does not compile. `segments()` gives the plain texts back, and `starts_with` compares whole segments, so `/bookshop` does not start with `/books`. `request.path()` and `url.path()` give one, `with_path` and `open_to_every_site` take one.
- **Numbers in `Bytes`**: `bytes.integer_at(...)` reads a number written on 2, 4 or 8 bytes, and `number.to_bytes(...)` writes one. The format and the order of the bytes are always said, like `IntegerFormat.Unsigned32` and `ByteOrder.BigEndian`.
- **Parts of `Bytes`**: `slice` takes one, `position_of` finds one byte or several in a row, `xor` combines two values, and `text.parse_hex()` reads what `to_hex` writes.
- **`Bytes` put together from many parts**: `append` adds to them in place when nothing else uses them, instead of copying them each time. On a Mac, 800 parts of 64 KB take 6 ms instead of 2.6 s, and 100,000 parts of 10 bytes take 0.7 ms instead of 0.76 s. They grow in place with `--run` and in the playground too.
- **`Bytes` written to files**, like a photo sent to an `HttpServer`: `file.create_from_bytes(bytes = request.body())`. `overwrite_from_bytes` and `append_bytes` go with it, and a `FileWriter` has an `append_bytes` too. They follow the rules of `create`, `overwrite` and `append`, with the same errors.
- **Forms, with the files they send**: `request.form<Upload>()` reads what a page sent into a type of yours, like `request.json<Book>()`. A `FormFile` holds a file, and the other fields can be texts, numbers, dates, enumerables, boxes to check and others, each also in a `Maybe` or a `List`. A `FormError` says what is wrong. `name: String form "full-name"` gives the name of a field in the page, when it is not the one of your type.
- **SHA-256**: `bytes.to_sha256()` gives the 32 bytes that stand for any data, to see whether it changed. It needs no OpenSSL, and also works in the playground. On a Mac, 64 MB take 0.14 s.
- **Signatures**: `bytes.to_hmac_sha256(key = ...)` signs a message with a secret key, to check a webhook for example. `equals` on two `Bytes` now always reads them to the end, so its time does not help anyone to guess a signature.
- **Base64**: `bytes.to_base64(format = ...)` writes any bytes as a text, and `text.parse_base64(format = ...)` reads it. The form is always said: `Base64Format.Standard`, or `Base64Format.Url` for URLs and tokens. Reading skips nothing: a space or a line break is an error. On a Mac, 64 MB take 20 ms each way.
- **`Secret<T>`**, for a value that must not leak, like a password: `Secret(value = password)`. It does not go inside `"${...}"` or in JSON, and only `secret.reveal()` gives what it holds. Comparing two always reads them to the end, and a compiled program fills their memory with zeros after their last use.
- **An enumerable or a union with one variant**: a program can start with one, and get the others later, without changing its signatures. Two were needed before.
- **Generic unions**: a union can have type parameters, like `union Tree<T> { Leaf<T>  Branch<T> }`, and hold a generic type, like `Page<String>`. An arm names the type alone: `Leaf -> ...`. A value whose field is `Nothing` is made without it, like `Accepted()` for an `Accepted<Nothing>`.
- **SQL queries that the compiler checks**: a table is a type, like `SqlTable<Book>`, and `books.pages` is one of its columns. A misspelled column, a value of another type or a condition about another table does not compile. `select()`, `insert`, `update()` and `delete()` make the queries, and `sql()` shows their text. The values stay apart from it, which prevents SQL injection.
- **PostgreSQL**: a `PostgreSqlConnection` runs these queries. `connection.query(...)` reads the rows into a type of yours, and `connection.execute(...)` gives how many rows changed. The columns are checked against the type, and nothing is converted: a `null` needs a `Maybe`. Tasks share up to `max_connections` connections, with TLS when you give a `Tls`, and every query has a limit. The password never goes through the network. PostgreSQL 15 to 19 are supported.
- **Transactions**: `connection.transaction(within = ..., with = ...)` runs several queries that all happen, or none. The function given ends with a `SqlCommit` or a `SqlRollback`, each with a value of yours, so neither can be forgotten. `connection.commit_all(...)` is shorter, when only an error of the database undoes everything. The first error ends the transaction, and committing after it is an error, instead of being undone without a word.
- **SQLite**, a database in one file, with no server to run. `Sqlite(path = ...)` says where the file is, then `create()` makes it, and `open()` opens one that exists. Both give a `SqliteConnection`, and so does `Sqlite.in_memory()`, which suits a test. It runs the same queries as a `PostgreSqlConnection`, with `query`, `execute`, `transaction` and `commit_all`. The other tasks go on during a query, and one that is late changes nothing.
- **The name of a column**, on a field, when it is not the name of the field: `pages: Integer sql "page_count"`.
- **A chain of calls in an argument** keeps its lines with `vexc --format`, when the arguments are one per line.
- **`String.line_break()`**, `String.tab()` and `String.carriage_return()`, for a line break or a tab in any text: `lines.join(separator = String.line_break())`. A backslash is still a plain character, so `"C:\notes"` stays a path.
- **Redirects**, for a request that asks for them: `request.with_redirects(maximum = 5)`. When following one would change your request, or send a password or a cookie to another server, you get a `RedirectError` that says so.
- **`each`**, to do something for each item of a list, like writing a line: `await lines.each(with = async function (line: String): Result<Nothing, OutputError> { ... })`. It stops at the first error and gives it back, so no error is lost. It replaces a loop with an index and `return again`.
- **The index of the item**, in `map`, `filter`, `find`, `aggregate` and `each`: `names.map(with = function (name: String, index: Integer): String { ... })`. It comes last, is counted from 0, and a function that does not need it leaves it out.
- **A name for each error, and a link to the documentation about it**: `error: missing_arm`, then the message, then the address of the section that explains it. A name does not change when the message does, so it can be searched for. In VS Code and in the playground, the name opens the section. [All the names](spec/0035-named-errors.md#the-names).
- **The standard library has its own page**, [STANDARD_LIBRARY.md](STANDARD_LIBRARY.md), with the functions of every built-in type. It was the section "API" of the README, which was too long for GitHub to show its end.

### Changed

- **The errors of `vexc` have another shape**: after the line `main.vex:7:8`, a line starts with `error:`, then one with `message:`, and most often a last one with `documentation:`. This only matters to a script that reads them. Many messages are also written another way, as their sentences have no colon any more.
- **A module is its folder, and `app` is gone**: `geography/Longitude.vex` starts with `module geography` instead of `module app.geography`, and is imported with `from geography import Longitude`. A program has no `module` line any more, unless it is in a folder, like a test. A module can no longer be next to the program, nor in the folder of another module. To update a project:
  1. Move the modules that are next to the program into a folder. Named `app`, their imports do not change.
  2. Move the folders that are inside another one next to the program: `geography/units` becomes `units`.
  3. Run `vexc --format main.vex`, then the same for each test. It rewrites the `module` lines and the imports.
- **`Output`, `Input`, `Random` and `Clock` cannot be the name of a type any more**, like every other built-in: rename yours.
- **`duration.to_microseconds()` replaces `to_milliseconds()`**, which would now drop digits. Divide it by 1,000 to get milliseconds.
- **`size.to_string()` replaces `size.to_text()`** on a `FileSize`. The text is the same.
- **The longest `Duration` is 292,000 years**, instead of 292 million.
- **An `HttpServer` takes a `Port`**: write `port = Port(value = 8080)` instead of `port = 8080`. A `ServeError` still has an `AddressError`, which now only means that the address cannot be used.
- **An `HttpServer` needs `origins`**, the sites whose pages can send something to it, your own site too: `origins = ["https://example.com".to_url(), "http://localhost:8080".to_url()]`. A server that only programs call takes `origins = List<Url>()`. Without your own site in the list, its forms and its `POST` get a 403.
- **`HttpResponse.websocket` has no `origins` any more**: move them to the `HttpServer`. A request without them in the list now gets its 403 before the handler.
- **A `Path` is made from its segments**, like a `UrlPath`: `Path(segments = ["src", "main.vex"])` instead of `Path(value = "src/main.vex")`. The compiler gives the new text for each line to change.
  - `/etc/hosts` is `Path.absolute(segments = ["etc", "hosts"])`, and `/` is `Path.root()`.
  - With a value known only while the program runs, like `Path(segments = ["photos", name])`, it gives a `Result`. The value has to be a name: a `/`, `.` or `..` in it is an `InvalidPathError`, so it never leads out of the folder that your code says.
  - `Path(segments = names)` replaces `Path.from_parts(parts = names)` and `names.to_path()` on a list. `text.to_path()` still reads a whole path.
  - `path.join(segment = ...)` replaces `path.join(part = ...)`, and also refuses a value that is `.` or `..`.
- **`request.path()` gives a `UrlPath`**, no longer a `String`. The compiler shows each line to change, and most often what to write:
  - `path.equals(value = "/hello")` becomes `path.equals(value = UrlPath(segments = ["hello"]))`;
  - `path.starts_with(value = "/books/")` becomes `path.starts_with(value = UrlPath(segments = ["books"]))`, which is true for `/books` too;
  - `path.split(separator = "/")` becomes `path.segments()`, where the first segment is at the index 0, no longer 1.

  `"${path}"` now gives the path as it is in a URL, `/caf%C3%A9` instead of `/café`, so nobody can add a line to your logs with a `%0A`. The book `AC/DC`, asked with `/books/AC%2FDC`, is now one segment.
- **`to_integer`, `to_float`, `to_decimal` and `to_path` give the value when the text is written in the code**, no longer a `Result`. `match "12".to_integer() { ... }` does not compile any more: write `12`, or put the text in a variable to read it while the program runs.
- **An `HttpRequest`, a `WebSocketRequest` and `origins` take a `Url`** instead of a `String`: write `url = "https://example.com/books".to_url()`. A text with a value inside, like `"https://example.com/${id}"`, becomes `"https://example.com".to_url().with_path(path = UrlPath(segments = [id]))`.
- **A wrong URL is seen where it is made**, no longer when it is sent. So `HttpError` and `WebSocketConnectError` have a `UrlSchemeError` instead of an `InvalidUrlError` and an `InvalidWebSocketUrlError`: the URL is right, but starts with the wrong thing, like `ws://` in an `HttpRequest`. Written in the request itself, such a URL does not compile.
- **`origins` are compared by their scheme, their host and their port**. `https://example.com:443` is now the same as `https://example.com`. `"null"` is no longer accepted: any site can make its page send it.
- **New built-in names**: `Date`, `Time`, `DateTime`, `Instant`, `Period`, `PeriodUnit`, `Month`, `Weekday`, `Timezone`, `Stopwatch`, `Tls`, `Port`, `InvalidPortError`, `Url`, `UrlPath`, `UrlScheme`, `Domain`, `UrlSchemeError`, `FormFile`, `FormError`, `FormContentTypeError`, `FormSyntaxError`, `FormNotUtf8Error`, `FormMissingFieldError`, `FormDuplicateFieldError`, `FormTypeError`, `FormValueError`, `Tcp`, `TcpConnection`, `TcpConnectError`, `TcpError`, `ConnectionBusyError`, `RedirectError`, `IntegerFormat`, `ByteOrder`, `Base64Format`, `Secret`, `DifferentLengthsError`, `SqlTable`, `SqlColumn`, `SqlCondition`, `SqlFilter`, `SqlOrder`, `SqlLimit`, `SqlUpdate`, `SqlQuery`, `SqlChange`, `SqlDirection`, `SqlValue`, `PostgreSqlConnection`, `PostgreSqlQueryError`, `PostgreSqlExecuteError`, `SqlLoginError`, `SqlUniqueError`, `SqlQueryError`, `SqlRowError`, `PostgreSqlTransaction`, `PostgreSqlTransactionError`, `SqlTransactionOutcome`, `SqlCommit`, `SqlRollback`, `SqlTransactionEndedError`, `Sqlite`, `SqliteTransaction`, `SqliteOpenError`, `SqliteQueryError`, `SqliteExecuteError`, `SqliteTransactionError`, `SqliteBusyError`, `NotADatabaseError`, and the errors of dates and times and of TLS. A type of yours with one of these names needs another one.
- **An arm can no longer hide an error**: when `Result.Ok` or `Maybe.Some` holds a `Result` or a `Maybe`, also inside a list, a set, a map or a `Secret`, the arm must name it and read it. Before, `Result.Ok -> ...` compiled, and the error inside was lost. It is often a task with a limit: write `Result.Ok(ended: Result<Nothing, OutputError>) -> match ended { ... }`.
- **`length()`, `is_empty()`, `keys()` and `has()` no longer count as reading a list or a map** that holds `Result`s or `Maybe`s, since they look at none of them. `written.is_empty()` alone hid that no line was written. Look for an error with `find`, handle each `Result` with `map`, or read the values of a map with `get` or `values()`. To count the errors, choose them with `filter` first: what it gives can be counted.
- **A parameter that holds a `Result` or a `Maybe` must be read**, like a variable, also in a function without a name: read it, or remove it. A function that a contract asks for keeps its parameters. When one changes nothing, `Maybe.Some` and `Maybe.None` can share an arm. A parameter only given to the next round of `return again` is not read, nor one that two functions only give to each other.
- **A type cannot keep a `Result` in a field**, also inside a list, a map or a `Maybe`, since nothing made sure that its error was handled. Handle it before making the value, and keep what comes out of it: the value, a `Maybe`, or a union with a type that holds the error. `Box<Result<...>>` does not compile either. A field can still hold a function that gives a `Result`.
- **A generic function cannot lose a `Result` or a `Maybe`**: a parameter that holds a `T` is used, or removed. A function that only counts its `T`, or hides it in an arm, still works for books or texts, but a call that gives it a `Result` or a `Maybe` does not compile: handle it first, and give what comes out of it.
- **`entry.key` no longer counts as reading an entry** whose value is a `Result` or a `Maybe`. Read `entry.value` too. The key is enough when `find` or `filter` chose the entry, since their function read the value.
- **Reading the console waits for 1 minute**, no longer forever, so a program that nobody answers ends. When more than a minute can pass between two lines, like with `tail -f notes.txt | ./main`, write `within = Duration.forever()` in `Input.line` or in the `next` of an `InputReader`.
- **`InputError` has one more error**, `TimeoutError`. A `match` with an arm for each error needs it.
- **Building `vexc` needs OpenSSL 3**: `libssl-dev` on Debian and Ubuntu, `openssl@3` with Homebrew on a Mac. A program needs it too when it sends an `HttpRequest`, opens a `WebSocketRequest`, connects a `Tcp`, has a `PostgreSqlConnection` or calls `Tls.trusting`, also where it runs. A program that is only a server does not.
- **Building `vexc` needs SQLite 3.39 or newer**: `libsqlite3-dev` on Debian and Ubuntu, and nothing to install on a Mac. A program needs it too when it opens a `Sqlite`, also where it runs. The SQLite of Ubuntu 22.04 is too old.
- **`HttpError` and `WebSocketConnectError` have more errors**: `CertificateError`, `TlsProtocolError` and `ConnectionLostError`, and `RedirectError` for `HttpError`. A `match` with an arm for each error needs the new ones.
- **`Integer` and `String` have new functions**: `to_month` and `to_bytes` for `Integer`, `to_date`, `to_time`, `to_date_time`, `to_instant`, `to_timezone`, `parse_hex` and `parse_base64` for `String`. A function of yours with one of these names needs another one.

### Fixed

- A parameter that holds a function can be given to a generic function whose call is read at once, by a `match` or a `try`. This did not compile, and the call had to go in a variable first.
- On a Mac, a text of more than 2 GB can be written to a file. It failed with an `UnknownFileSystemError`.
- With `vexc --run` and in the playground, sleeps and limits no longer follow the clock of the computer. When it was corrected, they could end too soon or too late. Compiled programs were already right.
- A WebSocket no longer loses someone who still answers, after a computation longer than `ping_every` kept the program busy. The ping was sent late, and the connection cut without waiting for the answer. The other side now has `ping_every` to answer, counted from the ping.
- In a compiled program, `next` on an `InputReader` that already has its line gives it at once. It waited for one more line to come. `--run` was already right.
- In a compiled program, when several tasks read the console, none waits for a line that another task has already taken from the system. It went on only when more came, or at the end of the input. `--run` was already right.
- On a Mac, a compiled program sees the end of its input when it is a named pipe, made with `mkfifo`. It waited forever, and never gave a last line with no line break. `--run` was already right.
- On a Mac, a compiled program that writes to a full named pipe gets a `BrokenPipeError` when the program that reads it stops. It waited forever. `--run` was already right.

## [0.3.0] - 2026-12-27

With 0.2, a Vex program could compute and print. With 0.3, it can be a real service: it reads and writes files, speaks JSON, runs many tasks at once, serves HTTP and WebSockets, and frees its memory as it goes.

This version breaks programs written for 0.2: see "Changed" and "Removed". The compiler points at each place, and most messages say what to write.

Times are the best of five runs, on Linux in Docker, on an ARM processor, with GCC.

### Added

- **Memory freed as the program goes**, by reference counting: no garbage collector, no pause, and nothing to write in the code. Lists, maps and sets grow in place when nothing else uses them. Adding 20,000 items to a list one by one takes 0.3 ms and 1.2 MB, instead of 219 ms and 1,535 MB. Adding 5,000 entries to a map takes 0.3 ms and 3.2 MB, instead of 46 ms and 669 MB.
- **Loops of any length**: `return again` runs a function that calls itself as a loop, in constant memory.
- **Files and folders**: `Path`, `File` and `Directory`, with one union of errors per function. `LineReader` and `FileWriter` read and write a large file line by line.
- **Console input**: `Input.line()` and `Input.lines()`.
- **JSON**: `text.parse_json<Book>()` and `book.to_json()` read and write JSON straight from your types. An error says where, like `$.books[2].title`. Unions have no JSON form yet. On a Mac, two functions that keep calling each other and read a type with `parse_json` each time can stop too early: use `return again` in one function instead.
- **Tasks**: `spawn` starts one, `await` gives its result, and a program that could lose one does not compile. All tasks share one thread, so a long computation with no `await` keeps the others waiting.
- **Channels**: `Channel<T>` and `Sender<T>` send values between tasks.
- **Time limits**: `within = ...` limits how long a program waits, and gives a `TimeoutError`.
- **Stopping cleanly**: Ctrl-C, SIGTERM and SIGHUP stop every task, and free everything.
- **An HTTP server**: `HttpServer`, with limits on connections, body sizes and times. When it stops, it lets the requests in progress finish. No client can block it with the way it writes a request. It speaks plain HTTP: put a proxy such as nginx or Caddy in front for HTTPS.
- **An HTTP client**: `HttpRequest(...).send(...)`, for plain HTTP addresses.
- **WebSockets**, for servers and for clients (`ws://`), and `WebSocketRoom` to send a text to everyone. A room holds a fixed number of texts, so one slow reader cannot fill the memory.
- **New built-in types**: `Bytes` for raw data, `Duration` and `FileSize`, always with their unit.
- **New built-in functions**: `Clock.sleep` and `Random.bytes`.
- **Numbers with underscores**, like `1_000_000`.
- **A `match` can stand alone**, with `Nothing` in the arms that have nothing to do.
- **More places for type parameters**: `new`, and your functions on built-in types, can have their own.
- **A language server**, `vexc --lsp`. The VS Code extension uses it to show errors as you type, and to format.
- **Every error at once**, with "Did you mean ...?" for a mistyped name. A file that does not read as Vex still stops at its first syntax error.
- **`vexc --quick`**, to compile sooner while you work: a small program takes 49 ms, instead of 67 ms without it. 0.2 took 31 ms.
- **`CC` chooses the C compiler**, like `CC=clang vexc main.vex`.
- **Faster random numbers**: a million take 19 ms, instead of 208 ms.
- **The playground** runs tasks, takes input, and has a Stop button.

### Changed

- `add`, `subtract`, `multiply` and `divide` are now `plus`, `minus`, `multiplied_by` and `divided_by`, on `Integer`, `Float` and `Decimal`.
- Empty lists, maps and sets say what they will hold: `List<String>()`, `Map<String, Integer>()` and `Set<String>()`, instead of `[]`, `[:]` and `Set<String>.empty()`.
- A stored `Result` or `Maybe` must be read, for example with a `match`.
- A value that an arm names must be used: write `Result.Error -> 0` when the error is not needed, instead of `Result.Error(error: DivisionError) -> 0`.
- An arm that names a type of a union no longer names its value: write `Rgb -> color.red`, with the value in the variable `color`, instead of `Rgb(rgb: Rgb) -> rgb.red`.
- A function whose last step calls itself says so: `return again rocket.countdown(...)`, instead of `return rocket.countdown(...)`.
- A constructor given an `Entry(...)`, an empty set or a `Result.Ok(...)` written in the code gives its value, not a `Result`: remove the `match` or the `try` around it.
- The names of types have no `_`: `BookA`, instead of `Book_a`.
- The names of the new built-in types, like `File`, `Path`, `Line`, `Task` or `Stop`, can no longer be used for your own types.
- Building `vexc` needs OCaml 5.5 or newer, and the command is now `ocaml src/build.ml`. With Docker Compose, run `docker compose build --no-cache ocaml`.

### Removed

- `value_or`, `or_error` and `equals` on a `Maybe`: read it with a `match`.

### Fixed

- A type that holds itself through a generic one, like `next: Box<Node>`, gets a clear message, instead of an error in the generated C.
- A generic type that holds itself with a larger type each time no longer makes the compiler run without end: it gets a clear message.
- Two types that point to each other through a list, like a `Person` with houses and a `House` with an owner, compile.
- A `new` that calls `unique()` on values written in the code is no longer refused with "takes too long".
- A function without a name can use a variable whose type was narrowed by the arm it is in.
- A `to_string` with a type parameter of its own gets a clear message, instead of an error in the generated C.
- A compiled program that calls itself too deeply says so and ends with 2, instead of a segmentation fault.
- `vexc --run` calls the `equals` that the type of an error declares, instead of crashing.
- `Output.log` gives an error with `vexc --run` when the output cannot be written, like on a full disk, instead of crashing.
- `vexc --format` writes a new file, then renames it, so a full disk loses nothing.
- Messages show an unexpected character such as `é` whole.

### Security

- Maps and sets use SipHash with a random key, so nobody can choose keys that slow a program down.
- A compiled program without memory left ends with 134 and no longer by a signal, so the system saves no file of what it held in memory.

[Unreleased]: https://github.com/khalyomede/vex/compare/0.3.0...HEAD
[0.3.0]: https://github.com/khalyomede/vex/compare/0.2.0...0.3.0
