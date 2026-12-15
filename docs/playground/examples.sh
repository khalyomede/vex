#!/bin/sh
# Writes docs/playground/examples.js from the programs in examples/, so the playground
# shows the same programs as the README. From the repository root: sh docs/playground/examples.sh
set -e
out=docs/playground/examples.js
{
  echo "// Written by examples.sh: edit the .vex files, not this file."
  echo "window.vexExamples = ["
  for entry in "Hello world:examples/main.vex" "A mistake:docs/playground/examples/mistake.vex" "Booleans:examples/booleans.vex" \
               "Functions and errors:examples/functions.vex" "Lists:examples/lists.vex" "Checked values:examples/longitude.vex" \
               "Blocks and yield:examples/yield.vex" "Contracts:examples/contracts.vex"; do
    name=${entry%%:*}
    file=${entry#*:}
    printf '  { name: "%s", code: ' "$name"
    # A JavaScript string: escape backslashes, quotes and line breaks.
    sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/$/\\n/' "$file" | tr -d '\n' | sed -e 's/^/"/' -e 's/$/"/'
    echo " },"
  done
  echo "];"
} > "$out"
echo "Wrote $out."
