"""Builds src/timezones.txt, the clocks of each timezone, from the IANA time zone database,
which is in the public domain: https://www.iana.org/time-zones

Give it a folder of compiled timezones, which most systems have, as zic writes them:

    python3 tools/timezones.py /usr/share/zoneinfo > src/timezones.txt

The first line is the version of the database. Each other line is one or more timezones whose
clocks were always the same, in four parts separated by ";":

    Europe/Amsterdam Europe/Brussels;1050,0,3600,7200;1c4sbkmB45g...;3,2,3,5,0,7200,10,5,0,10800

- their names, separated by spaces: only places, like Europe/Paris, and UTC;
- each distance from UTC their clocks had, in seconds. The first one is from before any change;
- each time the clocks changed: the seconds since the change before, in base 36 (the first
  one: since 1800), then the distance from then on, as a letter: A is the first distance;
- when the clocks still change every year, how they do after the last change above: the
  places of the usual distance and of the summer one, then when summer starts and when it
  ends. Each is a month, a week of it (5 is the last), a day (0 is Sunday), and the seconds
  since midnight on the clocks there, which can be below 0 or past a day.

Changes of the name of the time only, like from GMT to WET, are left out.
"""
import datetime
import os
import re
import struct
import sys

folder = sys.argv[1]
since = -5364662400  # 1 January 1800
digits = "0123456789abcdefghijklmnopqrstuvwxyz"

def version():
    line = open(os.path.join(folder, "tzdata.zi")).readline()
    return re.match(r"# version (\d{4}[a-z]+)", line).group(1)

def names():
    found = ["UTC"]
    for where, _, files in os.walk(folder):
        area = os.path.relpath(where, folder)
        # The root holds names without a place, like EST. "posix" and "right" are copies.
        if area[0].isupper() and area.split(os.sep)[0] not in ("Etc", "SystemV"):
            found += [f"{area}/{file}" for file in files]
    return sorted(found)

def compiled(name):
    """The first distance from UTC, the changes, and the rule for what comes after them."""
    data = open(os.path.join(folder, name), "rb").read()
    def head(at):
        assert data[at:at + 4] == b"TZif", name
        return struct.unpack(">6I", data[at + 20:at + 44])
    # The first half has times on 32 bits: the second one says more.
    isut, isstd, leap, times, types, chars = head(0)
    at = 44 + times * 5 + types * 6 + chars + leap * 8 + isstd + isut
    isut, isstd, leap, times, types, chars = head(at)
    at += 44
    when = struct.unpack(f">{times}q", data[at:at + 8 * times])
    which = data[at + 8 * times:at + 9 * times]
    at += 9 * times
    distance = [struct.unpack(">i", data[at + 6 * i:at + 6 * i + 4])[0] for i in range(types)]
    at += 6 * types + chars + leap * 12 + isstd + isut
    changes, now = [], distance[0]
    for time, i in zip(when, which):
        if distance[i] != now:
            now = distance[i]
            changes.append((time, now))
    return distance[0], changes, data[at:].strip(b"\n").decode()

def seconds(text):
    parts = [int(x) for x in text.lstrip("+-").split(":")] + [0, 0]
    return (-1 if text[0] == "-" else 1) * (parts[0] * 3600 + parts[1] * 60 + parts[2])

def yearly(text):
    """CET-1CEST,M3.5.0,M10.5.0/3: the usual distance, and when there is one, the summer one and its two days."""
    word, day = r"(?:<[^>]+>|[A-Za-z]+)", r"M(\d+)\.(\d)\.(\d)(?:/([-0-9:]+))?"
    m = re.fullmatch(rf"{word}([-+0-9:]+)(?:{word}([-+0-9:]+)?,{day},{day})?", text)
    assert m, text
    usual = -seconds(m[1])
    if not m[3]:
        return usual, None
    summer = -seconds(m[2]) if m[2] else usual + 3600
    one = lambda i: (int(m[i]), int(m[i + 1]), int(m[i + 2]), seconds(m[i + 3]) if m[i + 3] else 7200)
    return usual, (summer, one(3), one(7))

def day_of(year, month, week, weekday, at):
    first = datetime.date(year, month, 1)
    day = 1 + (weekday - first.isoweekday()) % 7 + 7 * (week - 1)
    while True:
        try:
            return (datetime.date(year, month, day) - datetime.date(1970, 1, 1)).days * 86400 + at
        except ValueError:
            day -= 7

def written(name):
    first, changes, after = compiled(name)
    usual, summer = yearly(after)
    rule = ""
    if summer:
        distance, starts, ends = summer
        # The last changes are left out when they are all those of the rule, but for the first
        # one. Clocks can leave the rule for some years, then follow it again.
        ruled = []
        for year in range(1900, 2101):
            ruled += [(day_of(year, *starts) - usual, distance), (day_of(year, *ends) - distance, usual)]
        ruled.sort()
        kept = len(changes)
        if changes and changes[-1] in ruled:
            i = ruled.index(changes[-1])
            while kept > 0 and i >= 0 and changes[kept - 1] == ruled[i]:
                kept, i = kept - 1, i - 1
        changes = changes[:kept + 1]
    else:
        assert (changes[-1][1] if changes else first) == usual, name
    distances = [first]
    for _, distance in changes + ([(0, usual), (0, summer[0])] if summer else []):
        if distance not in distances:
            distances.append(distance)
    assert len(distances) <= 26
    if summer:
        rule = ",".join(str(x) for x in (distances.index(usual), distances.index(summer[0]), *summer[1], *summer[2]))
    text, before = "", since
    for time, distance in changes:
        assert time > before, name
        n, number = time - before, ""
        while n:
            n, d = divmod(n, 36)
            number = digits[d] + number
        text += number + chr(65 + distances.index(distance))
        before = time
    return ";".join((",".join(map(str, distances)), text, rule))

same = {}
for name in names():
    same.setdefault(written(name), []).append(name)
print(version())
for clocks, places in sorted(same.items(), key=lambda x: x[1]):
    print(f"{' '.join(places)};{clocks}")
