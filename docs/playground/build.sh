#!/bin/sh
# Builds docs/playground/vexc.js: the Vex compiler, turned into JavaScript by js_of_ocaml.
# From the repository root: docker compose run --rm playground
set -e
work=$(mktemp -d)
cp src/vexc.ml src/playground.ml src/clock.js "$work/"
ocaml src/build.ml --runtime "$work/runtime.ml"
cd "$work"
# --effects=cps: a task pauses at an await with an OCaml 5 effect. js_of_ocaml warns about
# two things the playground never reaches. Functions of unix are missing, and those of
# src/tls.c and src/sqlite.c: they serve the network and SQLite, which it does not have,
# vexc --run's console, while its input comes from the page, and replacing a file by a new
# one, while its files are in memory. And integers of more than 32 bits are truncated: they
# are in the SHA-1 that opens a WebSocket, and in the size of an HTTP body
# (100000000000000000). A new warning about anything else deserves a look.
# -no-check-prims: ocamlc does not know the clock, which is in clock.js, nor TLS, nor SQLite.
ocamlfind ocamlc -no-check-prims -package js_of_ocaml,unix -linkpkg runtime.ml vexc.ml playground.ml -o playground.byte
js_of_ocaml --opt 3 --effects=cps clock.js playground.byte -o /work/docs/playground/vexc.js
echo "Built docs/playground/vexc.js ($(wc -c < /work/docs/playground/vexc.js) bytes)."

# The page asks for these files with a version taken from their contents, so a browser
# never mixes a new page with an older compiler it kept.
cd /work/docs/playground
v=$(cat vexc.js playground.js examples.js style.css | md5sum | cut -c1-8)
sed -i -E "s/(style\.css|vexc\.js|examples\.js|playground\.js)(\?v=[0-9a-f]*)?\"/\1?v=$v\"/g" index.html
echo "Versioned the page's files as $v."
