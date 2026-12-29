#!/usr/bin/env python3
"""sql.py <repository> [--update]: runs the queries of tests/programs/sql_queries_ok.vex on a real PostgreSQL,
and compares what each one gives with tests/sql/postgresql.expected. From the root of the repository:

  python3 tools/checks/sql.py "$PWD"

It needs Docker and the image of the tests, and starts a PostgreSQL of its own, stopped at the end. Another
version: POSTGRES=postgres:19 in front of it. tests/sql/tables.sql makes the tables, and each query finds them
as this file leaves them.

tests/run.sh already checks the text and the values of these queries. Here, each test of a copy of that program
is made to fail, so that its message shows both: they are then given to the server, the values apart."""
import os, re, subprocess, sys, time

root = sys.argv[1]
image = os.environ.get("POSTGRES", "postgres:15")
name = "vex-sql-check-%d" % os.getpid()
expected = root + "/tests/sql/postgresql.expected"


def queries():
    program = open(root + "/tests/programs/sql_queries_ok.vex").read()
    # Another first value: no test passes.
    wrong = re.sub(r"expected = Sql(\w+)\.from_text\([\s\S]*?values = \[.*?\]\s*\)", r'expected = Sql\1.from_text(sql = "none", values = [])', program)
    script = 'ocaml src/build.ml /tmp/vexc && cat > /tmp/main.vex && cd /tmp && ./vexc --run main.vex'
    said = subprocess.run(["docker", "run", "--rm", "-i", "-v", root + ":/work:ro", "-w", "/work", "--entrypoint", "sh", "test-vex-ocaml", "-c", script],
                          input=wrong, capture_output=True, text=True).stdout
    found = re.findall(r'^✗ (.*?): Expected .*?, but got Sql\w+ \{ text = "(.*)", values = (\[.*\]|List<String>\(\)) \}\.$', said, re.M)
    if len(found) != wrong.count("Test(name = "):
        sys.exit("Not every query was read:\n" + said)
    # Each one is a text that starts with its type, like "Integer 150", or "Null".
    values = lambda text: [None if v == "Null" else v.split(" ", 1)[1] for v in re.findall(r'"(Null|[A-Z]\w+ .*?)"(?=, "|\]$)', text)]
    return [(title, sql, values(given)) for title, sql, given in found]


def psql(text, *options):
    return subprocess.run(["docker", "exec", "-i", name, "psql", "-h", "localhost", "-U", "postgres", "-X", "-q", *options],
                          input=text, capture_output=True, text=True)


def ready():
    for _ in range(120):
        if psql("select 1;").returncode == 0:
            return
        time.sleep(0.5)
    sys.exit("PostgreSQL did not start.")


# Each value is a text whose type the server finds, as in its protocol.
literal = lambda v: "null" if v is None else "'" + v.replace("'", "''") + "'"
tables = open(root + "/tests/sql/tables.sql").read()
given = queries()
subprocess.run(["docker", "run", "--rm", "-d", "--name", name, "-e", "POSTGRES_PASSWORD=check", image], check=True, stdout=subprocess.DEVNULL)
try:
    ready()
    out = []
    for title, sql, values in given:
        run = "execute query%s;" % ("(" + ", ".join(map(literal, values)) + ")" if values else "")
        changes = "" if sql.startswith("select") else "\\echo then books:\nselect id, title, subtitle, page_count, price from books order by id;\n"
        said = psql("set timezone = 'UTC';\nbegin;\n%s\nprepare query as %s;\n\\unset QUIET\n%s\n\\set QUIET on\n%srollback;\n" % (tables, sql, run, changes), "-A", "-P", "null=null", "-P", "footer=off")
        out.append("== %s\n%s\n%s%s" % (title, sql, said.stdout, said.stderr))
finally:
    subprocess.run(["docker", "stop", name], stdout=subprocess.DEVNULL)

text = "\n".join(out)
if "--update" in sys.argv:
    open(expected, "w").write(text)
    print("%d queries run, %s written." % (len(given), expected))
elif text == open(expected).read():
    print("%d queries run on %s, each as expected." % (len(given), image))
else:
    open("/tmp/vex-sql.actual", "w").write(text)
    subprocess.run(["diff", expected, "/tmp/vex-sql.actual"])
    sys.exit(1)
