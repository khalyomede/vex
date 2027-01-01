#!/bin/sh
# Runs the compiler's tests, inside the Docker image. From the repository root:
#
#   docker compose run --rm --entrypoint sh ocaml tests/run.sh             every test
#   docker compose run --rm --entrypoint sh ocaml tests/run.sh maybe list  tests whose name has "maybe" or "list"
#   docker compose run --rm --entrypoint sh ocaml tests/run.sh --update    rewrites the .expected files
#   docker compose run --rm --entrypoint sh ocaml tests/run.sh --no-asan   compiles without AddressSanitizer: faster
#
# Each test has a .expected file next to it: the compiler's message when the program must
# not compile, or what the program prints followed by its exit code. A program that runs
# is also run with vexc --run, which must print the same ("run <name>" when it does not). After changing the
# compiler on purpose, run with --update and review the changes to the .expected files
# with git diff.
#
# A program that a signal ends has the shell's word for it, like "Aborted", in what it prints.
#
# A few programs are then compiled with vexc --quick too ("quick <name>"), and must print
# and free the same: see near the end of this file.
#
# Every compiled program must free everything: it says how many values it left alive
# when it ended (through VEX_LEAKS), and any left fails its test. A test named loop_...
# runs a loop for many rounds, and fails when more than 1000 values were alive at once;
# with vexc --run, it may use 64 MB of memory at most, or it stops there, which fails the
# test too. A test named deep_... calls functions too deeply for the stack, and must stop
# saying so: with vexc --run, it gets a stack of 8 MB, like a compiled program's, since
# OCaml's own limit is 1 GB, which takes seconds to fill. Programs are compiled with
# AddressSanitizer, so a value used after it was freed, or freed twice, stops the program,
# and its report fails the test too.
#
#   tests/programs/name.vex        a program in one file, given tests/programs/name.input as
#                                  its input when there is one (a project: main.input), or
#                                  what tests/programs/name.awk writes, for an input too
#                                  long to be kept here; a program named wait_... gets it
#                                  through a pipe, a line at
#                                  a time with a pause before each, so it waits for each line;
#                                  a program named sleep_... with a comment "// sleeps at
#                                  least 100 ms" fails when a run of it ends sooner, and one
#                                  with a comment "// ends within 10000 ms" when it ends
#                                  later: about ten times what it needs, so a slow machine
#                                  passes, and work that grows too fast does not; one
#                                  with a comment "// with 60 files open at most" is run where
#                                  the system refuses to open more at once; one
#                                  with a comment "// stopped by SIGINT after 300 ms" is sent
#                                  that signal (or several: "SIGINT SIGINT") then, its input
#                                  kept open, so it would otherwise never end
#   tests/projects/name/main.vex   a program and its modules
#   tests/examples/name.expected   the programs in examples/, and the places project; for the
#                                  live chat, what the people of tests/examples/chat_client.vex
#                                  see, then what the chat printed until it was stopped
#   tests/todos/name/main.vex      a program whose todos are listed with vexc --todos --fail
#   tests/format/name/main.vex     a program rewritten by vexc --format: what it prints, then
#                                  each file of the folder as it is afterwards, which are
#                                  links or can be executed, and any other file left there; a
#                                  program named full_... is rewritten where a file takes 512
#                                  bytes at most, so writing a longer one fails, like on a
#                                  full disk
#   tests/run/name/main.vex        a program tried with vexc --run only: what it prints and
#                                  its exit code, or the compiler's message
#   tests/output/name/main.vex     a program whose output fails: its exit code, compiled then
#                                  with vexc --run, when the disk is full, when the pipe is
#                                  closed, when it is full and then closed, when a file grows
#                                  too large, and when it starts
#                                  with its output, then its input and stderr too, closed;
#                                  then its notes.txt, when it writes one
#   tests/input/name/main.vex      a program whose input fails in the middle of a line, as
#                                  tests/input/failing.c makes it: a socket, then a terminal,
#                                  whose other side is closed. What it prints and its exit
#                                  code, compiled then with vexc --run. With a given.sh in the
#                                  folder, this script gives the input instead, as it reads what
#                                  the program prints, so each part comes at a known moment
#   tests/runtime/name/test.c      the C runtime itself: test.c includes the main.c vexc
#                                  writes for the folder's main.vex, and prints what it
#                                  checks; then its exit code, and the values left alive
#   tests/compilers/name/main.vex  a program built by the C compilers that the variable CC asks
#                                  for: one with options, some that do not exist, and none
#   src/runtime                    the files the C runtime is made of, which the C compiler
#                                  must read without a warning ("runtime files")
#   tests/lsp/name/session.jsonl   messages sent to vexc --lsp, one per line, ROOT standing
#                                  for the test's folder: what the server sends back, one
#                                  message per line; in a folder named loop_..., each change
#                                  is sent 1500 times to a server that may use 32 MB of
#                                  memory at most, twice what it needs, and each message is
#                                  shown once, with how many times in a row it came
#   tests/suggestions/name.txt     programs, each after a line like "== after a dot", with a |
#                                  where the cursor is: what vexc --lsp suggests there, as an
#                                  editor shows it, what it writes, and the imports it adds. The
#                                  modules of the folder name, when there is one, are next to them
#   tests/hovers/name.txt          the same programs, with the | in a name: what vexc --lsp says
#                                  of it, in Markdown. They share the modules of tests/suggestions
#   tests/declarations/name.expected   the programs of tests/hovers/name.txt again: where
#                                  vexc --lsp says that the name at the | is declared
#   tests/hovers/texts.ml          every built-in, and every function of one: those that the README
#                                  and STANDARD_LIBRARY.md have no text for, which a hover needs
#   tests/errors/names.ml          the names of errors: each is in the list of its spec, its link leads
#                                  to a section that exists, and a test gives it. It also looks for
#                                  colons in the sentences of messages ("errors names")
#   tests/playground/name.vex      a program given to the playground's Check and Run, without
#                                  a browser: page.ml calls them as the page does, and shows
#                                  their errors, what the program prints, and what each
#                                  leaves behind for the next one
#   tests/long/name.awk            writes a long program, too long to be kept here, which is
#                                  not deeply nested: what vexc --format, vexc (without the C
#                                  compiler), vexc --run and vexc --lsp say of it, each with
#                                  a stack of 128 KB, so its length must not count, and
#                                  within 10 seconds, about ten times what they need, so work
#                                  that grows too fast fails. One named nested_... is deeply
#                                  nested, and only given to vexc --lsp, which says so
#   tests/cut_short.expected       the programs of tests/programs that end in _ok, each cut at 3
#                                  places: vexc must read what is left to its end ("cut short").
#                                  tools/checks/syntax.py breaks them in many more ways
#   tests/tls                      connections made safe by TLS: a server that plays each case,
#                                  asked from C on the runtime vexc writes, then from OCaml on
#                                  the tasks of vexc --run, which must print the same, then by
#                                  the programs https.vex and tcp.vex, compiled and run (see
#                                  tls)
#   tests/tcp                      connections of a Tcp to a server that plays each case, by the
#                                  program main.vex, compiled and run (see tcp)
#   tests/postgresql               queries to a server that plays each case, by the programs
#                                  main.vex and transactions.vex, compiled and run (see
#                                  postgresql). The other programs there need a real
#                                  PostgreSQL, and are run by tools/checks/postgresql.py
#   tests/sqlite                   two programs on the same database, compiled and run: holds.vex
#                                  writes in it while waits.vex wants to (see sqlite)
#   tests/sql                      not run here: tools/checks/sql.py runs the queries of
#                                  tests/programs/sql_queries_ok.vex on a real PostgreSQL
#   README.md, STANDARD_LIBRARY.md their samples, which must compile ("readme samples" and
#                                  "standard library samples"): see samples, near the end of
#                                  this file. Both must also be short enough for GitHub to show
#                                  them whole ("documentation sizes")
#
# A test that is a folder may need links: its file links.txt has one per line, like
# "data/loop ." for a link data/loop to the folder holding it. They are made in the copy
# the test runs in, so tools that follow links never meet them in the repository.

