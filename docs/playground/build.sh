#!/bin/sh
# Builds docs/playground/vexc.js: the Vex compiler, turned into JavaScript by js_of_ocaml.
# From the repository root: docker compose run --rm playground
set -e
work=$(mktemp -d)
cp src/vexc.ml src/playground.ml "$work/"
cd "$work"
# --enable=effects: a task pauses at an await with an OCaml 5 effect. js_of_ocaml warns
# that caml_unix_read and caml_unix_select are missing: only vexc --run's console uses
# them, the playground's input comes from the page.
ocamlfind ocamlc -package js_of_ocaml,unix -linkpkg vexc.ml playground.ml -o playground.byte
js_of_ocaml --opt 3 --enable=effects playground.byte -o /work/docs/playground/vexc.js
echo "Built docs/playground/vexc.js ($(wc -c < /work/docs/playground/vexc.js) bytes)."

# The page asks for these files with a version taken from their contents, so a browser
# never mixes a new page with an older compiler it kept.
cd /work/docs/playground
v=$(cat vexc.js playground.js examples.js style.css | md5sum | cut -c1-8)
sed -i -E "s/(style\.css|vexc\.js|examples\.js|playground\.js)(\?v=[0-9a-f]*)?\"/\1?v=$v\"/g" index.html
echo "Versioned the page's files as $v."
