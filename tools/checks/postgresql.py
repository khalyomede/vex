#!/usr/bin/env python3
"""postgresql.py <repository> [--update] [image...]: runs PostgreSqlConnection on real PostgreSQL servers, compiled
with AddressSanitizer and with --run, and compares what the programs print with tests/postgresql/*.expected. From the
root of the repository:

  python3 tools/checks/postgresql.py "$PWD"

It needs Docker and the image of the tests. By default, it takes the oldest and the newest versions that PostgreSQL
still supports. The servers are its own, on a network of their own, and are stopped at the end. The programs:

  real.vex      each type of column there and back, errors, limits, shared connections, cancelled tasks
  together.vex  transactions: what others see, errors, limits, locks, a deadlock
  logins.vex    each way to log in, and TLS: setup.sh makes the users and the certificates
  queries       written here from tests/programs/sql_queries_ok.vex: each of its queries, really run

Everything runs at once, each program on a server of its own, which takes about a minute."""
import concurrent.futures, os, re, shutil, subprocess, sys, tempfile, time

root = sys.argv[1]
images = [a for a in sys.argv[2:] if not a.startswith("--")] or ["postgres:15", "postgres:19"]
programs = ["real", "together", "logins", "queries"]
here = root + "/tests/postgresql/"
label = "vex-postgresql-%d" % os.getpid()
work = tempfile.mkdtemp(prefix="vex-postgresql-", dir=os.environ.get("TMPDIR"))
servers = []


def docker(*words, **options):
    return subprocess.run(["docker", *words], capture_output=True, text=True, **options)


def queries():
    """Each query of the tests of the query builder, run, then the table of the books when it changed it. The tables
    are made again before each one."""
    program = open(root + "/tests/programs/sql_queries_ok.vex").read()
    start = program.index("variable tests: List<Test> = [")
    found = re.findall(r'Test\(name = "(.*?)".*?\n        variable query: (Sql\w+<\w+>) = (.*?)\n\n        return Assert', program[start:], re.S)
    if len(found) != program.count("Test(name = "):
        sys.exit("Not every query was read.")
    head = program[:start]
    for name in ["Assert", "AssertionError", "Test"]:
        head = head.replace("from vex import %s\n" % name, "")
    head = head.replace("from vex import Nothing\n", "from vex import Nothing\nfrom vex import Output\nfrom vex import PostgreSqlConnection\nfrom vex import PostgreSqlExecuteError\nfrom vex import PostgreSqlQueryError\n").replace("from vex import PostgreSqlConnection\n", "from vex import Port\nfrom vex import PostgreSqlConnection\n")
    head = head.replace("from vex import DateTime\n", "from vex import DateTime\nfrom vex import Duration\nfrom vex import DurationUnit\n").replace("from vex import Result\n", "from vex import Result\nfrom vex import Secret\n")
    text = lambda sql: '"""\n    %s\n    """' % sql.strip().replace("\n", "\n    ")
    tables = re.sub(r"^--.*\n", "", open(root + "/tests/sql/tables.sql").read(), flags=re.M)
    steps = ['drop table if exists books, loans, "order"'] + [s for s in tables.split(";") if s.strip()]
    out = [head, "type Database {\n    connection: PostgreSqlConnection\n    limit: Duration\n}\n\n",
           "async function (database: Database) reset(): Result<Integer, PostgreSqlExecuteError> {\n"]
    for i, sql in enumerate(steps):
        out.append("    variable step_%d: SqlChange<Nothing> = SqlChange.from_text(sql = %s, values = [])\n" % (i, text(sql).replace("\n", "\n    ")))
    out += ["    variable count_%d: Integer = try await database.connection.execute(change = step_%d, within = database.limit)\n" % (i, i) for i in range(len(steps) - 1)]
    out.append("\n    return await database.connection.execute(change = step_%d, within = database.limit)\n}\n\n" % (len(steps) - 1))
    out.append('variable limit: Duration = Duration(value = 10, unit = DurationUnit.Seconds)\n'
               'variable database: Database = Database(connection = PostgreSqlConnection(host = "db", port = Port(value = 5432), database = "postgres", user = "postgres", '
               'password = Maybe.Some(value = Secret(value = "secret")), tls = Maybe.None, max_connections = 1), limit = limit)\n\n')
    say = "match await Output.log(message = %s) {\n    Result.Ok -> Nothing\n    Result.Error -> Nothing\n}\n\n"
    rows = 'variable %s: String = match await database.connection.query(query = %s, within = limit) {\n    Result.Ok(rows: List<%s>) -> rows.to_json()\n    Result.Error(error: PostgreSqlQueryError) -> error.message()\n}\n\n'
    for i, (title, kind, code) in enumerate(found):
        change, row = kind.startswith("SqlChange"), kind[kind.index("<") + 1:-1]
        out.append('match await database.reset() {\n    Result.Ok -> Nothing\n    Result.Error(error: PostgreSqlExecuteError) -> {\n        yield Nothing\n    }\n}\n\n'.replace("(error: PostgreSqlExecuteError) -> {\n        yield Nothing\n    }", " -> Nothing"))
        out.append("variable query_%d: %s = %s\n\n" % (i, kind, code.replace("\n    ", "\n")))
        if change:
            out.append('variable answer_%d: String = match await database.connection.execute(change = query_%d, within = limit) {\n    Result.Ok(count: Integer) -> "changed ${count}"\n    Result.Error(error: PostgreSqlExecuteError) -> error.message()\n}\n\n' % (i, i))
        else:
            out.append(rows % ("answer_%d" % i, "query_%d" % i, row))
        out.append(say % ('"== %s: ${answer_%d}"' % (title, i)))
        if change or not re.search(r"\.select\(\)|from_text", code):
            out.append('variable after_%d: SqlQuery<Book> = books.order_by(column = books.id, direction = SqlDirection.Ascending).select()\n' % i)
            out.append(rows % ("left_%d" % i, "after_%d" % i, "Book"))
            out.append(say % ('"then books: ${left_%d}"' % i))
    return "".join(out) + "return 0\n"