root=$(pwd)
update=0
asan=1
filters=""
for arg in "$@"; do
  case "$arg" in
    --update) update=1 ;;
    --no-asan) asan=0 ;;
    *) filters="$filters $arg" ;;
  esac
done
if [ $asan -eq 1 ]; then
  export VEX_CFLAGS="-fsanitize=address -fno-omit-frame-pointer -g"
  # Leaks are counted by the programs themselves.
  export ASAN_OPTIONS=detect_leaks=0
fi

work=$(mktemp -d)

# The compiler is built from the source, so the tests never run an outdated image.
mkdir "$work/compiler"
if ! ocaml "$root/src/build.ml" "$work/compiler/vexc" 2>&1; then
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

# copied <folder>/ <copy>: copies a test's folder, and makes the links it asks for.
copied() {
  mkdir "$2" && cp -R "$1". "$2/"
  if [ -f "$2/links.txt" ]; then
    while read -r link target; do ln -s "$target" "$2/$link"; done < "$2/links.txt"
    rm "$2/links.txt"
  fi
}

# input <folder> <file>: what the program reads as its input, the same for both runs:
# its .input file, or nothing.
input() {
  if [ -f "$1/${2%.vex}.input" ]; then echo "$1/${2%.vex}.input"; else echo /dev/null; fi
}

# feed <folder> <file>: gives the program's input on stdout, slowly for a wait_ program.
feed() {
  if [ -f "$1/${2%.vex}.awk" ]; then awk -f "$1/${2%.vex}.awk"; return; fi
  case "$2" in
    wait_*) while IFS= read -r line; do sleep 0.05; printf '%s\n' "$line"; done < "$(input "$1" "$2")" ;;
    *) cat "$(input "$1" "$2")" ;;
  esac
}

# few_files <folder> <file>: lets what this shell runs next open few files at once, when the
# program's comment says how many, like "// with 60 files open at most".
few_files() {
  most_files=$(sed -n 's|^// with \([0-9]*\) files open at most$|\1|p' "$1/$2")
  if [ -n "$most_files" ]; then ulimit -n "$most_files"; fi
}

# stopping <folder> <file>: whether the program's comment says to stop it, like "// stopped
# by SIGINT after 300 ms", setting stop_signals and stop_ms.
stopping() {
  stop_signals=$(sed -n 's|^// stopped by \(.*\) after [0-9]* ms$|\1|p' "$1/$2")
  stop_ms=$(sed -n 's|^// stopped by .* after \([0-9]*\) ms$|\1|p' "$1/$2")
  [ -n "$stop_signals" ]
}

# stopped <folder> <file> <command>...: runs the command in the folder, its input given
# then kept open, sends it the signals after stop_ms, and prints its output and exit code.
# The command execs from a shell that wrote its pid first, so the signals reach it.
stopped() {
  dir=$1
  file=$2
  shift 2
  rm -f "$work/fifo" "$work/pid"
  mkfifo "$work/fifo"
  (
    exec 9>"$work/fifo"
    cat "$(input "$dir" "$file")" >&9
    sleep "$((stop_ms / 1000)).$(printf '%03d' $((stop_ms % 1000)))"
    pid=$(cat "$work/pid")
    for s in $stop_signals; do
      kill -s "${s#SIG}" "$pid"
      sleep 0.1
    done
    while kill -0 "$pid" 2>/dev/null; do sleep 0.05; done
  ) &
  killer=$!
  # The shell's own note, like "Terminated", goes to its stderr, left out.
  out=$( (cd "$dir" && exec sh -c 'echo $$ > "$0"; exec "$@"' "$work/pid" "$@" < "$work/fifo" 2>&1); echo "exit $?") 2>/dev/null
  wait "$killer"
  printf '%s\n' "$out"
}

