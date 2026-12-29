# 0054: Queries the compiler checks

- **Version**: 0.4, before [0009](0009-postgresql.md)
- **Status**: done
- **Needs**: [0001](0001-dates-and-times.md), for the values of a query

## Why

When a query is a text, a misspelled column is only seen while running. So is a number compared with a text. And a search with optional filters needs a query built while running, which a text written in the code cannot do.

## What it looks like

The tables are declared first, once. A table is a type, and its fields are the columns:

```typescript
type Book {
  id: Integer
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable books: SqlTable<Book> = SqlTable(name = "books")
```

`books.pages` is then a column that holds an `Integer`. A query starts from the table, and ends with the rows it gives:

```typescript
type BookTitle {
  id: Integer
  title: String
}

variable largest_book: SqlQuery<BookTitle> = books
  .where(condition = books.pages.is_greater_than(value = 150))
  .order_by(column = books.pages, direction = SqlDirection.Descending)
  .limit(value = 1)
  .select()
```

```sql
select "id", "title" from "books" where "pages" > $1 order by "pages" desc limit $2
```

A `SqlQuery` is only a value: it needs no connection. The connection runs it:

```typescript
variable found: Result<List<BookTitle>, PostgreSqlQueryError> = await connection.query(
  query = largest_book,
  within = Duration(value = 5, unit = DurationUnit.Seconds)
)
```

A type of the program can hold all of its tables, to give them around together:

```typescript
type Library {
  connection: PostgreSqlConnection
  books: SqlTable<Book>
  authors: SqlTable<Author>
}
```

## What does not compile

| Mistake | Why |
|---|---|
| `books.pagess` | `Book` has no field `pagess`. |
| `books.pages.is_greater_than(value = "150")` | The column holds an `Integer`. |
| `books.where(condition = authors.name.is(value = "Ada"))` | The condition is about another table. |
| A `BookTitle` with a field `titel`, or with `title: Integer` | It is not a column of `Book`, or not of this type. |
| `books.pages.is(value = Maybe.None)` | This column is never missing. |
| `books.subtitle.is_greater_than(value = Maybe.None)` | In SQL, `> null` never matches anything. |
| `books.delete()` | A forgotten `where` would empty the table. |
| `books.where(...).limit(value = 1)` | With no order, which rows come first is not known. |

## API

<!-- skip -->
```typescript
type SqlTable<Table> {
  name: String
}

enumerable SqlDirection {
  Ascending
  Descending
}

function (table: SqlTable<Table>) where(condition: SqlCondition<Table>): SqlFilter<Table>
function (table: SqlTable<Table>) order_by(column: SqlColumn<Table, Field, Value>, direction: SqlDirection): SqlOrder<Table>
function (table: SqlTable<Table>) select<Row>(): SqlQuery<Row>
function (table: SqlTable<Table>) insert<Row>(row: Row): SqlChange<Table>
function (table: SqlTable<Table>) delete_all(): SqlChange<Table>

function (filter: SqlFilter<Table>) where(condition: SqlCondition<Table>): SqlFilter<Table>
function (filter: SqlFilter<Table>) order_by(column: SqlColumn<Table, Field, Value>, direction: SqlDirection): SqlOrder<Table>
function (filter: SqlFilter<Table>) select<Row>(): SqlQuery<Row>
function (filter: SqlFilter<Table>) set(column: SqlColumn<Table, Field, Value>, value: Field): SqlUpdate<Table>
function (filter: SqlFilter<Table>) delete(): SqlChange<Table>

function (order: SqlOrder<Table>) order_by(column: SqlColumn<Table, Field, Value>, direction: SqlDirection): SqlOrder<Table>
function (order: SqlOrder<Table>) limit(value: Integer): SqlLimit<Table>
function (order: SqlOrder<Table>) select<Row>(): SqlQuery<Row>
function (limit: SqlLimit<Table>) select<Row>(): SqlQuery<Row>

function (update: SqlUpdate<Table>) set(column: SqlColumn<Table, Field, Value>, value: Field): SqlUpdate<Table>
function (update: SqlUpdate<Table>) update(): SqlChange<Table>

function (column: SqlColumn<Table, Field, Value>) is(value: Field): SqlCondition<Table>
function (column: SqlColumn<Table, Field, Value>) is_not(value: Field): SqlCondition<Table>
function (column: SqlColumn<Table, Field, Value>) is_less_than(value: Value): SqlCondition<Table>
function (column: SqlColumn<Table, Field, Value>) is_greater_than(value: Value): SqlCondition<Table>
function (column: SqlColumn<Table, Field, Value>) is_between(minimum: Value, maximum: Value): SqlCondition<Table>
function (column: SqlColumn<Table, String, String>) contains(value: String): SqlCondition<Table>
function (column: SqlColumn<Table, String, String>) starts_with(value: String): SqlCondition<Table>

function (condition: SqlCondition<Table>) and(value: SqlCondition<Table>): SqlCondition<Table>
function (condition: SqlCondition<Table>) or(value: SqlCondition<Table>): SqlCondition<Table>

function (query: SqlQuery<Row>) sql(): String
function (change: SqlChange<Table>) sql(): String
function (change: SqlChange<Table>) returning<Row>(): SqlQuery<Row>

function SqlQuery<Row>.from_text(sql: String, values: [...]): SqlQuery<Row>
function SqlChange<Table>.from_text(sql: String, values: [...]): SqlChange<Table>

contract SqlValue {
  to_sql(): String
}
```

In a `SqlColumn`, `Field` is the type of the field, like `Maybe<String>`, and `Value` is what it is compared with, like `String`. They are the same for a column that is never missing. `contains` and `starts_with` are also for a text that can be missing. A program rarely writes this type: `books.subtitle` has it already.

## Rules

