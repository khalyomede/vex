#!/bin/sh
# Builds docs/playground/vexc.js: the Vex compiler, turned into JavaScript by js_of_ocaml.
# From the repository root: docker compose run --rm playground
set -e
work=$(mktemp -d)
cp src/vexc.ml src/playground.ml "$work/"
cd "$work"
ocamlfind ocamlc -package js_of_ocaml -linkpkg vexc.ml playground.ml -o playground.byte
js_of_ocaml --opt 3 playground.byte -o /work/docs/playground/vexc.js
echo "Built docs/playground/vexc.js ($(wc -c < /work/docs/playground/vexc.js) bytes)."