# result <folder> <file> [<option>]: compiles the file inside the folder, with the option of
# vexc when there is one, and prints the compiler's message, or the program's output and
# exit code. A warning of the C compiler comes first: nobody should see one.
result() {
  out=$(cd "$1" && vexc $3 "$2" 2>&1)
  echo "$out" | grep ' warning: '
  binary="$1/${2%.vex}"
  if [ -x "$binary" ] && stopping "$1" "$2"; then
    rm -f "$work/alive"
    stopped "$1" "$2" env VEX_LEAKS="$work/alive" "./${2%.vex}"
  elif [ -x "$binary" ]; then
    rm -f "$work/alive"
    (few_files "$1" "$2"; cd "$1" && feed "$1" "$2" | VEX_LEAKS="$work/alive" "./${2%.vex}" 2>&1; echo "exit $?") 2>&1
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

# formats <folder> <file>: what vexc --format prints, its exit code, then every file.
formats() {
  (
    case "$1" in */f_full_*) ulimit -f 1 ;; esac
    cd "$1" && vexc --format "$2" 2>&1
    echo "exit $?"
  )
  (cd "$1" && find . -name "*.vex" | sort | while read -r f; do echo "== $f"; cat "$f"; done)
  (
    cd "$1" || exit
    find . -type l | sort | while read -r f; do echo "== $f is a link to $(readlink "$f")"; done
    find . -name "*.vex" -type f -perm -100 | sort | sed 's/^/== can be executed: /'
    find . -type f ! -name "*.vex" | sort | sed 's/^/== left: /'
  )
}

# interpreted <folder> <file>: what vexc --run prints, and its exit code. The rounds of a
# loop_ test must not pile up here either: past 64 MB, the most any needs being under 16,
# OCaml has no memory left and stops.
interpreted() {
  if stopping "$1" "$2"; then stopped "$1" "$2" vexc --run "$2"
  else
    (
      case "$2" in
        loop_*) ulimit -d 64000 ;;
        deep_*) export OCAMLRUNPARAM=l=1M ;;
      esac
      few_files "$1" "$2"
      cd "$1" && feed "$1" "$2" | vexc --run "$2" 2>&1
      echo "exit $?"
    ) 2>&1
  fi
}

# lsp <folder> <file>: each line of the file sent to vexc --lsp as a message, then each
# message the server sends back, on a line of its own. In a loop_ test, what a check leaves
# must not pile up: each change is sent many times, to a server with little memory.
lsp() {
  times=1
  case "$1" in */l_loop_*) times=1500 ;; esac
  (cd "$1" && while IFS= read -r line || [ -n "$line" ]; do
    line=$(printf '%s' "$line" | sed "s|ROOT|$1|g")
    bytes=$(printf '%s' "$line" | wc -c)
    left=1
    case "$line" in *'"textDocument/didChange"'*) left=$times ;; esac
    while [ $left -gt 0 ]; do
      printf 'Content-Length: %d\r\n\r\n%s' "$bytes" "$line"
      left=$((left - 1))
    done
  done < "$2" | (if [ $times -gt 1 ]; then ulimit -d 32000; fi; exec vexc --lsp) \
    | awk 'BEGIN { RS = "Content-Length: [0-9]+\r\n\r\n" } NR > 1 { print }' | sed "s|$1|ROOT|g" \
    | if [ $times -gt 1 ]; then uniq -c | sed 's/^ *//'; else cat; fi)
}

# suggestions <folder> <file>: what vexc --lsp suggests at the | of each program of the file.
suggestions() {
  awk -f "$root/tests/suggestions/ask.awk" "$1/$2" > "$1/session.jsonl"
  lsp "$1" session.jsonl | awk -f "$root/tests/suggestions/show.awk" "$1/$2" -
}

# hovers <folder> <file>: what vexc --lsp says of the name at the | of each program of the file.
hovers() {
  awk -v method=hover -f "$root/tests/suggestions/ask.awk" "$1/$2" > "$1/session.jsonl"
  lsp "$1" session.jsonl | awk -f "$root/tests/hovers/show.awk" "$1/$2" -
}

# declarations <folder> <file>: where it says that this name is declared.
declarations() {
  awk -v method=definition -f "$root/tests/suggestions/ask.awk" "$1/$2" > "$1/session.jsonl"
  lsp "$1" session.jsonl | awk -v folder="$1" -f "$root/tests/declarations/show.awk" "$1/$2" -
}

# quick <folder> <file>: the same, compiled with vexc --quick.
quick() {
  result "$1" "$2" --quick
}

# compare <name> <expected file> <actual>: counts a pass or a failure.
compare() {
  if [ -f "$2" ] && [ "$(cat "$2")" = "$3" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    failures="$failures $1"
    echo "FAIL  $1"
    if [ -f "$2" ]; then
      printf '%s\n' "$3" > "$work/actual"
      diff "$2" "$work/actual" | sed 's/^/      /' | head -20
    else
      echo "      no $2 yet: run with --update"
    fi
  fi
}

# check <name> <expected file> <folder> <file> [<how>]: how is result, quick, todos, formats...
check() {
  selected "$1" || return 0
  rm -f "$work/alive"
  actual=$(${5:-result} "$3" "$4")
  # What a compiled program left alive. The file is gone when the program did not run.
  if [ "${5:-quick}" = quick ] && [ -f "$work/alive" ]; then
    alive=$(sed -n 1p "$work/alive")
    if [ "$alive" != "0" ]; then
      failed=$((failed + 1))
      failures="$failures $1"
      echo "FAIL  $1: $alive values alive at the end, none expected"
    fi
    # A loop_ test runs a loop for many rounds: what each round makes must be gone before
    # the next one, so the values alive at once stay few, whatever the number of rounds.
    peak=$(sed -n 2p "$work/alive")
    case "$1" in
      loop_* | "quick loop_"*)
        if [ "$peak" -gt 1000 ]; then
          failed=$((failed + 1))
          failures="$failures $1"
          echo "FAIL  $1: $peak values alive at once, the rounds pile up"
        fi ;;
    esac
  fi
  if [ $update -eq 1 ]; then
    if [ ! -f "$2" ] || [ "$(cat "$2")" != "$actual" ]; then
      printf '%s\n' "$actual" > "$2"
      updated=$((updated + 1))
      echo "updated  $1"
    fi
    return 0
  fi
  compare "$1" "$2" "$actual"
  # A program that runs: the interpreter must agree.
  if [ -z "$5" ] && [ -f "$2" ] && tail -n 1 "$2" | grep -q '^exit [0-9]*$'; then
    compare "run $1" "$2" "$(interpreted "$3" "$4")"
  fi
}

