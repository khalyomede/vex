# mac.py <repository> <folder of c_of.sh> [flags]: on the Mac, compiles the C of every program of
# tests/programs that runs, with its own clang, 6 at a time, then runs it: same output, same exit code,
# nothing left alive. Programs that open few files at most are left out, and those with TLS when Homebrew
# has no openssl@3. Then the same for the programs of tests/input that a given.sh gives their input, in a
# named pipe, and for those of tests/output, whose output is a full named pipe that its reader leaves: macOS
# does not say that the other side of one left as Linux does. Prints clang's warnings, once each.
import sys, os, re, glob, shutil, subprocess, tempfile, time, signal, threading
from multiprocessing.pool import ThreadPool
repo, c = sys.argv[1], sys.argv[2] + "/c/tests_programs__"; flags = sys.argv[3:]
top = tempfile.mkdtemp(prefix="vex-mac-")
# Started with "&", this script ignores SIGINT, and so would the programs, which then never stop: a handler here gives them the default back
signal.signal(signal.SIGINT, signal.default_int_handler)
def one(vex):
    name = os.path.basename(vex)[:-4]; src = open(vex, encoding="utf-8", errors="surrogateescape").read()
    want = open(vex[:-4] + ".expected", "rb").read().rstrip(b"\n") if os.path.exists(vex[:-4] + ".expected") else b""
    if not re.search(rb"(^|\n)exit \d+$", want) or not os.path.exists(c + name + ".used.c"): return None
    if re.search(r"^// with \d+ files open at most$", src, re.M): return None
    code = open(c + name + ".used.c", encoding="utf-8", errors="replace").read()
    tls, sqlite = [], ["-lsqlite3"] if "\n#include <sqlite3.h>" in code else []
    if "\n#include <openssl/" in code:
        if not os.path.isdir("/opt/homebrew/opt/openssl@3"): return None
        tls = ["-I/opt/homebrew/opt/openssl@3/include", "-L/opt/homebrew/opt/openssl@3/lib", "-lssl", "-lcrypto"]
    d = os.path.join(top, name); os.mkdir(d); exe = os.path.join(d, name)
    open(os.path.join(d, name + ".vex"), "w", encoding="utf-8", errors="surrogateescape").write(src)
    r = subprocess.run(["clang", "-std=gnu11", "-O2", "-pthread", *flags, "-o", exe, c + name + ".used.c", *tls, *sqlite, "-lm"], capture_output=True, text=True, errors="replace")
    warnings = [name + ": " + re.sub(r"^.*?: warning", "warning", l) for l in r.stderr.split("\n") if " warning: " in l]
    if r.returncode: return name, "does not compile: " + r.stderr[:300], warnings
    inp = open(vex[:-4] + ".input", "rb").read() if os.path.exists(vex[:-4] + ".input") else b""
    if os.path.exists(vex[:-4] + ".awk"): inp = subprocess.run(["awk", "-f", vex[:-4] + ".awk"], capture_output=True).stdout
    alive = os.path.join(d, "alive"); env = dict(os.environ, VEX_LEAKS=alive)
    stop = re.search(r"^// stopped by (.*) after (\d+) ms$", src, re.M)
    p = subprocess.Popen(["./" + name], cwd=d, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
    try:
        if stop:
            p.stdin.write(inp); p.stdin.flush(); time.sleep(int(stop[2]) / 1000)
            for s in stop[1].split():
                if p.poll() is None: p.send_signal(getattr(signal, s))
                time.sleep(0.1)
            late = threading.Timer(60, p.kill); late.start(); out = p.stdout.read(); p.wait(60); late.cancel()
        else: out = p.communicate(inp, timeout=60)[0]
    except (subprocess.TimeoutExpired, BrokenPipeError) as e: p.kill(); return name, repr(e), warnings
    code = p.returncode if p.returncode >= 0 else 128 - p.returncode
    got = (out + (b"" if out.endswith(b"\n") or not out else b"") + b"exit %d" % code).rstrip(b"\n")
    if got != want: return name, "expected " + repr(want[-200:]) + " got " + repr(got[-200:]), warnings
    left = open(alive).read().split() if os.path.exists(alive) else None
    if left and left[0] != "0": return name, left[0] + " values left alive", warnings
    return name, "", warnings
# The program of a folder of tests/input or tests/output, compiled in a copy of it, and what it must print
def built(folder):
    kind, base = folder.split("/")[-2:]; name = kind + " " + base; d = shutil.copytree(folder, os.path.join(top, name))
    want = open(folder + ".expected").read().split("== compiled ==\n")[1].split("== run ==\n")[0]
    r = subprocess.run(["clang", "-std=gnu11", "-O2", "-pthread", *flags, "-o", d + "/main", sys.argv[2] + "/c/tests_" + kind + "_" + base + ".used.c", "-lm"], capture_output=True, text=True, errors="replace")
    warnings = [name + ": " + re.sub(r"^.*?: warning", "warning", l) for l in r.stderr.split("\n") if " warning: " in l]
    return name, d, want, r, warnings
def given(folder):
    name, d, want, r, warnings = built(folder)
    if r.returncode: return name, "does not compile: " + r.stderr[:300], warnings
    os.mkfifo(d + "/given"); alive = d + "/alive"
    p = subprocess.Popen(["sh", "-c", '(./main < given 2>&1; echo "exit $?") | sh "$1"', "sh", folder + "/given.sh"], cwd=d, stdout=subprocess.PIPE, env=dict(os.environ, VEX_LEAKS=alive), start_new_session=True)
    try: got = p.communicate(timeout=20)[0].decode(errors="replace")
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL); return name, "still waits after 20 s, having printed " + repr(p.communicate()[0][-200:]), warnings
    if os.path.exists(alive): got += "values alive at the end: " + open(alive).read().split("\n")[0] + "\n"
    return name, "" if got == want else "expected " + repr(want[-200:]) + " got " + repr(got[-200:]), warnings
