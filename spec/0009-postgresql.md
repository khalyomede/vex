# 0009: `PostgreSqlConnection`

- **Version**: 0.4
- **Status**: done
- **Needs**: [0001](0001-dates-and-times.md), [0003](0003-tls.md), [0004](0004-tcp.md), [0005](0005-bytes-functions.md), [0007](0007-hmac.md), [0008](0008-base64.md), [0034](0034-secret.md), [0054](0054-sql-queries.md), [0068](0068-generic-unions.md)
- **Changed by**: [0073](0073-url-from-its-parts.md), where a `PostgreSqlConnection` takes a `Url` instead of a host and a port

## Why

A service needs to keep its data. PostgreSQL is the database most of them can start with.

## What it looks like

```typescript
type Book {
  title: String
  pages: Integer
}

type Library {
  connection: PostgreSqlConnection
  books: SqlTable<Book>
}

async function (library: Library) long_books(minimum: Integer): Result<List<Book>, PostgreSqlQueryError> {
  return await library.connection.query(
    query = library.books
      .where(condition = library.books.pages.is_greater_than(value = minimum))
      .order_by(column = library.books.title, direction = SqlDirection.Ascending)
      .select(),
    within = Duration(value = 5, unit = DurationUnit.Seconds)
  )
}

async function (library: Library) add(book: Book): Result<Integer, PostgreSqlExecuteError> {
  return await library.connection.execute(
    change = library.books.insert(row = book),
    within = Duration(value = 5, unit = DurationUnit.Seconds)
  )
}

variable connection: PostgreSqlConnection = PostgreSqlConnection(
  host = "localhost",
  port = 5432,
  database = "library",
  user = "librarian",
  password = Maybe.Some(value = Secret(value = "secret")),
  tls = Maybe.None,
  max_connections = 10
)
```

## API

<!-- skip -->
```typescript
type PostgreSqlConnection {
  host: String
  port: Integer
  database: String
  user: String
  password: Maybe<Secret<String>>
  tls: Maybe<Tls>
  max_connections: Integer
}

async function (connection: PostgreSqlConnection) query<T>(query: SqlQuery<T>, within: Duration): Result<List<T>, PostgreSqlQueryError>
async function (connection: PostgreSqlConnection) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, PostgreSqlExecuteError>
```

`query` reads rows into a type of yours. `execute` gives how many rows changed.

The queries, the changes and their values are those of [0054](0054-sql-queries.md), which is done.

## Rules

