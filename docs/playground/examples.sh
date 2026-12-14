#!/bin/sh
# Writes docs/playground/examples.js from the repository's examples, so the playground
# shows the same programs as the README. From the repository root: sh docs/playground/examples.sh
set -e
out=docs/playground/examples.js
{
  echo "// Written by examples.sh: edit the .vex files, not this file."
  echo "window.vexExamples = ["
  for entry in "Hello world:main.vex" "A mistake:docs/playground/examples/mistake.vex" "Booleans:booleans.vex" \
               "Functions and errors:functions.vex" "Lists:lists.vex" "Checked values:longitude.vex" \
               "Blocks and yield:yield.vex"; do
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