def left(folder):
    name, d, want, r, warnings = built(folder)
    if r.returncode: return name, "does not compile: " + r.stderr[:300], warnings
    want = re.search(r"^full pipe: exit (\d+)\nvalues alive at the end: (.*)$", want, re.M).groups(); alive = d + "/alive"
    # Full before the program starts, so it waits however little it prints
    os.mkfifo(d + "/pipe"); reader = os.open(d + "/pipe", os.O_RDONLY | os.O_NONBLOCK); fill = os.open(d + "/pipe", os.O_WRONLY | os.O_NONBLOCK)
    try:
        while True: os.write(fill, bytes(512))
    except BlockingIOError: pass
    output = os.open(d + "/pipe", os.O_WRONLY)
    p = subprocess.Popen(["./main"], cwd=d, stdin=subprocess.DEVNULL, stdout=output, stderr=subprocess.DEVNULL, env=dict(os.environ, VEX_LEAKS=alive))
    os.close(output); os.close(fill); time.sleep(0.3); early = p.poll(); os.close(reader)
    if early is not None: return name, "did not wait for its full output: exit %d" % early, warnings
    try: p.wait(20)
    except subprocess.TimeoutExpired: p.kill(); p.wait(); return name, "still waits 20 s after the reader of its output left", warnings
    got = str(p.returncode), open(alive).read().split("\n")[0] if os.path.exists(alive) else ""
    return name, "" if got == want else "expected exit %s and %s values alive, got %s and %s" % (want + got), warnings
files = sorted(glob.glob(repo + "/tests/programs/*.vex")); folders = sorted(os.path.dirname(g) for g in glob.glob(repo + "/tests/input/*/given.sh"))
outputs = sorted(os.path.dirname(g) for g in glob.glob(repo + "/tests/output/*/main.vex"))
pool = ThreadPool(6); R = [r for r in pool.map(one, files, 1) + pool.map(given, folders, 1) + pool.map(left, outputs, 1) if r]
for n, why, _ in R:
    if why: print("FAIL", n, why)
for w in sorted(w for r in R for w in r[2]): print(w)
print(len(R), "programs run,", sum(1 for r in R if r[1]), "failed,", sum(len(r[2]) for r in R), "warnings")
