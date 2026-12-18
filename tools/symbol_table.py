"""Builds the table vexc.ml uses to cut texts into symbols: one character as people see
it, following Unicode's extended grapheme clusters (UAX #29).

Give it the folder holding these files of the Unicode version Vex follows, from
https://www.unicode.org/Public/<version>/ucd/ :

    auxiliary/GraphemeBreakProperty.txt
    emoji/emoji-data.txt
    DerivedCoreProperties.txt

    python3 tools/symbol_table.py <folder>

It prints the OCaml definition of symbol_table to paste into src/vexc.ml. Each range
is "start length value" in hexadecimal; the value packs, for every code point of the
range: its Grapheme_Cluster_Break (low 4 bits), whether it is Extended_Pictographic
(16), and its Indic_Conjunct_Break (32 Linker, 64 Consonant, 96 Extend). Code points
not listed have the value 0.
"""
import re
import sys

BREAKS = ["Other", "CR", "LF", "Control", "Extend", "ZWJ", "Regional_Indicator", "Prepend",
          "SpacingMark", "L", "V", "T", "LV", "LVT"]
INCB = {"Linker": 32, "Consonant": 64, "Extend": 96}

def ranges(path, prop_re):
    for line in open(path, encoding="utf-8"):
        line = line.split("#")[0].strip()
        if not line:
            continue
        fields = [f.strip() for f in line.split(";")]
        m = prop_re(fields)
        if m is None:
            continue
        a, _, b = fields[0].partition("..")
        yield int(a, 16), int(b or a, 16), m

folder = sys.argv[1]
version = re.search(r"-(\d+\.\d+\.\d+)\.txt", open(f"{folder}/GraphemeBreakProperty.txt").readline()).group(1)
value = {}
for a, b, p in ranges(f"{folder}/GraphemeBreakProperty.txt", lambda f: f[1]):
    for c in range(a, b + 1):
        value[c] = value.get(c, 0) | BREAKS.index(p)
for a, b, _ in ranges(f"{folder}/emoji-data.txt", lambda f: f[1] if f[1] == "Extended_Pictographic" else None):
    for c in range(a, b + 1):
        value[c] = value.get(c, 0) | 16
for a, b, p in ranges(f"{folder}/DerivedCoreProperties.txt", lambda f: f[2] if f[1] == "InCB" else None):
    for c in range(a, b + 1):
        value[c] = value.get(c, 0) | INCB[p]

out = []
start = None
for c in range(0x110000 + 1):
    v = value.get(c, 0)
    if start is not None and (v != current or c == 0x110000):
        if current:
            out.append(f"{start:x} {c - 1 - start:x} {current:x}")
        start = None
    if start is None and c < 0x110000:
        start, current = c, v

print(f"(* Unicode {version}, from tools/symbol_table.py: {len(out)} ranges of \"start length value\". *)")
print("let symbol_table =")
line = "  \""
lines = []
for r in out:
    if len(line) + len(r) > 100:
        lines.append(line + "\\")
        line = "   "
    line += r + " "
lines.append(line.rstrip() + "\"")
print("\n".join(lines))
