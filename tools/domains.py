"""Builds src/domains.txt, the domains that a host can end with, like com and fr, from the list
of IANA: https://data.iana.org/TLD/tlds-alpha-by-domain.txt

Give it a copy of the list, then src/domains.txt itself, to keep the domains that IANA removed:

    python3 tools/domains.py tlds-alpha-by-domain.txt src/domains.txt > domains.txt
    mv domains.txt src/domains.txt

Without the second file, only those of the list are written. The first line is the version of the
list. Each other line is a domain, as a URL writes it: com, xn--fiqs8s. Its variant of Domain is
the same with a capital, and without "-": Com, Xnfiqs8s.
"""
import sys

def read(file):
    first, *names = open(file).read().split("\n")
    return first, {name.lower() for name in names if name}

first, names = read(sys.argv[1])
version = first.split()[2].rstrip(",")
if len(sys.argv) > 2:
    names |= read(sys.argv[2])[1]
for name in names:
    assert all(c in "abcdefghijklmnopqrstuvwxyz0123456789-" for c in name), name
variants = {name.replace("-", "") for name in names}
assert len(variants) == len(names), "two domains have the same variant"
print("\n".join([version] + sorted(names)))