for file in "$root"/tests/programs/*.vex; do
  name=$(basename "$file" .vex)
  mkdir "$work/p_$name" && cp "$file" "$work/p_$name/"
  for given in input awk; do
    if [ -f "${file%.vex}.$given" ]; then cp "${file%.vex}.$given" "$work/p_$name/"; fi
  done
  check "$name" "${file%.vex}.expected" "$work/p_$name" "$name.vex"
  # A sleep_ program says in a comment how long it sleeps at least, like "// sleeps at
  # least 100 ms": compiled and with vexc --run, it must not end sooner. With "// ends
  # within 10000 ms", it must not end later.
  least=$(sed -n 's|^// sleeps at least \([0-9]*\) ms$|\1|p' "$file")
  most=$(sed -n 's|^// ends within \([0-9]*\) ms$|\1|p' "$file")
  if [ -n "$least$most" ] && selected "$name" && [ $update -eq 0 ]; then
    feed "$work/p_$name" "$name.vex" > "$work/fed"
    for how in compiled run; do
      if [ $how = compiled ]; then set -- "./$name"; else set -- vexc --run "$name.vex"; fi
      start=$(date +%s%N)
      if stopping "$work/p_$name" "$name.vex"; then (stopped "$work/p_$name" "$name.vex" "$@" >/dev/null)
      else (cd "$work/p_$name" && "$@" >/dev/null 2>&1 <"$work/fed"); fi
      took=$(( ($(date +%s%N) - start) / 1000000 ))
      if [ "$took" -lt "${least:-0}" ]; then
        failed=$((failed + 1))
        failures="$failures $name"
        echo "FAIL  $name ($how): ended after $took ms, before the $least ms it sleeps"
      elif [ "$took" -gt "${most:-$took}" ]; then
        failed=$((failed + 1))
        failures="$failures $name"
        echo "FAIL  $name ($how): ended after $took ms, more than the $most ms it may take"
      fi
    done
  fi
done

# Programs compiled with vexc --quick too: calls going deep then too deep, loops, values
# holding others many levels down, errors, tasks, files, then a server and its client.
if [ $update -eq 0 ]; then
  for name in deep_calls_stop loop_countdown_ok loop_failing_ok rc_nested_ok frame_many_values_ok crowd_cancel_ok files_ok http_json_ok; do
    mkdir "$work/q_$name" && cp "$root/tests/programs/$name.vex" "$work/q_$name/"
    check "quick $name" "$root/tests/programs/$name.expected" "$work/q_$name" "$name.vex" quick
  done
fi

# asked <folder> <file>: which C compiler vexc calls for each CC, what it says when there is
# no such program, and what the program built gives. "through" stands for a compiler given
# its options, like ccache: it says its name, then runs the command after it.
asked() {
  cd "$1" || return
  printf '#!/bin/sh\necho "called through $1"\nshift\nexec "$@"\n' > through && chmod +x through
  mkdir empty && ln -s "$(command -v vexc)" empty/vexc
  for how in "" --quick; do
    for CC in unset "" "./through it cc" "WITH=1 cc" no_such_compiler "./no_such_compiler cc" "$1"; do
      echo "== CC is \"$CC\"${how:+, with $how}"
      rm -f "${2%.vex}"
      if [ "$CC" = unset ]; then (unset CC; vexc $how "$2" 2>&1); else CC=$CC vexc $how "$2" 2>&1; fi
      echo "vexc: exit $?"
      if [ -x "${2%.vex}" ]; then "./${2%.vex}" 2>&1; echo "exit $?"; fi
    done
    echo "== no cc${how:+, with $how}"
    PATH="$1/empty" CC="" vexc $how "$2" 2>&1
    echo "vexc: exit $?"
  done | sed "s|$1|FOLDER|g"
}

for dir in "$root"/tests/compilers/*/; do
  name=$(basename "$dir")
  copied "$dir" "$work/n_$name"
  check "compilers $name" "$root/tests/compilers/$name.expected" "$work/n_$name" main.vex asked
done

for dir in "$root"/tests/projects/*/; do
  name=$(basename "$dir")
  copied "$dir" "$work/m_$name"
  check "project $name" "$root/tests/projects/$name.expected" "$work/m_$name" main.vex
done

for dir in "$root"/tests/todos/*/; do
  name=$(basename "$dir")
  copied "$dir" "$work/t_$name"
  check "todos $name" "$root/tests/todos/$name.expected" "$work/t_$name" main.vex todos
done

for dir in "$root"/tests/format/*/; do
  name=$(basename "$dir")
  copied "$dir" "$work/f_$name"
  check "format $name" "$root/tests/format/$name.expected" "$work/f_$name" main.vex formats
done

# Programs tried with vexc --run only, like one that is not formatted yet.
for dir in "$root"/tests/run/*/; do
  name=$(basename "$dir")
  copied "$dir" "$work/r_$name"
  check "run only $name" "$root/tests/run/$name.expected" "$work/r_$name" main.vex interpreted
done

# failing_outputs <folder> <file>: the program's exit code for each output that fails, and
# what it says on stderr, compiled then with vexc --run: both must print the same. One that
# never sees the failure is stopped after 20 seconds (exit 124).
failing_outputs() {
  (cd "$1" && vexc "$2" 2>&1)
  for how in compiled run; do
    echo "== $how =="
    if [ $how = compiled ]; then set -- "$1" "$2" "./${2%.vex}"; else set -- "$1" "$2" "vexc --run $2"; fi
    (
      cd "$1" || exit
      export VEX_LEAKS="$work/alive"
      left() { [ $how = compiled ] && echo "values alive at the end: $(sed -n 1p "$work/alive" 2>/dev/null)"; rm -f "$work/alive"; }
      exec < /dev/null
      timeout 20 $3 2>&1 > /dev/full
      echo "full disk: exit $?"
      left
      # A pipe whose only reader is gone before the program starts.
      rm -f pipe && mkfifo pipe
      (exec 8<> pipe 9> pipe 8<&-; exec timeout 20 $3 2>&1 >&9 9>&-)
      echo "closed pipe: exit $?"
      left
      # A pipe already full, so the program waits to write, and whose only reader leaves then.
      rm -f pipe && mkfifo pipe
      (exec 8<> pipe 7< pipe; dd if=/dev/zero of=pipe bs=4096 oflag=nonblock 2>/dev/null
       sleep 0.3 8<&- & exec timeout 20 $3 2>&1 > pipe 7<&- 8<&-)
      echo "full pipe: exit $?"
      left
      # A file of 1 block at most, 512 bytes, without the signal that would end the program.
      (trap '' XFSZ; ulimit -f 1; exec timeout 20 $3 2>&1 > file)
      echo "file too large: exit $?, $(wc -c < file) bytes written"
      left
      timeout 20 $3 2>&1 >&-
      echo "closed output: exit $?"
      left
      timeout 20 $3 <&- >&- 2>&-
      echo "everything closed: exit $?"
      left
      if [ -f notes.txt ]; then cat notes.txt; fi
    )
  done
}

