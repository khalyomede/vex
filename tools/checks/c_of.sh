#!/bin/sh
# c_of.sh <repository> <new folder>: builds the vexc of a repository, or of a copy of it at some
# commit, with every warning, then writes the C of every program of tests and examples in
# <new folder>/c, with only what each uses (.used.c) and with the whole runtime (.whole.c), and
# what vexc says of the others (.txt). About 10 s. Then compare two folders:
#   diff -rq a/c b/c             every byte
#   python3 same_code.py a/c b/c the code, without its comments
#   python3 pieces.py a/c b/c 1  each function, type or macro that changed, once
T=$(cd "$(dirname "$0")" && pwd); R=$(cd "$1" && pwd); mkdir -p "$2/c" || exit 1; O=$(cd "$2" && pwd)
docker run --rm -v "$R":/work:ro -v "$O":/b -v "$T":/t:ro -w /work --entrypoint sh test-vex-ocaml -c '
  mkdir /tmp/x && cp src/vexc.ml /tmp/x/ && m=""
  if [ -f src/build.ml ]; then ocaml src/build.ml --runtime /tmp/x/runtime.ml && m=runtime.ml; fi
  c=""; if [ -f src/clock.c ]; then cp src/clock.c /tmp/x/ && c=clock.c; fi
  if [ -f src/tls.c ]; then c="$c /work/src/tls.c -cclib -lssl -cclib -lcrypto"; fi
  if [ -f src/sqlite.c ]; then c="$c /work/src/sqlite.c -cclib -lsqlite3"; fi
  cd /tmp/x && ocamlopt -w +a-4-9-40-41-42-44-45-70 -I +unix unix.cmxa $c $m vexc.ml -o /b/vexc && cd /work &&
  sh /t/write_c.sh /b/vexc /tmp/c && tar -C /tmp/c -cf /b/c.tar .' && tar -C "$O/c" -xf "$O/c.tar" && rm "$O/c.tar"
