# 0089: `Sqlite` says where, and `SqliteConnection` is open

- **Version**: 0.4
- **Status**: done
- **Needs**: [0010](0010-sqlite.md), done, and [0088](0088-path-from-segments.md) for the `Path`
- **Related**: [0004](0004-tcp.md) and [0009](0009-postgresql.md), whose names it follows

## Why

A `Sqlite` was an open database, made by functions of the type: `Sqlite.open(path = ...)`. Nothing else is opened this way. A `File` and a `Tcp` first say where, then a function does something there, and the type that runs queries on PostgreSQL is a `PostgreSqlConnection`.

`Sqlite` is new in 0.4, so this changes no released program.

## What it looks like

```typescript
type Notebook {
  connection: SqliteConnection
  notes: SqlTable<Note>
}

variable database: Sqlite = Sqlite(path = Path(segments = ["notes.db"]))
variable opened: Result<SqliteConnection, SqliteOpenError> = await database.open()
```

## API

<!-- skip -->
```typescript
type Sqlite {
  path: Path
}

async function (database: Sqlite) create(): Result<SqliteConnection, SqliteOpenError>
async function (database: Sqlite) open(): Result<SqliteConnection, SqliteOpenError>
function Sqlite.in_memory(): SqliteConnection
```

`query`, `execute`, `transaction` and `commit_all` are now functions of a `SqliteConnection`, with the same arguments and the same errors.

## Rules

- **Making a `Sqlite` does nothing**, like making a `File`.
- **`create` and `open` stay two functions**, for the reason of [0010](0010-sqlite.md#rules): a misspelled name never makes an empty database.
- **Two calls of `open` give two connections** to the same file. Each one runs its own queries, and they wait for each other like those of two programs.
- **The file closes after the last use of its connection**, as before. There is nothing to close by hand.
- **`Sqlite.in_memory()` gives a connection at once**: there is no file, so nothing can fail.
- All the other rules of [0010](0010-sqlite.md) are the same.

## Tests

- The tests of 0010, written the new way.
- A `Sqlite` used twice, for `create` then for `open`.
- `Sqlite.open(path = ...)`, which must not compile, and whose message gives the new text.

## Refused

- **A function given to the connection, like `Sqlite(path = ...).connect(with = async function (connection: SqliteConnection): ...)`** (2027-01-02), which closes the file when it ends. The file already closes after its last use, so nothing can be forgotten. Tried in Vex: the function can give its connection back, so every query would need an error for one that is closed. And a server would run inside this function, one level deeper for each database. A `WebSocket` has such a function since closing one is a talk with the other side, with a code and a wait.
- **One function, `connect`**: it does not say whether a missing file is made.
