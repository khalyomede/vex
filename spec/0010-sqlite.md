# 0010: `Sqlite`

- **Version**: 0.4
- **Status**: to review
- **Needs**: [0001](0001-dates-and-times.md), [0068](0068-generic-unions.md) for transactions, [0054](0054-sql-queries.md) for the queries, and the types of [0009](0009-postgresql.md)

## Why

SQLite is a database in one file, with no server to run. It suits a tool, a small site, and tests. It needs no `Tcp`, so it can be built before `PostgreSqlConnection`, or at the same time.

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

async function (database: Sqlite) query<T>(query: SqlQuery<T>, within: Duration): Result<List<T>, SqliteQueryError>
async function (database: Sqlite) execute<Table>(change: SqlChange<Table>, within: Duration): Result<Integer, SqliteExecuteError>
```

Transactions are written like those of [`PostgreSqlConnection`](0009-postgresql.md#transactions), with a `SqliteTransaction` and the same `SqlTransactionOutcome`. `commit_all` is there too.

## Rules

- **The same rules as `PostgreSqlConnection`** for the query, the values, the columns and the errors.
- **The same [queries](0054-sql-queries.md)**, with the same text. Eight of them were tried with SQLite 3.54 on 2026-12-29, and one differs: its `like` ignores the case of the letters A to Z, so `contains(value = "un")` also finds `Under`. The connection sets `case_sensitive_like`, so a query finds the same rows in both databases.
- **`create` fails when the file exists, and `open` when it does not**, like the functions of [File](../README.md#file). SQLite alone makes a new empty database when a name is misspelled.
- **`in_memory()` writes nothing on the disk**, and disappears after its last use.
- **Foreign keys are checked.** SQLite does not check them unless it is asked to, which surprises many people.
- **A text in a column of numbers** is allowed by SQLite. Reading it into an `Integer` is an error, like any value that does not fit.
- **The file closes after its last use**, like a `FileWriter`.
- **Other tasks go on during a query.** SQLite has no way to wait without blocking, so its work goes to a thread apart. The runtime already does so to look up the names of hosts.

## Errors

One union for each function, like `PostgreSqlConnection`:

- `SqliteOpenError`, from `create` and `open`, holds the errors of files that apply, and `NotADatabaseError`.
- `SqliteQueryError` is `SqlUniqueError`, `SqlQueryError`, `SqlRowError`, `SqliteBusyError` when another program holds the file for longer than `within`, and `DiskFullError`.
- `SqliteExecuteError` is the same without `SqlRowError`.
- `SqliteTransactionError` is the same as `SqliteQueryError`.

## How it is built

- With the C library of SQLite, for compiled programs and for `vexc --run`, like OpenSSL in [0003](0003-tls.md).
- In the playground, `query` stops the program with a message at first.

## Tests

- Each type of value there and back, a full disk, a file that is not a database, and two programs on the same file.
- A long query, with another task that must go on meanwhile.

## Questions

1. **The library of the system, or SQLite inside `vexc`?** Its whole source is one C file. Inside, every program has the same version, with nothing to install, but it is large, and compiling it takes much longer than a usual program. Suggestion: the library of the system.
2. **How are dates stored?** SQLite has no type for them. Suggestion: as ISO texts, which its own functions read.
3. **Before or after `PostgreSqlConnection`?** Suggestion: before. `query<T>` and the errors are the same, and can be settled without any network.