- **The type of the rows is the one of the query**: a `SqlQuery<Book>` gives a `List<Book>`.
- **Columns go to the fields of the same name**, like in JSON, or of the name that `sql "..."` gives to the field. A field with no column is an error, and so is a `null` for a field that is not a `Maybe`. A column with no field is ignored.
- **Two columns with the same name are an error**, as a join can give: none is chosen in silence.
- **The columns are checked before the rows**, so a query that finds nothing still shows a mistake in its type.
- **Nothing is rounded or converted**: a `numeric` read into a `Float`, or a number too large for an `Integer`, is an error. See [the types of the columns](#the-types-of-the-columns).
- **The time of the connection is in UTC**, so a moment is always read the same way. A `current_date` written in a text is then the day in UTC.
- **A `returning()` whose row does not fit its type** is an error, but the change is made. In a transaction, it is undone.
- **Making a `PostgreSqlConnection` connects to nothing.** The first query does, so connecting is not a step of its own.
- **It keeps up to `max_connections` open**, and shares them between tasks. When all are busy, a query waits for its turn, inside its `within`. The number is written in the code, like the one of an `HttpServer`, and is at least 1.
- **A connection that the server closed is not used again.** Before each query, the client looks whether it is still open, which needs no message to the server, and opens another one if not. So a server that starts again does not make the next queries fail.
- **A query that was sent is never sent again.** When the connection is lost, or `within` is over, before the answer to an `execute`, nobody knows whether the change was made. The documentation says so.
- **It is always the same one**, wherever it goes: in a field, a function or a task, like a `WebSocketRoom`.
- **A query past its limit is cancelled** on the server too, and its connection is closed. The server is told the limit before the query, so it stops by itself.
- **The password is a [`Secret`](0034-secret.md)**, so it cannot end in a log. It goes out safely too: only with SCRAM-SHA-256. The older ways are refused, with a message that says how to change the password on the server.
- **`password = Maybe.None` is no password.** It is written, like `tls = Maybe.None`. A server that asks for one then gives a `SqlLoginError`.
- **A server that asks for no password is accepted**, whether the program gives one or not. PostgreSQL does so by default for the programs of the same computer, with its setting `trust`.
- **`tls = Maybe.None` is plain text.** It is written, so a review sees it.
- **A text cannot start or end a transaction, nor change a setting.** It would do so on one of the shared connections, and the next query to use it would run there. So a text that starts with `begin`, `start transaction`, `commit`, `end`, `rollback`, `abort`, `savepoint`, `release`, `prepare transaction`, `set`, `reset` or `discard` does not compile. `set local` does: it only lasts until the end of a transaction.

## The types of the columns

| Vex | PostgreSQL |
|---|---|
| `String` | `text`, `varchar`, `char`, `name`, `uuid`, `json`, `jsonb`, and its enumerations |
| `Integer` | `smallint`, `integer`, `bigint` |
| `Float` | `real`, `double precision` |
| `Decimal` | `numeric`, up to 18 digits after the dot |
| `Boolean` | `boolean` |
| `Bytes` | `bytea` |
| `Date`, `Time`, `DateTime` | `date`, `time`, `timestamp` |
| `Instant` | `timestamptz` |

- **Any other type is a `SqlRowError`** that names the column and its type, like an array or an `interval`. A text can turn it into a text itself: `tags::text`.
- **A value that Vex does not have is one too**: the `infinity` of a date, the `NaN` of a number, or `24:00`.
- **A `sum` of `bigint` and an `avg` are `numeric`**, so they go into a `Decimal`.

## Transactions

Several queries that all happen, or none:

```typescript
union ArchiveError {
  IncompleteCopyError
  PostgreSqlTransactionError
}

async function (library: Library) archive(before: Integer): Result<Integer, ArchiveError> {
  variable outcome: SqlTransactionOutcome<Integer, IncompleteCopyError> = try await library.connection.transaction(
    within = Duration(value = 10, unit = DurationUnit.Seconds),
    with = async function (transaction: PostgreSqlTransaction): Result<SqlTransactionOutcome<Integer, IncompleteCopyError>, PostgreSqlTransactionError> {
      variable copied: Integer = try await transaction.execute(
        change = SqlChange.from_text(sql = "insert into archive select * from books where year < $1", values = [before]),
        within = Duration(value = 5, unit = DurationUnit.Seconds)
      )

      variable deleted: Integer = try await transaction.execute(
        change = library.books.where(condition = library.books.year.is_less_than(value = before)).delete(),
        within = Duration(value = 5, unit = DurationUnit.Seconds)
      )

      return match copied.equals(value = deleted) {
        Boolean.True -> Result.Ok(value = SqlCommit(value = deleted))
        Boolean.False -> Result.Ok(value = SqlRollback(value = IncompleteCopyError(copied = copied, deleted = deleted)))
      }
    }
  )

  return match outcome {
    SqlCommit -> Result.Ok(value = outcome.value)
    SqlRollback -> Result.Error(value = outcome.value)
  }
}
```

<!-- skip -->
```typescript
type SqlCommit<Committed> {
  value: Committed
}

type SqlRollback<RolledBack> {
  value: RolledBack
}

union SqlTransactionOutcome<Committed, RolledBack> {
  SqlCommit<Committed>
  SqlRollback<RolledBack>
}

async function (connection: PostgreSqlConnection) transaction<Committed, RolledBack>(within: Duration, with: async function (transaction: PostgreSqlTransaction): Result<SqlTransactionOutcome<Committed, RolledBack>, PostgreSqlTransactionError>): Result<SqlTransactionOutcome<Committed, RolledBack>, PostgreSqlTransactionError>

async function (transaction: PostgreSqlTransaction) query<T>(query: SqlQuery<T>, within: Duration): Result<List<T>, PostgreSqlTransactionError>
async function (transaction: PostgreSqlTransaction) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, PostgreSqlTransactionError>
```

- **The function given says how the transaction ends.** `SqlCommit` keeps everything, and `SqlRollback` undoes everything. A function that says neither does not compile, so neither can be forgotten.
- **Each holds a value of the program**, of its own type, and `transaction` gives it back. It is a [generic union](0068-generic-unions.md), so nothing has to be declared for it.
- **An error undoes everything**, also when a `try` leaves early.
- **Each query sees what was committed before it started**: the isolation level is `read committed`, the default of PostgreSQL. The client asks for it by name, so a setting of the server cannot change it. Two queries of a transaction can then see different rows, when another program commits between them. The documentation says so. An `isolation` argument can come later, with [default values](0013-default-values.md).
- **The first error ends the transaction**, whatever the program does with it. What comes after gives a `SqlTransactionEndedError`, and so does a `SqlCommit`. PostgreSQL works this way, but says nothing: it answers a `commit` by undoing everything.
- **Any error ends it**, not only those of the server: a row that does not fit its type, a query that waited too long for its turn, or one whose task was cancelled.
- **Tasks that share a transaction take turns**, in the order they asked, since it is one connection.
- **A `SqlRollback` always gives its value**, even when the connection is lost: everything is undone then too.
- **`transaction` only fails with errors of the database.** An error of the program, like `IncompleteCopyError`, goes through it as the value of a `SqlRollback`, and the program gives it back after. `transaction` then needs to know nothing about the program.
- **When the connection is lost during the commit, nobody knows whether everything was kept.** It is an error, and its documentation says so.
- **`within` is for the whole transaction**, with the wait for a connection. The function runs as a task, so it is stopped where it waits. Each query keeps its own limit too.
- **A transaction that is late or cancelled has its connection cut at once**, so that the server frees its locks. When the program is gone, the server does so by itself, with `idle_in_transaction_session_timeout`.
- **A transaction that ended gives a `SqlTransactionEndedError`**, like when it goes out of its function inside the value it gives.

Many transactions only undo on an error of the database. `commit_all` is for them: it commits as soon as the function gives a `Result.Ok`, and gives its value as it is, with no arm for a rollback that never happens.

<!-- skip -->
```typescript
async function (connection: PostgreSqlConnection) commit_all<T>(within: Duration, with: async function (transaction: PostgreSqlTransaction): Result<T, PostgreSqlTransactionError>): Result<T, PostgreSqlTransactionError>
```

Its documentation warns that a refusal by the program, like a book already lent, is no error of the database: what came before it is kept. `transaction` is for these.

The other ways that were tried, and why they are refused, are in [DECISIONS.md](../DECISIONS.md#postgresql).

## Errors

One union for each function, as for [files](../DECISIONS.md#files-and-folders), so a match only names what can happen:

| Union | Given by | What it holds |
|---|---|---|
| `PostgreSqlExecuteError` | `execute` | Everything below, except `SqlRowError` and `SqlTransactionEndedError`. |
| `PostgreSqlQueryError` | `query` | Everything below, except `SqlTransactionEndedError`. |
| `PostgreSqlTransactionError` | `transaction`, `commit_all`, the function given to them, and what a `PostgreSqlTransaction` does | Everything below. |

| Error | When |
|---|---|
| `AddressError`, `HostNotFoundError`, `ConnectionRefusedError`, `CertificateError`, `TlsProtocolError` | It could not connect. |
| `InvalidResponseError` | What answers is not a PostgreSQL server. |
| `SqlLoginError` | The server did not accept the program: the user, the password or the database is wrong, it asks for an older password check, or it has no room left. |
| `SqlUniqueError` | A row with this key is already there. It is common, and programs handle it apart. It holds `constraint`, like `books_title_key`. |
| `SqlQueryError` | The server refused the query. It holds `code`, the one of the server, like `23503`. |
| `SqlRowError` | A row does not fit the type. The message names the column. |
| `SqlTransactionEndedError` | The transaction already ended. |
| `ConnectionLostError`, `TimeoutError` | As elsewhere. |

The messages hold the one of the server, but never its details: PostgreSQL writes the values there, like `Key (email)=(ada@example.com) already exists.`, and a message often ends in a log.

## How it is built

- **Written in Vex**, on `Tcp`, in `src/library` like the queries of [0054](0054-sql-queries.md). The same code then runs compiled and with `--run`.
- **All but the shared connections.** Values never change in Vex, and a `Channel` cannot go in a field. So what lends the connections, and takes them back, is written in C and in OCaml, like `WebSocketRoom`.
- **The limit goes to the server** as `statement_timeout`, in the same message as the query, and only when it is not the one that this connection already has. No second connection is needed to cancel a query.
- **PBKDF2 comes with it**, inside `vexc` and not public: see [0007](0007-hmac.md), whose code already keeps a mixed key apart. The 4,096 rounds that PostgreSQL asks for by default take 1.2 ms on a Mac.
- **The rounds have a limit.** The server chooses how many, and PBKDF2 blocks the other tasks: a false server could ask for billions of them. Past 1,000,000, about 0.3 seconds, the connection fails with a `SqlLoginError`.
- **The versions of PostgreSQL that its team still supports**, with version 3 of its protocol: 15 to 19 today. Version 14 ended on 2026-11-12.
- **The playground has no network**: a query stops the program with a message.

## Tests

- A real PostgreSQL in Docker, the oldest and the newest supported version, with and without TLS, and each type of column there and back.
- The queries of `tools/checks/sql.py`, which already run on a real PostgreSQL with `psql`, run by this client too, with the same rows.
- A small server that plays recorded answers, cut at each byte, for what a real one never does.

## Not in this version

- Tables created and changed by the program (migrations).
- `listen` and `notify`, `copy`, and queries prepared once for many uses.
- Reading rows one by one. `query` gives them all, however many they are: `limit` is there for that.
- A transaction inside another one (`savepoint`), which would let a program go on after an error.
- MySQL and the others.
- A contract that both this type and [`Sqlite`](0010-sqlite.md) keep, to write code for either. They have the same functions, so it can come once someone needs it.