# Programs whose output fails.
for dir in "$root"/tests/output/*/; do
  name=$(basename "$dir")
  copied "$dir" "$work/o_$name"
  check "output $name" "$root/tests/output/$name.expected" "$work/o_$name" main.vex failing_outputs
done

# failing_inputs <folder> <file>: what the program prints and its exit code for each input
# that fails, compiled then with vexc --run: both must print the same. One that never ends
# is stopped after 20 seconds (exit 124).
failing_inputs() {
  if [ ! -x "$work/failing" ]; then cc -O1 -o "$work/failing" "$root/tests/input/failing.c" 2>&1; fi
  (cd "$1" && vexc "$2" 2>&1)
  for how in compiled run; do
    if [ $how = compiled ]; then set -- "$1" "$2" "./${2%.vex}"; else set -- "$1" "$2" "vexc --run $2"; fi
    for input in socket terminal; do
      echo "== $how, $input =="
      rm -f "$work/alive"
      (cd "$1" && VEX_LEAKS="$work/alive" timeout -k 1 20 "$work/failing" $input $3 2>&1; echo "exit $?")
      [ $how = compiled ] && echo "values alive at the end: $(sed -n 1p "$work/alive" 2>/dev/null)"
    done
  done
}

# given_inputs <folder> <file>: the same for an input that the folder's given.sh gives, in
# the named pipe called given, while it reads what the program prints, and prints it too.
given_inputs() {
  (cd "$1" && vexc "$2" 2>&1)
  rm -f "$1/given" && mkfifo "$1/given"
  for how in compiled run; do
    if [ $how = compiled ]; then set -- "$1" "$2" "./${2%.vex}"; else set -- "$1" "$2" "vexc --run $2"; fi
    echo "== $how =="
    rm -f "$work/alive"
    (cd "$1" && (VEX_LEAKS="$work/alive" timeout -k 1 20 $3 < given 2>&1; echo "exit $?") | sh given.sh)
    [ $how = compiled ] && echo "values alive at the end: $(sed -n 1p "$work/alive" 2>/dev/null)"
  done
}

# Programs whose input fails, or comes at a known moment.
for dir in "$root"/tests/input/*/; do
  name=$(basename "$dir")
  copied "$dir" "$work/i_$name"
  how=failing_inputs
  if [ -f "$dir/given.sh" ]; then how=given_inputs; fi
  check "input $name" "$root/tests/input/$name.expected" "$work/i_$name" main.vex $how
done

# runtime <folder> <file>: test.c built with the runtime vexc wrote for main.vex, what it
# prints, its exit code, and how many values it left alive. With VEX_WHOLE_RUNTIME, vexc
# writes all of the runtime, not only what main.vex uses.
runtime() {
  (cd "$1" && VEX_WHOLE_RUNTIME=1 vexc main.vex >/dev/null 2>&1 && cc -std=gnu11 -O2 $VEX_CFLAGS -o test "$2" -lssl -lcrypto -lsqlite3 -lm 2>&1 | grep error)
  rm -f "$work/alive"
  (cd "$1" && VEX_LEAKS="$work/alive" ./test 2>&1; echo "exit $?")
  echo "values alive at the end: $(sed -n 1p "$work/alive" 2>/dev/null)"
}

# The C runtime, tried from C, like a wait no Vex program asks for yet.
for dir in "$root"/tests/runtime/*/; do
  name=$(basename "$dir")
  copied "$dir" "$work/c_$name"
  check "runtime $name" "$root/tests/runtime/$name.expected" "$work/c_$name" test.c runtime
done

# cut_short <folder> <file>: the programs of the tests, each cut at 3 places, as while it is typed. vexc reads
# what is left to its end, and says what is wrong or nothing: it never crashes, and never goes on forever.
cut_short() {
  cd "$1" || return
  for file in "$root"/tests/programs/*_ok.vex; do
    size=$(wc -c < "$file")
    for quarter in 1 2 3; do
      head -c $((size * quarter / 4)) "$file" > cut.vex
      out=$(timeout 10 vexc --format cut.vex 2>&1)
      code=$?
      case "$code $out" in
        *unexpectedly*|*xception*|[2-9]*|1[0-9]*) echo "$(basename "$file"), cut at $quarter/4: exit $code"; echo "$out" ;;
      esac
    done
  done
  echo "Every program was read to its end."
}
mkdir "$work/cut_short"
check "cut short" "$root/tests/cut_short.expected" "$work/cut_short" cut.vex cut_short

# runtime_files <folder> <file>: what the C compiler says of the runtime's files, only read.
# Each includes the one before it, so the last one reads them all; there are two last ones,
# for the two forms of the event loop.
runtime_files() {
  (cd "$1" && cc @compile_flags.txt -fsyntax-only "$2" main_one_task.c 2>&1; echo "exit $?")
}
check "runtime files" "$root/tests/runtime/files.expected" "$root/src/runtime" main_several_tasks.c runtime_files

# sqlite <folder> <file>: two programs on the same file, where holds.vex writes in it for a
# while and waits.vex wants to. Then what vexc says when SQLite is missing, and which
# programs need it: neither OpenSSL nor SQLite comes with the other.
sqlite() {
  cd "$1" || return
  for name in main holds waits; do
    (vexc $name.vex 2>&1 && cc -std=gnu11 -O2 $VEX_CFLAGS -o $name $name.c -pthread -lsqlite3 -lm 2>&1 | grep error) &
  done
  wait
  for how in compiled run; do
    echo "== $how =="
    rm -f shared.db held.txt
    ./main || echo "shared.db was not made"
    if [ $how = compiled ]; then ./holds & else vexc --run holds.vex & fi
    holder=$!
    tries=0
    while [ ! -f held.txt ] && [ $tries -lt 200 ]; do sleep 0.05; tries=$((tries + 1)); done
    if [ $how = compiled ]; then VEX_LEAKS="$work/alive" timeout 30 ./waits 2>&1; else timeout 30 vexc --run waits.vex 2>&1; fi
    echo "exit $?"
    [ $how = compiled ] && echo "values alive at the end: $(sed -n 1p "$work/alive" 2>/dev/null)"
    wait "$holder"
    echo "the other one: exit $?"
  done
  echo "== without SQLite =="
  rm main && CC="cc -nostdinc" vexc main.vex 2>&1
  echo "vexc: exit $?"
  if [ -e main ]; then echo "there is a program"; fi
  echo "== which programs need it =="
  printf 'platform console\n\nreturn 0\n' > none.vex
  for name in main none; do
    vexc $name.vex 2>&1
    for library in libsqlite3 libssl; do
      if grep -q "$library" $name; then echo "$name.vex, $library: yes"; else echo "$name.vex, $library: no"; fi
    done
  done
}
copied "$root/tests/sqlite/" "$work/sqlite"
check "sqlite" "$root/tests/sqlite.expected" "$work/sqlite" main.vex sqlite

# The language server, given messages as an editor sends them.
for dir in "$root"/tests/lsp/*/; do
  name=$(basename "$dir")
  copied "$dir" "$work/l_$name"
  check "lsp $name" "$root/tests/lsp/$name.expected" "$work/l_$name" session.jsonl lsp
