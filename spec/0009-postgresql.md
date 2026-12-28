# 0009: `PostgreSql`

- **Version**: 0.4
- **Status**: to review
- **Needs**: [0001](0001-dates-and-times.md), [0003](0003-tls.md), [0004](0004-tcp.md), [0005](0005-bytes-functions.md), [0007](0007-hmac.md), [0008](0008-base64.md), [0034](0034-secret.md), [0057](0057-unnamed-unions.md)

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

async function (library: Library) long_books(minimum: Integer): Result<List<Book>, PostgreSqlError> {
  return await library.database.query(
    sql = "select title, pages from books where pages > $1 order by title",
    values = [minimum],
    within = Duration(value = 5, unit = DurationUnit.Seconds)
  )
}

async function (library: Library) add(book: Book): Result<Integer, PostgreSqlError> {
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
  to_sql(): SqlText
}

async function (database: PostgreSql) query<T>(sql: String, values: List<SqlValue>, within: Duration): Result<List<T>, PostgreSqlError>
async function (database: PostgreSql) execute(sql: String, values: List<SqlValue>, within: Duration): Result<Integer, PostgreSqlError>
```

`query` reads rows into a type of yours. `execute` gives how many rows changed.

`SqlValue` is what a query accepts as a value. `String`, `Integer`, `Float`, `Decimal`, `Boolean`, `Bytes`, `Date`, `Time`, `DateTime` and `Instant` keep this contract, so `[book.title, book.pages]` needs no conversion. A type of yours can keep it too, like an `Isbn`.

## Rules

- **The query is a text written in the code**, with no `${...}` in it, and the compiler checks that. A value can then never become a part of the query, so SQL injection does not compile. Building a query while running comes with [0054](0054-sql-queries.md).
- **Values travel apart from the query**, as `$1`, `$2`.
- **The type of the rows is found from where they go**, as everywhere in Vex: here, from the `List<Book>` that the function returns.
- **Columns go to the fields of the same name**, like in JSON. A field with no column is an error, and so is a `null` for a field that is not a `Maybe`. A column with no field is ignored.
- **Nothing is rounded or converted**: a `numeric` read into a `Float`, or a number too large for an `Integer`, is an error.
- **Making a `PostgreSql` connects to nothing.** The first query does.
- **It keeps up to `max_connections` open**, and shares them between tasks. When all are busy, a query waits for its turn, inside its `within`.
- **It is always the same one**, wherever it goes: in a field, a function or a task, like a `WebSocketRoom`.
- **A query past its limit is cancelled** on the server too, and its connection is closed.
- **The password is a [`Secret`](0034-secret.md)**, so it cannot end in a log. It goes out safely too: only with SCRAM-SHA-256. The older ways are refused, with a message that says how to change the password on the server.
- **`tls = Maybe.None` is plain text.** It is written, so a review sees it.

## Transactions

Several queries that all happen, or none:

<!-- skip -->
```typescript
async function (database: PostgreSql) transaction<T, E>(within: Duration, run: async function (transaction: PostgreSqlTransaction): Result<T, E>): Result<T, ...>
```

`Result.Ok` keeps everything, and `Result.Error` undoes everything. Its errors are those of `run` and those of the database, in a [union with no name](0057-unnamed-unions.md): the `...` above, until that spec says how it is written.

## Errors

`PostgreSqlError` is a union:

| Error | When |
|---|---|
| `HostNotFoundError`, `ConnectionRefusedError`, `CertificateError`, `TlsProtocolError` | It could not connect. |
| `SqlLoginError` | The user, the password or the database is wrong, or the server asks for an older password check. |
| `SqlUniqueError` | A row with this key is already there. It is common, and programs handle it apart. |
| `SqlQueryError` | The server refused the query. It holds the code and the message of the server. |
| `SqlRowError` | A row does not fit the type. The message names the column. |
| `ConnectionLostError`, `TimeoutError` | As elsewhere. |

## How it is built

- **Written in Vex**, on `Tcp`, and put inside `vexc` like the C runtime is. The same code then runs compiled and with `--run`. It would be the first built-in type written in Vex, so how `vexc` holds it is part of this work.
- **PBKDF2 comes with it**, inside `vexc` and not public: see [0007](0007-hmac.md), whose code already keeps a mixed key apart. The 4,096 rounds that PostgreSQL asks for by default take 1.2 ms on a Mac.
- **The rounds have a limit.** The server chooses how many, and PBKDF2 blocks the other tasks: a false server could ask for billions of them. The limit is to choose, and past it the connection fails.
- **The versions of PostgreSQL that its team still supports**, with version 3 of its protocol.
- **The playground has no network**: a query stops the program with a message.

## Tests

- A real PostgreSQL in Docker, with and without TLS, and each type of column there and back.
- A small server that plays recorded answers, cut at each byte, for what a real one never does.

## Not in this version

- Tables created and changed by the program (migrations).
- `listen` and `notify`, `copy`, and queries prepared once for many uses.
- MySQL and the others.

## Questions

1. **Is refusing any query not written in the code too strict?** It rules out a search with optional filters, until 0054. Suggestion: keep it strict, and see what people miss.
2. **Is `SqlValue` a contract?** Built-in types keep no contract today, so the compiler has to learn it. The other way is a union, but Vex refuses `String` and `Integer` in one, so that needs work too. Suggestion: the contract, since your own types can then keep it. What `to_sql()` gives, named `SqlText` here, is to define.
3. **How is a missing value written?** Suggestion: `SqlNull()`, a small type that keeps the contract, like in `values = [SqlNull(), 3]`.
4. **One type for each database, or a common contract** to write code for both this one and [`Sqlite`](0010-sqlite.md)? Suggestion: two types with the same functions, and no contract until someone needs it.
