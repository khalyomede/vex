#!/usr/bin/env python3
"""Breaks the programs of the tests and of the examples, one place at a time, and counts the syntax errors vexc gives.

One mistake must give one error. It prints how many breaks gave 0, 1, 2... errors, then each program that gave more
than one, or on which vexc crashed or took more than 10 seconds. A few are expected: a break can make two mistakes,
like a file cut in its imports, which then uses none of them.

    python3 tools/checks/syntax.py <vexc> [how many breaks] [seed]

With --two, each program is broken in two declarations, and both mistakes must show. It prints how many did, and the
others.

    python3 tools/checks/syntax.py --two <vexc> [how many breaks] [seed]

10,000 breaks take about 20 seconds.
"""
import collections, glob, os, random, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

arguments = [a for a in sys.argv[1:] if a != "--two"]
two = len(arguments) < len(sys.argv) - 1
if not arguments:
    sys.exit(__doc__)
vexc = os.path.abspath(arguments[0])
wanted = int(arguments[1]) if len(arguments) > 1 else 5000
random.seed(int(arguments[2]) if len(arguments) > 2 else 1)
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
files = sorted(glob.glob(root + "/tests/programs/*_ok.vex") + glob.glob(root + "/examples/*.vex"))
sources = {os.path.basename(f): open(f).read() for f in files}
token = re.compile(r'"""|"|->|[(){}\[\]=,:<>.]|[A-Za-z_][A-Za-z_0-9]*|\d[\d_.]*')


def errors_of(job):
    """The lines of the errors, or what went wrong, and what vexc said."""
    number, source = job
    path = "%s/%d.vex" % (folder, number)
    with open(path, "w") as file:
        file.write(source)
    try:
        # --format reads a program and changes nothing else than its layout: no C compiler.
        done = subprocess.run([vexc, "--format", path], capture_output=True, text=True, timeout=10)
    except subprocess.TimeoutExpired:
        return "too long", ""
    said = done.stderr.replace(path, "main.vex")
    if done.returncode not in (0, 1) or "unexpectedly" in said or "xception" in said:
        return "crash", said
    return re.findall(r"^main\.vex:(\d+):\d+$", said, re.M), said


def line_of(source, match):
    return source[: match.start()].count("\n") + 1


def broken(source):
    """The program broken in one place, and how."""
    how = random.choice(["without", "without", "without", "cut", "with", "word", "twice"])
    if how == "cut":
        return "cut", source[: random.randrange(len(source))]
    found = [m for m in token.finditer(source) if how == "with" or (how == "word") == m.group()[0].isalpha()]
    m = random.choice(found)
    before, after = source[: m.start()], source[m.end() :]
    where = " at line %d" % line_of(source, m)
    if how == "with":
        added = random.choice(["(", "{", "[", ")", "}", "]", '"', "@", "/*", "=", ";"])
        return "with " + added + where, before + added + m.group() + after
    if how == "twice":
        return "twice " + m.group() + where, before + m.group() * 2 + after
    return "without " + m.group() + where, before + after


def broken_twice(source):
    """The program without two signs, in two declarations: with the first one missing, the second one, and both."""
    signs = [m for m in re.finditer(r"->|[(){}\[\]=,:<>]", source)]
    if len(signs) < 9:
        return None
    a, b = sorted(random.sample(signs, 2), key=lambda m: m.start())
    if not re.search(r"^[a-z]", source[a.end() : b.start()], re.M):
        return None
    start, middle, end = source[: a.start()], source[a.end() : b.start()], source[b.end() :]
    how = "without %s at line %d and %s at line %d" % (a.group(), line_of(source, a), b.group(), line_of(source, b))
    return how, start + middle + b.group() + end, start + a.group() + middle + end, start + middle + end


names = sorted(sources)
count = collections.Counter()
shown = 0
with tempfile.TemporaryDirectory() as folder, ThreadPoolExecutor(8) as pool:
    jobs = []
    while len(jobs) < wanted:
        name = random.choice(names)
        made = broken_twice(sources[name]) if two else broken(sources[name])
        if made:
            jobs.append((name, made))
    if two:
        flat = [source for _, made in jobs for source in made[1:]]
        results = list(pool.map(errors_of, enumerate(flat)))
        for i, (name, made) in enumerate(jobs):
            (first, _), (second, _), (both, said) = results[3 * i : 3 * i + 3]
            # A sign inside a text is no mistake.
            if len(first) == 1 and len(second) == 1:
                count[len(both)] += 1
                if len(both) < 2:
                    print("%s, %s\n%s\n" % (name, made[0], said))
    else:
        for (name, (how, _)), (lines, said) in zip(jobs, pool.map(errors_of, enumerate(m[1] for _, m in jobs))):
            result = lines if isinstance(lines, str) else len(lines)
            count[result] += 1
            if isinstance(result, str) or result > 1:
                print("%s, %s: %s\n%s\n" % (name, how, result, said))
print("errors for each program: " + ", ".join("%s: %d" % (k, n) for k, n in sorted(count.items(), key=lambda kv: str(kv[0]))))
