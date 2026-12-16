#!/bin/sh
# Runs the compiler's tests, inside the Docker image. From the repository root:
#
#   docker compose run --rm --entrypoint sh ocaml tests/run.sh             every test
#   docker compose run --rm --entrypoint sh ocaml tests/run.sh maybe list  tests whose name has "maybe" or "list"
#   docker compose run --rm --entrypoint sh ocaml tests/run.sh --update    rewrites the .expected files
#
# Each test has a .expected file next to it: the compiler's message when the program must
# not compile, or what the program prints followed by its exit code. After changing the
# compiler on purpose, run with --update and review the changes to the .expected files
# with git diff.
#
#   tests/programs/name.vex        a program in one file
#   tests/projects/name/main.vex   a program and its modules
#   tests/examples/name.expected   the programs in examples/, and the places project
#   tests/todos/name/main.vex      a program whose todos are listed with vexc --todos --fail
#   tests/capabilities/name/main.vex  a program whose capabilities are listed with vexc --capabilities

root=$(pwd)
update=0
filters=""
for arg in "$@"; do
  if [ "$arg" = "--update" ]; then update=1; else filters="$filters $arg"; fi
done

work=$(mktemp -d)

# The compiler is built from the source, so the tests never run an outdated image.
mkdir "$work/compiler" && cp "$root/src/vexc.ml" "$work/compiler/"
if ! (cd "$work/compiler" && ocamlopt vexc.ml -o vexc 2>&1); then
  echo "The compiler does not build."
  exit 2
fi
PATH="$work/compiler:$PATH"

selected() {
  [ -z "$filters" ] && return 0
  for f in $filters; do
    case "$1" in *"$f"*) return 0 ;; esac
  done
  return 1
}

# result <folder> <file>: compiles the file inside the folder, and prints the compiler's
# message, or the program's output and exit code.
result() {
  out=$(cd "$1" && vexc "$2" 2>&1)
  binary="$1/${2%.vex}"
  if [ -x "$binary" ]; then
    (cd "$1" && "./${2%.vex}" 2>&1; echo "exit $?")
  else
    echo "$out"
    echo "(does not compile)"
  fi
}

passed=0
failed=0
updated=0
failures=""

# todos <folder> <file>: what vexc --todos --fail prints, and its exit code.
todos() {
  (cd "$1" && vexc --todos --fail "$2" 2>&1; echo "exit $?")
}

# capabilities <folder> <file>: what vexc --capabilities prints, and its exit code.
capabilities() {
  (cd "$1" && vexc --capabilities "$2" 2>&1; echo "exit $?")
}

# check <name> <expected file> <folder> <file> [<how>]: how is result, todos or capabilities.
check() {
  selected "$1" || return 0
  actual=$(${5:-result} "$3" "$4")
  if [ $update -eq 1 ]; then
    if [ ! -f "$2" ] || [ "$(cat "$2")" != "$actual" ]; then
      printf '%s\n' "$actual" > "$2"
      updated=$((updated + 1))
      echo "updated  $1"
    fi
    return 0
  fi
  if [ -f "$2" ] && [ "$(cat "$2")" = "$actual" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    failures="$failures $1"
    echo "FAIL  $1"
    if [ -f "$2" ]; then
      printf '%s\n' "$actual" > "$work/actual"
      diff "$2" "$work/actual" | sed 's/^/      /' | head -20
    else
      echo "      no $2 yet: run with --update"
    fi
  fi
}

for file in "$root"/tests/programs/*.vex; do
  name=$(basename "$file" .vex)
  mkdir "$work/p_$name" && cp "$file" "$work/p_$name/"
  check "$name" "${file%.vex}.expected" "$work/p_$name" "$name.vex"
done

for dir in "$root"/tests/projects/*/; do
  name=$(basename "$dir")
  mkdir "$work/m_$name" && cp -R "$dir". "$work/m_$name/"
  check "project $name" "$root/tests/projects/$name.expected" "$work/m_$name" main.vex
done

for dir in "$root"/tests/todos/*/; do
  name=$(basename "$dir")
  mkdir "$work/t_$name" && cp -R "$dir". "$work/t_$name/"
  check "todos $name" "$root/tests/todos/$name.expected" "$work/t_$name" main.vex todos
done

for dir in "$root"/tests/capabilities/*/; do
  name=$(basename "$dir")
  mkdir "$work/c_$name" && cp -R "$dir". "$work/c_$name/"
  check "capabilities $name" "$root/tests/capabilities/$name.expected" "$work/c_$name" main.vex capabilities
done

mkdir "$work/examples" && cp "$root"/examples/*.vex "$work/examples/"
for name in main booleans functions lists longitude yield contracts; do
  check "example $name" "$root/tests/examples/$name.expected" "$work/examples" "$name.vex"
done
mkdir "$work/places" && cp -R "$root/examples/places/." "$work/places/"
check "example places" "$root/tests/examples/places.expected" "$work/places" main.vex
check "example places test" "$root/tests/examples/places_test.expected" "$work/places/geography" Longitude_test.vex

if [ $update -eq 1 ]; then
  echo "$updated expected results written."
  exit 0
fi
echo "$passed passed, $failed failed."
[ $failed -eq 0 ]