- **The fields of the row are the columns read.** `select()` finds them from the type of the variable, so they are not written a second time. `SqlQuery<Book>` reads the whole table.
- **`select` comes last**, unlike in SQL. Until then, the query knows its table, and it can still become a `delete` or an `update`.
- **Each `where` narrows what the one before keeps.** `or` is written inside a condition.
- **A missing value is a `Maybe.None`**, in a row, in a condition and in a change. `is(value = Maybe.None)` writes `is null`, since `= null` never matches in SQL.
- **`is_not` also finds the rows where the value is missing**: it writes `is distinct from`. In SQL, `<> 'Draft'` leaves them out without saying so.
- **A condition is not a `Boolean`**, so its function is `is`, and not `equals`, which every type already has.
- **Missing values come last in an order**, whatever the direction, and the query says so with `nulls last`. PostgreSQL puts them last when ascending and first when descending, and SQLite does the reverse.
- **`contains` and `starts_with` look inside a text.** The `%` and `_` of the value are plain characters.
- **A column holds** a `String`, an `Integer`, a `Float`, a `Decimal`, a `Boolean`, `Bytes`, a `Date`, a `Time`, a `DateTime`, an `Instant`, or a `Maybe` of one of them.
- **A column with another name than its field is named on the field**, like for JSON: `pages: Integer sql "page_count"`. It is also its name in the rows that a query gives.
- **Values travel apart from the query**, as `$1`, `$2`, so one can never become a part of it.
- **Every name is written between quotes**, so a table can be named `order` or `user`.
- **The compiler trusts the declared types.** It does not see the real database: when a column is renamed there, the query fails while running, with the message of the server.

A search with an optional filter is then ordinary code:

```typescript
function (search: BookSearch) to_query(): SqlQuery<BookTitle> {
  variable long_books: SqlFilter<Book> = search.books.where(condition = search.books.pages.is_greater_than(value = search.minimum))

  return match search.title {
    Maybe.Some(title: String) -> long_books.where(condition = search.books.title.is(value = title)).select()
    Maybe.None -> long_books.select()
  }
}
```

## Changes

```typescript
type NewBook {
  title: String
  subtitle: Maybe<String>
  pages: Integer
}

variable added: SqlChange<Book> = books.insert(row = NewBook(title = "Dune", subtitle = Maybe.None, pages = 612))

variable corrected: SqlChange<Book> = books
  .where(condition = books.title.is(value = "Dune"))
  .set(column = books.pages, value = 604)
  .update()

variable removed: SqlChange<Book> = books.where(condition = books.id.is(value = 12)).delete()
```

`NewBook` has no `id`, since the server gives it. Its fields are checked like those of a row that is read.

`returning()` reads the rows changed, so also that `id`:

```typescript
variable with_id: SqlQuery<Book> = added.returning()
```

A `SqlChange` says its table, so that `returning()` can check the columns too. It works on an `update` and a `delete` as well.

## Queries written as a text

A join, a group or a `count` has no function yet, so a query can also be a text. It gives the same `SqlQuery`:

```typescript
variable authors: SqlQuery<AuthorCount> = SqlQuery.from_text(
  sql = "select author, count(*) as books from books where pages > $1 group by author",
  values = [150]
)
```

- **The text is written in the code**, with no `${...}` in it, so a value never becomes a part of it.
- **The values are written there too**, and the compiler checks that `$1`, `$2` and the next ones are all there. They can be of different types: those of a column, and types of the program that implement `SqlValue`.
- **A text that changes no table of the program** is a `SqlChange<Nothing>`.

## How it is built

- **Almost all of it is written in Vex**, and put inside `vexc`. The compiler only adds what needs the fields of a type: the columns of a `SqlTable`, and the check of `select` and `insert`.
- **It is the first type written in Vex inside `vexc`**, and needs no network, no task and no TLS. So how `vexc` holds one is settled on a simple case, before [0009](0009-postgresql.md).
- **It runs in the playground**, where `sql()` shows the query.
- **`PostgreSqlConnection` and [`Sqlite`](0010-sqlite.md) run the same queries.**
- **The types written in Vex are in `src/library`**, a file for each one. A program that imports one of them is checked with all of them, as if they were its own.
- **Nobody makes a query from its fields**: `SqlQuery(...)` does not compile outside this library, and neither does reading one from JSON. The text of a query always comes from the code.

A prototype was tried on 2026-12-29, in ordinary Vex, with the columns written by hand. The mistakes about a column, a value, a missing value, another table, `delete` and `limit` already did not compile. PostgreSQL 14 ran the queries it made. With `select` first, the compiler could not tell the type of the rows.

The order of the work:

1. This spec: the queries, and the text they give. Done.
2. `PostgreSqlConnection`, with `query` and `execute`.
3. The transactions.

## Tests

- The text of each query, next to the program that makes it: `tests/programs/sql_queries_ok.vex`.
- Each of these texts, run by a real PostgreSQL in Docker with its own `psql`, on tables with known rows: `tools/checks/sql.py`. It needs no client in Vex, so the queries are known to be right before the client is written.
- Each mistake of the table above, with its message.

## What it changes in 0009 and 0010

- `query` takes `query: SqlQuery<T>`, and `execute` takes `change: SqlChange<Table>`, in place of `sql` and `values`.
- `SqlNull` goes away, and `to_sql` gives a `String`: a missing value is a `Maybe.None`.

## Not in this version

- **Joins, groups, and functions like `count`.** `select` comes last so that they can be added before it.
- **Checking the types against the real database**, by a function or a command.
- **Tables made by the program** (migrations).
- **Enumerables and types of the program in a column.** They also need a way to be read back.
- **A table inside a schema.** `SqlTable(name = "library.books")` looks for a table with a dot in its name.
