# pieces.py <folder> <folder> [1]: the C of two folders, compared by top-level piece: each piece that changed, once, with how many programs have it
import sys, os, re, difflib, collections
a, b = sys.argv[1], sys.argv[2]; show = len(sys.argv) > 3 and sys.argv[3]
def pieces(t):
    out, cur, depth = [], [], 0
    for line in t.split("\n"):
        cur.append(line.rstrip())
        code = re.sub(r'"(\\.|[^"\\])*"|\'(\\.|[^\'\\])*\'|/\*.*?\*/', "", line)
        depth += code.count("{") - code.count("}")
        if depth == 0 and (line.endswith((";", "}")) or line.startswith("#")) and not line.endswith("\\"):
            out.append("\n".join(cur).strip()); cur = []
    if cur: out.append("\n".join(cur).strip())
    return [p for p in out if p]
gone, new = collections.Counter(), collections.Counter()
same = other = 0; texts = []
fa, fb = set(os.listdir(a)), set(os.listdir(b))
print("only in one:", sorted(fa ^ fb)[:5])
for f in sorted(fa & fb):
    x, y = open(f"{a}/{f}", encoding="utf-8", errors="replace").read(), open(f"{b}/{f}", encoding="utf-8", errors="replace").read()
    if x == y: same += 1; continue
    if f.endswith(".txt"): texts.append(f); continue
    other += 1
    px, py = collections.Counter(pieces(x)), collections.Counter(pieces(y))
    for p in px - py: gone[p] += 1
    for p in py - px: new[p] += 1
print(f"{same} the same, {other} differ, messages that differ: {texts}")
print(f"{len(gone)} pieces gone, {len(new)} new")
if show:
    for sign, c in (("---", gone), ("+++", new)):
        for p, n in sorted(c.items(), key=lambda k: -k[1]): print(f"{sign} in {n}\n{p}")
