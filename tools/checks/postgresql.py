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
  queries       written by queries.py from tests/programs/sql_queries_ok.vex: each of its queries, really run

Everything runs at once, each program on a server of its own, which takes about a minute."""
import concurrent.futures, os, re, shutil, subprocess, sys, tempfile, time
import queries

root = sys.argv[1]
images = [a for a in sys.argv[2:] if not a.startswith("--")] or ["postgres:15", "postgres:19"]
programs = ["real", "together", "logins", "queries"]
here = root + "/tests/postgresql/"
label = "vex-postgresql-%d" % os.getpid()
work = tempfile.mkdtemp(prefix="vex-postgresql-", dir=os.environ.get("TMPDIR"))
servers = []


def docker(*words, **options):
    return subprocess.run(["docker", *words], capture_output=True, text=True, **options)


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
    open(work + "/queries.vex", "w").write(queries.program(root, queries.POSTGRESQL))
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
