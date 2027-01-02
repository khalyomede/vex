# 0010: `Sqlite`

- **Version**: 0.4
- **Status**: done
- **Needs**: [0001](0001-dates-and-times.md), [0068](0068-generic-unions.md) for transactions, [0054](0054-sql-queries.md) for the queries, and the types of [0009](0009-postgresql.md)
- **Related**: [0089](0089-sqlite-connection.md), which changed how a database is opened: this file shows it as it was

## Why

SQLite is a database in one file, with no server to run. It suits a tool, a small site, and tests.

## What it looks like

```typescript
type Note {
  text: String
}

type Notebook {
  database: Sqlite
  notes: SqlTable<Note>
}

async function (notebook: Notebook) all(): Result<List<Note>, SqliteQueryError> {
  return await notebook.database.query(
    query = notebook.notes.select(),
    within = Duration(value = 1, unit = DurationUnit.Seconds)
  )
}

variable opened: Result<Sqlite, SqliteOpenError> = await Sqlite.open(path = Path(value = "notes.db"))
```

## API

<!-- skip -->
```typescript
async function Sqlite.create(path: Path): Result<Sqlite, SqliteOpenError>
async function Sqlite.open(path: Path): Result<Sqlite, SqliteOpenError>
function Sqlite.in_memory(): Sqlite

async function (database: Sqlite) query<Row>(query: SqlQuery<Row>, within: Duration): Result<List<Row>, SqliteQueryError>
async function (database: Sqlite) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, SqliteExecuteError>
```

Transactions are written like those of [`PostgreSqlConnection`](0009-postgresql.md#transactions), with a `SqliteTransaction` and the same `SqlTransactionOutcome`. `commit_all` is there too.

## Rules

- **The same rules as `PostgreSqlConnection`** for the query, the values, the columns and the errors.
- **The same [queries](0054-sql-queries.md)**, with the same text. Eight of them were tried with SQLite 3.54 on 2026-12-29, and one differs: its `like` ignores the case of the letters A to Z, so `contains(value = "un")` also finds `Under`. The connection sets `case_sensitive_like`, so a query finds the same rows in both databases.
- **The order of the texts differs**: SQLite uses the codes of the characters, so `Zoo` comes before `apple`, and PostgreSQL the language of its database.
- **`create` fails when the file exists, and `open` when it does not**, like the functions of [File](../STANDARD_LIBRARY.md#file). SQLite alone makes a new empty database when a name is misspelled.
- **`in_memory()` writes nothing on the disk**, and disappears after its last use.
- **Foreign keys are checked.** SQLite does not check them unless it is asked to, which surprises many people.
- **A name between `"` is always a column.** SQLite takes a misspelled one for a text, and says nothing.
- **The file closes after its last use**, like a `FileWriter`.
- **Other tasks go on during a query.** SQLite has no way to wait without blocking, so its work goes to a thread apart. The runtime already does so to look up the names of hosts.
- **One query at a time.** The queries of a `Sqlite` wait for each other, in the order they were asked, and this wait counts in `within`.
- **A `TimeoutError` means that nothing was changed.** SQLite undoes a change that is stopped, and the program waits for it to say so. With PostgreSQL, a late change may have been made.
- **A transaction starts with `begin immediate`**: it takes the right to write at once, or waits for it. Otherwise two programs that both read, then write, can fail in the middle.

For the values, since SQLite has few types, and lets a column hold any of them:

| Vex | SQLite | |
|---|---|---|
| `String` | text | |
| `Integer` | integer | |
| `Float` | real | Reading an integer is fine too, when a `Float` has it exactly. |
| `Boolean` | integer | 0 or 1. Reading another one is an error. |
| `Bytes` | blob | |
| `Date`, `Time`, `DateTime` | text | As ISO 8601 writes them, which the functions of SQLite read. |
| `Instant` | text | The same, always with 6 digits after the seconds, so that the order of the texts is the one of the instants. |
| `Decimal` | integer or real | An integer when it is whole. Otherwise with 15 digits at most, all that SQLite keeps: one with more is an error, and nothing is sent. |

- **A value is sent with its type.** As a text, `length(title) > $1` would compare a number with a text, which SQLite accepts, and give wrong rows.
- **A text in a column of numbers** is allowed by SQLite. Reading it into an `Integer` is an error, like any value that does not fit.

## Errors

One union for each function, like `PostgreSqlConnection`:

- `SqliteOpenError`, from `create` and `open`, holds the errors of files that apply, and `NotADatabaseError`. It is the same for both, so a program can create the file when `open` does not find it, and give the same error.
- `SqliteExecuteError` is `SqlUniqueError`, `SqlQueryError`, `SqliteBusyError` when another program holds the file for longer than `within`, `DiskFullError` and `TimeoutError`.
- `SqliteQueryError` is the same with `SqlRowError`.
- `SqliteTransactionError` is the same as `SqliteQueryError`, with `SqlTransactionEndedError`.

The `code` of a `SqlQueryError` is the number that the documentation of SQLite gives, like `787` for a foreign key. SQLite does not give the name of a rule, so the `constraint` of a `SqlUniqueError` holds its columns, like `books.isbn`.

## How it is built

- With the C library of SQLite that the system has (2026-12-29), for compiled programs and for `vexc --run`, like OpenSSL in [0003](0003-tls.md). It is SQLite 3.39 at least, from 2022: before it, `is distinct from` does not exist, which `is_not` writes.
- One file of C holds all that SQLite does, and both use it.
- In the playground, opening a database stops the program with a message at first.

## Tests

- Each type of value there and back, a full disk, a file that is not a database, and two programs on the same file.
- A long query, with another task that must go on meanwhile.
- The queries of the tests of the query builder, which must give the same rows as PostgreSQL.

## Refused

- **SQLite inside `vexc`** (2026-12-29). Every program would have the same version, with nothing to install, but compiling it takes much longer than a usual program.
- **Dates as numbers** (2026-12-29). They would be smaller, but nobody could read them in the file, and a number does not say what it counts.
- **A `Decimal` as a text** (2026-12-29). Every digit would be there, but the database would sort 10 before 9, and could not add them.