done

# What it suggests at the cursor.
for file in "$root"/tests/suggestions/*.txt; do
  name=$(basename "$file" .txt)
  mkdir "$work/s_$name" && cp "$file" "$work/s_$name/"
  if [ -d "$root/tests/suggestions/$name" ]; then cp -R "$root/tests/suggestions/$name/." "$work/s_$name/"; fi
  check "suggestions $name" "$root/tests/suggestions/$name.expected" "$work/s_$name" "$name.txt" suggestions
done

# What it says of the name under the mouse, and where this name is declared.
for file in "$root"/tests/hovers/*.txt; do
  name=$(basename "$file" .txt)
  mkdir "$work/h_$name" && cp "$file" "$work/h_$name/"
  if [ -d "$root/tests/suggestions/$name" ]; then cp -R "$root/tests/suggestions/$name/." "$work/h_$name/"; fi
  check "hovers $name" "$root/tests/hovers/$name.expected" "$work/h_$name" "$name.txt" hovers
  check "declarations $name" "$root/tests/declarations/$name.expected" "$work/h_$name" "$name.txt" declarations
done

# vexc_module: vexc as a module, in $work/module, for the tests that call its functions. It is
# built once, without its last line, which starts vexc when it is not in a browser.
vexc_module() {
  [ -f "$work/module/vexc.cmo" ] && return
  mkdir "$work/module" \
    && ocaml "$root/src/build.ml" --runtime "$work/module/runtime.ml" \
    && grep -v '^let () = match Sys.backend_type' "$root/src/vexc.ml" > "$work/module/vexc.ml" \
    && (cd "$work/module" && ocamlc -c "$root/src/clock.c" && ocamlc -c "$root/src/tls.c" && ocamlc -c "$root/src/sqlite.c" && ocamlc -I +unix -c runtime.ml vexc.ml 2>&1)
}

# with_vexc <file.ml> <program>: builds a program that calls vexc.
with_vexc() {
  vexc_module
  ocamlc -custom -I +unix -I "$work/module" unix.cma "$work/module/clock.o" "$work/module/tls.o" "$work/module/sqlite.o" \
    runtime.cmo vexc.cmo "$1" -cclib -lssl -cclib -lcrypto -cclib -lsqlite3 -o "$2" 2>&1
}

# page <folder> <file>: what the playground's Check and Run give for the program.
page() {
  if [ ! -x "$work/page/page" ]; then
    mkdir "$work/page" && cp "$root/tests/playground/page.ml" "$work/page/" && with_vexc "$work/page/page.ml" "$work/page/page"
  fi
  (cd "$1" && "$work/page/page" "$2" 2>&1)
}

# The built-ins that a hover has nothing to say of.
texts() {
  (cd "$1" && with_vexc "$2" texts && ./texts 2>&1)
}
mkdir "$work/texts" && cp "$root/tests/hovers/texts.ml" "$work/texts/"
check "hovers texts" "$root/tests/hovers/texts.expected" "$work/texts" texts.ml texts

for file in "$root"/tests/playground/*.vex; do
  name=$(basename "$file" .vex)
  mkdir "$work/w_$name" && cp "$file" "$work/w_$name/"
  check "playground $name" "${file%.vex}.expected" "$work/w_$name" "$name.vex" page
done

# both_ways <name>: runs ../<name>, already compiled, then ../<name>.vex with vexc --run, and
# prints what the second one says that is not the same.
both_ways() {
  echo "== $1.vex =="
  rm -f "$work/alive"
  VEX_LEAKS="$work/alive" timeout 30 ../$1 > compiled.txt 2>&1
  echo "exit $?" >> compiled.txt
  cat compiled.txt
  echo "values alive at the end: $(sed -n 1p "$work/alive" 2>/dev/null)"
  # What a server wrote for the first one.
  rm -f ended heard
  echo "== $1.vex, with vexc --run: what it says that is not the same =="
  { timeout 30 vexc --run ../$1.vex 2>&1; echo "exit $?"; } | diff compiled.txt -
}

# tls <folder> <file>: connections made safe, on the C runtime then on the tasks of vexc
# --run, which must say the same: server.c plays each case, with certificates it makes. The
# computer trusts its authority, then nobody. https.vex asks it with https:// and wss://, for
# the plain server it runs itself, and tcp.vex over a connection that starts in plain text.
# Then what vexc says when OpenSSL is missing, and which programs need it: those that open a
# connection or read certificates, not a server.
tls() {
  cd "$1" || return
  (VEX_WHOLE_RUNTIME=1 vexc "$2" 2>&1 && cc -std=gnu11 -O2 $VEX_CFLAGS -o compiled compiled.c -pthread -lssl -lcrypto -lsqlite3 -lm 2>&1 | grep error) &
  for name in https tcp; do
    (vexc $name.vex 2>&1 && cc -std=gnu11 -O2 $VEX_CFLAGS -o $name $name.c -pthread -lssl -lcrypto -lm 2>&1 | grep error) &
  done
  cc -Wall -Werror -o server server.c -lssl -lcrypto 2>&1 &
  with_vexc run.ml run &
  wait
  mkdir asked && cd asked || return
  timeout 100 ../server &
  server=$!
  tries=0
  while [ ! -f cases ] && [ $tries -lt 200 ]; do sleep 0.05; tries=$((tries + 1)); done
  export SSL_CERT_FILE="$PWD/authority.pem" SSL_CERT_DIR=/nowhere
  for how in compiled run; do
    echo "== $how =="
    if [ $how = compiled ]; then set -- 6; else set --; fi
    VEX_LEAKS="$work/alive" timeout 30 ../$how "$@" 2>&1
    echo "exit $?"
    [ $how = compiled ] && echo "values alive at the end: $(sed -n 1p "$work/alive" 2>/dev/null)"
  done
  both_ways https
  both_ways tcp
  grep "^trusted by the computer" cases > one && mv one cases
  for how in compiled run; do
    echo "== $how, on a computer that trusts nobody =="
    SSL_CERT_FILE=/nowhere timeout 30 ../$how 2>&1
  done
  kill "$server"
  cd ..
  echo "== without OpenSSL =="
  rm main && CC="cc -nostdinc" vexc main.vex 2>&1
  echo "vexc: exit $?"
  if [ -e main ]; then echo "there is a program"; fi
  echo "== which programs need it =="
  printf 'platform console\n\nreturn 0\n' > none.vex
  cp "$root/examples/real-time-chat/main.vex" server_only.vex
  for name in main https tcp none server_only; do
    vexc $name.vex 2>&1
    if grep -q "libssl" $name; then echo "$name.vex: yes"; else echo "$name.vex: no"; fi
  done
}
copied "$root/tests/tls/" "$work/tls"
check "tls" "$root/tests/tls.expected" "$work/tls" main.vex tls

# tcp <folder> <file>: connections to server.c, which plays each case, like one that says
# nothing, reads late or ends in the middle.
tcp() {
  cd "$1" || return
  cc -Wall -Werror -o server server.c 2>&1 &
  vexc "$2" 2>&1 && cc -std=gnu11 -O2 $VEX_CFLAGS -o main main.c -pthread -lssl -lcrypto -lm 2>&1 | grep error
  wait
  mkdir asked && cd asked || return
  timeout 100 ../server &
  server=$!
  tries=0
  while [ ! -f ready ] && [ $tries -lt 200 ]; do sleep 0.05; tries=$((tries + 1)); done
  both_ways main
  kill "$server"
}
copied "$root/tests/tcp/" "$work/tcp"
check "tcp" "$root/tests/tcp.expected" "$work/tcp" main.vex tcp

# postgresql <folder> <file>: queries to server.c, which speaks like PostgreSQL and plays a
# case for each name of database, like a false proof or an answer cut at each byte.
postgresql() {
  cd "$1" || return
  cc -Wall -Werror -o server server.c -lcrypto 2>&1 &
  for name in main transactions; do
    (vexc $name.vex 2>&1 && cc -std=gnu11 -O2 $VEX_CFLAGS -o $name $name.c -pthread -lssl -lcrypto -lm 2>&1 | grep error) &
  done
  wait
  mkdir asked && cd asked || return
  timeout 100 ../server &
  server=$!
  tries=0
  while [ ! -f ready ] && [ $tries -lt 200 ]; do sleep 0.05; tries=$((tries + 1)); done
  both_ways main
  both_ways transactions
  kill "$server"
}
copied "$root/tests/postgresql/" "$work/postgresql"
check "postgresql" "$root/tests/postgresql.expected" "$work/postgresql" main.vex postgresql

# long <folder> <file>: what the compiler says of the program program.awk writes, in each way
# to use it, with a small stack and little time (exit 124: too slow).
long() {
  (
    cd "$1" && awk -f program.awk > "$2" || exit
    # 16384 words: OCaml 5 has its own limit, the one of ulimit -s does not count.
    export OCAMLRUNPARAM=l=16k
    PATH="$work/no_cc:$PATH"
    case "$1" in
      */g_nested_*) ;;
      *)
        for how in --format "" --run; do
          echo "== vexc${how:+ $how} =="
          timeout 10 vexc $how "$2" 2>&1 | cut -c 1-200 | head -5
        done ;;
    esac
    echo "== vexc --lsp =="
    text=$(sed 's/\\/\\\\/g; s/"/\\"/g' "$2" | awk '{ printf "%s\\n", $0 }')
    file="\"uri\":\"file://$1/$2\""
    # send <method> <params>: a message with an id, which only the requests need.
    send() {
      body="{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"$1\",\"params\":$2}"
      printf 'Content-Length: %d\r\n\r\n%s' "${#body}" "$body"
    }
    {
      send textDocument/didOpen "{\"textDocument\":{$file,\"languageId\":\"vex\",\"version\":1,\"text\":\"$text\"}}"
      send textDocument/didChange "{\"textDocument\":{$file,\"version\":2},\"contentChanges\":[{\"text\":\"$text\"}]}"
      send textDocument/formatting "{\"textDocument\":{$file},\"options\":{\"tabSize\":4,\"insertSpaces\":true}}"
    } | timeout 10 vexc --lsp | grep -o "/$2\",\"diagnostics.*\]\|\"result.*\]"
  )
}