def server(image, folder):
    """A PostgreSQL of its own, called db by the program that runs on it."""
    name = "%s-%d" % (label, len(servers))
    servers.append(name)
    docker("network", "create", name, check=True)
    docker("create", "--name", name, "--network", name, "--network-alias", "db", "--network-alias", "other-name", "-e", "POSTGRES_PASSWORD=secret",
           "-v", folder + ":/shared", image, check=True)
    # Copied: a file shared by a Mac cannot be run there.
    docker("cp", work + "/setup.sh", name + ":/docker-entrypoint-initdb.d/setup.sh", check=True)
    docker("start", name, check=True)
    return name


def run(image, program, compiled):
    folder = "%s/%s-%s-%s" % (work, re.sub(r"\W", "", image), program, "compiled" if compiled else "run")
    os.makedirs(folder)
    os.chmod(folder, 0o777)
    shutil.copy(work + "/" + program + ".vex", folder + "/main.vex")
    name = server(image, folder)
    script = "/b/vexc main.vex && ./main; echo \"exit $?\"; echo \"alive $(head -1 /tmp/alive)\"" if compiled else "/b/vexc --run main.vex; echo \"exit $?\"; echo \"alive 0\""
    for _ in range(160):
        # It listens there once it is ready for good: not while the image prepares it.
        if docker("exec", name, "pg_isready", "-h", "127.0.0.1", "-U", "postgres").returncode == 0:
            break
        time.sleep(0.25)
    else:
        said = docker("logs", name)
        return "The server did not start:\n" + said.stdout + said.stderr
    said = docker("run", "--rm", "--network", name, "-v", work + "/bin:/b:ro", "-v", folder + ":/t", "-w", "/t", "-e", "VEX_LEAKS=/tmp/alive",
                  "-e", "ASAN_OPTIONS=detect_leaks=0", "-e", "VEX_CFLAGS=-fsanitize=address -fno-omit-frame-pointer -g", "--entrypoint", "sh", "test-vex-ocaml", "-c", script)
    return re.sub(r'host "[0-9.]+"', 'host "(an address)"', said.stdout + said.stderr)


failed = False
try:
    os.makedirs(work + "/bin")
    shutil.copy(here + "setup.sh", work)
    os.chmod(work + "/setup.sh", 0o755)
    for program in programs[:3]:
        shutil.copy(here + program + ".vex", work)
    open(work + "/queries.vex", "w").write(queries())
    built = docker("run", "--rm", "-v", root + ":/work:ro", "-v", work + ":/out", "-w", "/work", "--entrypoint", "sh", "test-vex-ocaml", "-c",
                   "ocaml src/build.ml /tmp/vexc && cp /tmp/vexc /out/bin/vexc && for f in real together logins queries; do /tmp/vexc --format /out/$f.vex || exit 1; done")
    if built.returncode != 0:
        sys.exit(built.stdout + built.stderr)
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        jobs = [(image, program, compiled, pool.submit(run, image, program, compiled))
                for image in images for program in programs for compiled in [False, True]]
        for image, program, compiled, job in jobs:
            expected, said = here + program + ".expected", job.result()
            title = "%s on %s, %s" % (program, image, "compiled" if compiled else "with --run")
            if "The server did not start" not in said and "--update" in sys.argv and image == images[0] and not compiled:
                open(expected, "w").write(said)
                print("%s written, from %s" % (expected, title))
            elif os.path.exists(expected) and said == open(expected).read():
                print("✓ " + title)
            else:
                failed = True
                open(work + "/actual", "w").write(said)
                print("✗ " + title)
                sys.stdout.flush()
                subprocess.run(["diff", expected, work + "/actual"])
finally:
    for name in servers:
        docker("rm", "-f", "-v", name)
        docker("network", "rm", name)
    shutil.rmtree(work, ignore_errors=True)
sys.exit(1 if failed else 0)
