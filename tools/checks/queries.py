#!/usr/bin/env python3
"""queries.py <repository>: writes tests/programs/sqlite_queries.vex, a program that really runs, on SQLite, each query
of the tests of the query builder. From the root of the repository, after changing tests/programs/sql_queries_ok.vex
or tests/sql/sqlite_tables.sql:

  python3 tools/checks/queries.py "$PWD"

tests/run.sh runs that program, whose rows must be those of PostgreSQL: compare its .expected with
tests/postgresql/queries.expected, which postgresql.py writes with the same program for PostgreSQL. Two things
differ: a price, like 12.5 for 12.50, since SQLite does not keep how many digits were written, and the order of the
texts, since "draft" comes after "Dreams" for SQLite, which puts uppercase letters first."""
import re, sys

POSTGRESQL = {
    "tables": "tables.sql",
    "drop": ['drop table if exists books, loans, "order"'],
    "imports": ["PostgreSqlConnection", "PostgreSqlExecuteError", "PostgreSqlQueryError", "Secret"],
    "type": "PostgreSqlConnection", "execute": "PostgreSqlExecuteError", "query": "PostgreSqlQueryError",
    "made": 'PostgreSqlConnection(url = "postgresql://db:5432".to_url(), database = "postgres", user = "postgres", password = '
            'Maybe.Some(value = Secret(value = "secret")), tls = Maybe.None, max_connections = 1)',
}
SQLITE = {
    "tables": "sqlite_tables.sql",
    "drop": ["drop table if exists books", "drop table if exists loans", 'drop table if exists "order"'],
    "imports": ["Sqlite", "SqliteConnection", "SqliteExecuteError", "SqliteQueryError"],
    "type": "SqliteConnection", "execute": "SqliteExecuteError", "query": "SqliteQueryError",
    "made": "Sqlite.in_memory()",
}


def program(root, to):
    """Each query, run, then the table of the books when it changed it. The tables are made again before each one."""
    program = open(root + "/tests/programs/sql_queries_ok.vex").read()
    start = program.index("variable tests: List<Test> = [")
    found = re.findall(r'Test\(name = "(.*?)".*?\n        variable query: (Sql\w+<\w+>) = (.*?)\n\n        return Assert', program[start:], re.S)
    if len(found) != program.count("Test(name = "):
        sys.exit("Not every query was read.")
    head = program[:start]
    names = set(re.findall(r"^from vex import (\w+)\n", head, re.M)) - {"Assert", "AssertionError", "Test"}
    names |= {"Duration", "DurationUnit", "Output", *to["imports"]}
    code = re.sub(r"^from vex import \w+\n", "", head, flags=re.M).split("\n", 1)[1].strip("\n")
    head = "platform console\n\n" + "".join("from vex import %s\n" % n for n in sorted(names)) + "\n" + code + "\n\n"
    text = lambda sql: '"""\n    %s\n    """' % sql.strip().replace("\n", "\n    ")
    tables = re.sub(r"^--.*\n", "", open(root + "/tests/sql/" + to["tables"]).read(), flags=re.M)
    steps = to["drop"] + [s for s in tables.split(";") if s.strip()]
    out = [head, "type Database {\n    connection: %s\n    limit: Duration\n}\n\n" % to["type"],
           "async function (database: Database) reset(): Result<Integer, %s> {\n" % to["execute"]]
    for i, sql in enumerate(steps):
        out.append("    variable step_%d: SqlChange<Nothing> = SqlChange.from_text(sql = %s, values = [])\n" % (i, text(sql).replace("\n", "\n    ")))
    out += ["    variable count_%d: Integer = try await database.connection.execute(change = step_%d, within = database.limit)\n" % (i, i) for i in range(len(steps) - 1)]
    out.append("\n    return await database.connection.execute(change = step_%d, within = database.limit)\n}\n\n" % (len(steps) - 1))
    out.append("variable limit: Duration = Duration(value = 10, unit = DurationUnit.Seconds)\n"
               "variable database: Database = Database(connection = %s, limit = limit)\n\n" % to["made"])
    say = "match await Output.log(message = %s) {\n    Result.Ok -> Nothing\n    Result.Error -> Nothing\n}\n\n"
    rows = 'variable %s: String = match await database.connection.query(query = %s, within = limit) {\n    Result.Ok(rows: List<%s>) -> rows.to_json()\n    Result.Error(error: ' + to["query"] + ') -> error.message()\n}\n\n'
    for i, (title, kind, code) in enumerate(found):
        change, row = kind.startswith("SqlChange"), kind[kind.index("<") + 1:-1]
        out.append("match await database.reset() {\n    Result.Ok -> Nothing\n    Result.Error -> Nothing\n}\n\n")
        out.append("variable query_%d: %s = %s\n\n" % (i, kind, code.replace("\n    ", "\n")))
        if change:
            out.append('variable answer_%d: String = match await database.connection.execute(change = query_%d, within = limit) {\n    Result.Ok(count: Integer) -> "changed ${count}"\n    Result.Error(error: %s) -> error.message()\n}\n\n' % (i, i, to["execute"]))
        else:
            out.append(rows % ("answer_%d" % i, "query_%d" % i, row))
        out.append(say % ('"== %s: ${answer_%d}"' % (title, i)))
        if change or not re.search(r"\.select\(\)|from_text", code):
            out.append('variable after_%d: SqlQuery<Book> = books.order_by(column = books.id, direction = SqlDirection.Ascending).select()\n' % i)
            out.append(rows % ("left_%d" % i, "after_%d" % i, "Book"))
            out.append(say % ('"then books: ${left_%d}"' % i))
    return "".join(out) + "return 0\n"


if __name__ == "__main__":
    root = sys.argv[1]
    written = program(root, SQLITE).replace("platform console\n", "platform console\n\n// Written by tools/checks/queries.py: change what it reads instead.", 1)
    open(root + "/tests/programs/sqlite_queries.vex", "w").write(written)
    print("Written: format it with vexc --format tests/programs/sqlite_queries.vex")
