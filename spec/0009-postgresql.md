# 0009: `PostgreSql`

- **Version**: 0.4
- **Status**: accepted
- **Needs**: [0001](0001-dates-and-times.md), [0003](0003-tls.md), [0004](0004-tcp.md), [0005](0005-bytes-functions.md), [0007](0007-hmac.md), [0008](0008-base64.md), [0034](0034-secret.md), [0068](0068-generic-unions.md)

## Why

A service needs to keep its data. PostgreSQL is the database most of them can start with.

## What it looks like

```typescript
type Book {
  title: String
  pages: Integer
}

type Library {
  database: PostgreSql
}

async function (library: Library) long_books(minimum: Integer): Result<List<Book>, PostgreSqlQueryError> {
  return await library.database.query(
    sql = "select title, pages from books where pages > $1 order by title",
    values = [minimum],
    within = Duration(value = 5, unit = DurationUnit.Seconds)
  )
}

async function (library: Library) add(book: Book): Result<Integer, PostgreSqlExecuteError> {
  return await library.database.execute(
    sql = "insert into books (title, pages) values ($1, $2)",
    values = [book.title, book.pages],
    within = Duration(value = 5, unit = DurationUnit.Seconds)
  )
}

variable database: PostgreSql = PostgreSql(
  host = "localhost",
  port = 5432,
  database = "library",
  user = "librarian",
  password = Secret(value = "secret"),
  tls = Maybe.None,
  max_connections = 10
)
```

## API

<!-- skip -->
```typescript
type PostgreSql {
  host: String
  port: Integer
  database: String
  user: String
  password: Secret<String>
  tls: Maybe<Tls>
  max_connections: Integer
}

contract SqlValue {
  to_sql(): Maybe<String>
}

type SqlNull implements SqlValue {}

async function (database: PostgreSql) query<T>(sql: String, values: List<SqlValue>, within: Duration): Result<List<T>, PostgreSqlQueryError>
async function (database: PostgreSql) execute(sql: String, values: List<SqlValue>, within: Duration): Result<Integer, PostgreSqlExecuteError>
```

`query` reads rows into a type of yours. `execute` gives how many rows changed.

`SqlValue` is what a query accepts as a value. `String`, `Integer`, `Float`, `Decimal`, `Boolean`, `Bytes`, `Date`, `Time`, `DateTime` and `Instant` keep this contract, so `[book.title, book.pages]` needs no conversion. A missing value is written `SqlNull()`, like in `values = [SqlNull(), 3]`.

A type of yours can keep it too, like an `Isbn`. `to_sql` gives its value as a text, which the server reads with the type of the column, or `Maybe.None` for a `null`.

## Rules

- **The query is a text written in the code**, with no `${...}` in it, and the compiler checks that. A value can then never become a part of the query, so SQL injection does not compile. It rules out a search with optional filters for now: building a query while running comes with [0054](0054-sql-queries.md).
- **Values travel apart from the query**, as `$1`, `$2`.
- **The type of the rows is found from where they go**, as everywhere in Vex: here, from the `List<Book>` that the function returns.
- **Columns go to the fields of the same name**, like in JSON. A field with no column is an error, and so is a `null` for a field that is not a `Maybe`. A column with no field is ignored.
- **Nothing is rounded or converted**: a `numeric` read into a `Float`, or a number too large for an `Integer`, is an error.
- **Making a `PostgreSql` connects to nothing.** The first query does, so connecting is not a step of its own.
- **It keeps up to `max_connections` open**, and shares them between tasks. When all are busy, a query waits for its turn, inside its `within`.
- **It is always the same one**, wherever it goes: in a field, a function or a task, like a `WebSocketRoom`.
- **A query past its limit is cancelled** on the server too, and its connection is closed.
- **The password is a [`Secret`](0034-secret.md)**, so it cannot end in a log. It goes out safely too: only with SCRAM-SHA-256. The older ways are refused, with a message that says how to change the password on the server.
- **`tls = Maybe.None` is plain text.** It is written, so a review sees it.

## Transactions

Several queries that all happen, or none:

```typescript
union ArchiveError {
  IncompleteCopyError
  PostgreSqlTransactionError
}

async function (library: Library) archive(before: Integer): Result<Integer, ArchiveError> {
  variable outcome: SqlTransactionOutcome<Integer, IncompleteCopyError> = try await library.database.transaction(
    within = Duration(value = 10, unit = DurationUnit.Seconds),
    with = async function (transaction: PostgreSqlTransaction): Result<SqlTransactionOutcome<Integer, IncompleteCopyError>, PostgreSqlTransactionError> {
      variable copied: Integer = try await transaction.execute(
        sql = "insert into archive select * from books where year < $1",
        values = [before],
        within = Duration(value = 5, unit = DurationUnit.Seconds)
      )

      variable deleted: Integer = try await transaction.execute(
        sql = "delete from books where year < $1",
        values = [before],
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

async function (database: PostgreSql) transaction<Committed, RolledBack>(within: Duration, with: async function (transaction: PostgreSqlTransaction): Result<SqlTransactionOutcome<Committed, RolledBack>, PostgreSqlTransactionError>): Result<SqlTransactionOutcome<Committed, RolledBack>, PostgreSqlTransactionError>

async function (transaction: PostgreSqlTransaction) query<T>(sql: String, values: List<SqlValue>, within: Duration): Result<List<T>, PostgreSqlQueryError>
async function (transaction: PostgreSqlTransaction) execute(sql: String, values: List<SqlValue>, within: Duration): Result<Integer, PostgreSqlExecuteError>
```

- **The function given says how the transaction ends.** `SqlCommit` keeps everything, and `SqlRollback` undoes everything. A function that says neither does not compile, so neither can be forgotten.
- **Each holds a value of the program**, of its own type, and `transaction` gives it back. It is a [generic union](0068-generic-unions.md), so nothing has to be declared for it.
- **An error undoes everything**, also when a `try` leaves early.
- **`transaction` only fails with errors of the database.** An error of the program, like `IncompleteCopyError`, goes through it as the value of a `SqlRollback`, and the program gives it back after. `transaction` then needs to know nothing about the program.
- **When the connection is lost during the commit, nobody knows whether everything was kept.** It is an error, and its documentation says so.
- **`within` is for the whole transaction**, with the wait for a connection. Each query keeps its own limit too.
- **A transaction that ended gives a `SqlTransactionEndedError`**, like to a task spawned inside that still holds it.

Many transactions only undo on an error of the database. `commit_all` is for them: it commits as soon as the function gives a `Result.Ok`, and gives its value as it is, with no arm for a rollback that never happens.

<!-- skip -->
```typescript
async function (database: PostgreSql) commit_all<T>(within: Duration, with: async function (transaction: PostgreSqlTransaction): Result<T, PostgreSqlTransactionError>): Result<T, PostgreSqlTransactionError>
```

Its documentation warns that a refusal by the program, like a book already lent, is no error of the database: what came before it is kept. `transaction` is for these.

The other ways that were tried, and why they are refused, are in [DECISIONS.md](../DECISIONS.md#agreed-for-later).

## Errors

One union for each function, as for [files](../DECISIONS.md#files-and-folders), so a match only names what can happen:

| Union | Given by | What it holds |
|---|---|---|
| `PostgreSqlExecuteError` | `execute` | Everything below, except `SqlRowError`. |
| `PostgreSqlQueryError` | `query` | Everything below. |
| `PostgreSqlTransactionError` | `transaction`, `commit_all`, and the function given to them | Everything below. |

| Error | When |
|---|---|
| `HostNotFoundError`, `ConnectionRefusedError`, `CertificateError`, `TlsProtocolError` | It could not connect. |
| `SqlLoginError` | The user, the password or the database is wrong, or the server asks for an older password check. |
| `SqlUniqueError` | A row with this key is already there. It is common, and programs handle it apart. |
| `SqlQueryError` | The server refused the query. It holds the code and the message of the server. |
| `SqlRowError` | A row does not fit the type. The message names the column. |
| `SqlTransactionEndedError` | The transaction already ended. |
| `ConnectionLostError`, `TimeoutError` | As elsewhere. |

## How it is built

- **Written in Vex**, on `Tcp`, and put inside `vexc` like the C runtime is. The same code then runs compiled and with `--run`. It would be the first built-in type written in Vex, so how `vexc` holds it is part of this work.
- **PBKDF2 comes with it**, inside `vexc` and not public: see [0007](0007-hmac.md), whose code already keeps a mixed key apart. The 4,096 rounds that PostgreSQL asks for by default take 1.2 ms on a Mac.
- **The rounds have a limit.** The server chooses how many, and PBKDF2 blocks the other tasks: a false server could ask for billions of them. Past 1,000,000, about 0.3 seconds, the connection fails with a `SqlLoginError`.
- **The versions of PostgreSQL that its team still supports**, with version 3 of its protocol.
- **The playground has no network**: a query stops the program with a message.

## Tests

- A real PostgreSQL in Docker, with and without TLS, and each type of column there and back.
- A small server that plays recorded answers, cut at each byte, for what a real one never does.

## Not in this version

- Tables created and changed by the program (migrations).
- `listen` and `notify`, `copy`, and queries prepared once for many uses.
- MySQL and the others.
- A contract that both this type and [`Sqlite`](0010-sqlite.md) keep, to write code for either. They have the same functions, so it can come once someone needs it.