# Long programs, written by a script.
mkdir "$work/no_cc" && printf '#!/bin/sh\n' > "$work/no_cc/cc" && chmod +x "$work/no_cc/cc"
for file in "$root"/tests/long/*.awk; do
  name=$(basename "$file" .awk)
  mkdir "$work/g_$name" && cp "$file" "$work/g_$name/program.awk"
  check "long $name" "${file%.awk}.expected" "$work/g_$name" main.vex long
done

# samples <folder> <file>: the samples of the file that are wrong, each with its line there
# and what vexc says. One after "<!-- skip -->" is left out, and one after "<!-- error -->"
# must not compile. Each is a program of its own, given the start and the end it leaves out,
# and formatted, since the samples have 2 spaces on purpose. Many only show a call, and store
# what it gives without reading it: this is the one mistake a sample may have.
samples() {
  cd "$1" || return
  PATH="$work/no_cc:$PATH"
  awk '
    !inside && /^```typescript$/ {
      inside = 1; code = ""; starts = 0; ends = 0; module = 0
      kind = before == "<!-- error -->" ? "error" : "sample"
      skipped = before == "<!-- skip -->"
      file = kind "_" NR ".vex"
      next
    }
    inside && /^```$/ {
      inside = 0
      if (!skipped) {
        if (!starts) print "platform console\n" > file
        print code > file
        if (!ends && !module) print "return 0" > file
        close(file)
      }
    }
    inside {
      if (/^platform /) starts = 1
      if (/^module /) starts = module = 1
      if (/^return /) ends = 1
      code = code $0 "\n"
    }
    { before = $0 }
  ' "$2"
  tried=0
  for file in sample_*.vex error_*.vex; do
    [ -f "$file" ] || continue
    tried=$((tried + 1))
    line=${file#*_}
    vexc --format "$file" > /dev/null 2>&1
    said=$(vexc "$file" 2>&1)
    code=$?
    # Each error is its place, its name, then its message, and an empty line before the next one. A
    # parameter that is never read has the same message as a variable, but is a mistake here.
    if [ $code -eq 1 ]; then
      said=$(printf '%s\n' "$said" | awk -v file="$file" '
        BEGIN {
          while ((getline text < file) > 0) lines[++count] = text
          RS = ""; FS = "\n"; ORS = "\n\n"
        }
        function names_a_variable(place,  at) {
          split(place, at, ":")
          return substr(lines[at[2]], 1, at[3] - 1) ~ /^ *variable $/
        }
        $3 ~ /^message: "[^"]*" is never read, so / && names_a_variable($1) || /^[0-9]+ errors\.$/ { next }
        { print }')
      if [ -z "$said" ]; then code=0; fi
    fi
    case "$file" in
      sample_*) wanted=0 wrong="does not compile" ;;
      *) wanted=1 wrong="must not compile" ;;
    esac
    if [ $code -ne $wanted ]; then
      echo "== $2:${line%.vex} $wrong (exit $code)"
      if [ -n "$said" ]; then echo "$said"; fi
    fi
  done
  if [ $tried -eq 0 ]; then echo "$2 has no sample."; else echo "Every sample was tried."; fi
}
mkdir "$work/readme" && cp "$root/README.md" "$work/readme/"
check "readme samples" "$root/tests/readme.expected" "$work/readme" README.md samples
mkdir "$work/standard_library" && cp "$root/STANDARD_LIBRARY.md" "$work/standard_library/"
check "standard library samples" "$root/tests/standard_library.expected" "$work/standard_library" STANDARD_LIBRARY.md samples

# sizes <folder> <file>: the files of the documentation that GitHub may soon cut. It shows the
# first 512,000 bytes of a Markdown file, and nothing says that the rest is missing.
sizes() {
  for file in README.md STANDARD_LIBRARY.md; do
    size=$(($(wc -c < "$1/$file")))
    if [ $size -gt 500000 ]; then
      echo "$file has $size bytes, and GitHub only shows the first 512,000: move a part of it to its own file."
    fi
  done
  echo "Every size was read."
}
check "documentation sizes" "$root/tests/sizes.expected" "$root" "" sizes

mkdir "$work/examples" && cp "$root"/examples/*.vex "$work/examples/"
for name in main booleans functions lists longitude yield contracts; do
  check "example $name" "$root/tests/examples/$name.expected" "$work/examples" "$name.vex"
done
mkdir "$work/places" && cp -R "$root/examples/places/." "$work/places/"
check "example places" "$root/tests/examples/places.expected" "$work/places" main.vex
check "example places test" "$root/tests/examples/places_test.expected" "$work/places/geography" Longitude_test.vex

# chat <folder> <file>: the live chat, with the people of chat_client.vex on it, stopped
# once they left. Compiled, then with vexc --run: both must print the same.
chat() {
  for how in compiled run; do
    echo "== $how =="
    if [ $how = compiled ]; then
      (cd "$1" && vexc "$2" 2>&1 && vexc chat_client.vex 2>&1)
      set -- "$1" "$2" ./chat ./chat_client
    else
      set -- "$1" "$2" "vexc --run chat.vex" "vexc --run chat_client.vex"
    fi
    rm -f "$work/alive"
    (cd "$1" && VEX_LEAKS="$work/alive" exec $3 > "$work/chat_out" 2>&1) &
    server=$!
    # The first line comes just before the port is taken.
    tries=0
    while [ ! -s "$work/chat_out" ] && [ $tries -lt 100 ]; do sleep 0.05; tries=$((tries + 1)); done
    sleep 0.2
    (cd "$1" && timeout 30 $4 2>&1; echo "people: exit $?")
    kill -TERM "$server"
    wait "$server" 2>/dev/null
    echo "chat: exit $?"
    cat "$work/chat_out"
    [ $how = compiled ] && echo "values alive at the end: $(sed -n 1p "$work/alive" 2>/dev/null)"
  done
}

mkdir "$work/chat" && cp "$root/examples/chat.vex" "$root/tests/examples/chat_client.vex" "$work/chat/"
check "example chat" "$root/tests/examples/chat.expected" "$work/chat" chat.vex chat

# names <folder> <file>: what is wrong with the names of errors. Last, as it reads the results above.
names() {
  (cd "$1" && ocaml "$2" 2>&1)
}
check "errors names" "$root/tests/errors/names.expected" "$root" tests/errors/names.ml names

if [ $update -eq 1 ]; then
  echo "$updated expected results written."
  exit 0
fi
echo "$passed passed, $failed failed."
[ $failed -eq 0 ]
