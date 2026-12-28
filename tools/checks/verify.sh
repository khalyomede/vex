#!/bin/sh
# verify.sh <repository> [names...]: builds its vexc, then runs every test in 8 parts at the same time, about
# 90 seconds instead of 10 minutes. It prints the tests that fail, the total, and the folder with what each part said.
# From the root of the repository: sh tools/checks/verify.sh "$PWD" maybe list
# In front of it, VEX_CFLAGS=-DVEX_USE_POLL tries the poll back end, and ASAN=--no-asan leaves AddressSanitizer out.
T=$(cd "$(dirname "$0")" && pwd); R=$1; shift; O=$(mktemp -d "${TMPDIR:-/tmp}/vex-verify.XXXXXX"); mkdir "$O/b" "$O/res"
python3 "$T/mkshard.py" "$R" "$O/shard.sh" || exit 1
docker run --rm -v "$R":/work:ro -v "$O/b":/b -w /work --entrypoint sh test-vex-ocaml -c 'ocaml src/build.ml /b/vexc' || exit 1
for i in 0 1 2 3 4 5 6 7; do docker run --rm -e VEX_CFLAGS="$VEX_CFLAGS" -e SHARD=$i -e SHARDS=8 -v "$R":/work:ro -v "$O/b":/b:ro -v "$O/shard.sh":/run_shard.sh:ro -w /work --entrypoint sh test-vex-ocaml /run_shard.sh $ASAN "$@" > "$O/res/$i.txt" 2>&1 & done; wait
grep -h -i -A12 '^fail' "$O"/res/*.txt | head -80
grep -h passed "$O"/res/*.txt | awk '{p+=$1; f+=$3} END {print "total: " p " passed, " f " failed"}'
echo "$O"
