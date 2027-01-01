#!/bin/sh
# write_c.sh <vexc> <out>: the C vexc writes for every program, as it is and with the whole runtime. c_of.sh runs it
# parts run at the same time, each with its own folders
if [ -z "$PART" ]; then
  for p in 0 1 2 3 4 5; do PART=$p sh "$0" "$1" "$2" & done; wait
  echo "$(ls "$2" | grep -c "\.c$") C files, $(ls "$2" | grep -c "\.txt$") messages"; exit
fi
vexc=$1; out=$2
mkdir -p /tmp/fake$PART; printf '#!/bin/sh\nexit 0\n' > /tmp/fake$PART/cc; for c in gcc clang; do cp /tmp/fake$PART/cc /tmp/fake$PART/$c; done; chmod +x /tmp/fake$PART/*
PATH=/tmp/fake$PART:$PATH; export PATH
n=0
one() { # <label> <folder> <file>
  n=$((n + 1)); [ $((n % 6)) -eq "$PART" ] || return 0
  w=/tmp/w$PART/w; rm -rf $w; mkdir -p $w; cp -R "$2/." $w/; find $w -name '*.c' -delete
  if [ -f $w/links.txt ]; then while read -r l t; do ln -s "$t" "$w/$l"; done < $w/links.txt; fi
  for mode in used whole; do
    rm -f "$w/${3%.vex}.c"
    if [ $mode = whole ]; then export VEX_WHOLE_RUNTIME=1; else unset VEX_WHOLE_RUNTIME; fi
    (cd $w && "$vexc" "$3" > /tmp/said$PART 2>&1); code=$?
    if [ -f "$w/${3%.vex}.c" ]; then cp "$w/${3%.vex}.c" "$out/$1.$mode.c"; else { echo "exit $code"; cat /tmp/said$PART; } > "$out/$1.$mode.txt"; fi
  done
}
mkdir -p "$out"
mkdir -p /tmp/one$PART
for f in tests/programs/*.vex examples/*.vex tests/examples/*.vex; do
  rm -rf /tmp/one$PART; mkdir /tmp/one$PART; cp "$f" /tmp/one$PART/; b=$(basename "$f" .vex); one "$(dirname "$f" | tr / _)__$b" /tmp/one$PART "$b.vex"
done
for d in tests/projects/*/ tests/runtime/*/ tests/output/*/ tests/input/*/ tests/run/*/ tests/format/*/ tests/todos/*/ examples/places/ examples/http-server/ examples/real-time-chat/; do
  one "$(echo "${d%/}" | tr / _)" "$d" main.vex
done
mkdir -p /tmp/one$PART && rm -rf /tmp/one$PART && mkdir /tmp/one$PART && cp -R examples/places/. /tmp/one$PART/
for m in used whole; do
  if [ $m = whole ]; then export VEX_WHOLE_RUNTIME=1; else unset VEX_WHOLE_RUNTIME; fi
  (cd /tmp/one$PART/geography && "$vexc" Longitude_test.vex >/dev/null 2>&1); cp /tmp/one$PART/geography/Longitude_test.c "$out/examples_places_test.$m.c"
done
