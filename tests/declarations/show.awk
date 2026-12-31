# Where vexc --lsp says that the name at the | of each program of a file is declared: the line, with the
# place it goes to between [ and ]. -v folder= is where the modules of these programs are.
FNR == NR && /^== / { count++; name[count] = $0; lines = 0; next }
FNR == NR {
  if (index($0, "|") > 0) { cursor[count] = $0; sub(/^ +/, "", cursor[count]); sub(/\|/, "") }
  program[count, lines++] = $0
  next
}
!match($0, /"id":[0-9]+,"result":(null|\{"uri")/) { next }
{
  id = substr($0, RSTART + 5) + 0 - 1
  if (id > count) next
  answered[id] = 1
  print name[id]
  print cursor[id]
  if (!match($0, /"uri":"file:\/\/ROOT\/[^"]*"/)) { print "  (nowhere)"; next }
  file = substr($0, RSTART + 19, RLENGTH - 20)
  # Line, character, line, character: from 0.
  range = substr($0, RSTART + RLENGTH)
  gsub(/[^0-9]+/, " ", range)
  split(range, place, " ")
  if (file == id ".vex") { where = "line"; text = program[id, place[1]] }
  else {
    where = file ", line"
    text = ""
    for (i = 0; i <= place[1]; i++) if ((getline text < (folder "/" file)) <= 0) text = "(no such line)"
    close(folder "/" file)
  }
  if (place[3] != place[1]) { print "  " where " " place[1] + 1 ": up to line " place[3] + 1; next }
  shown = substr(text, 1, place[2]) "[" substr(text, place[2] + 1, place[4] - place[2]) "]" substr(text, place[4] + 1)
  sub(/^ +/, "", shown)
  print "  " where " " place[1] + 1 ": " shown
}
# A server that stopped must not look like one that has nothing to say.
END { for (id = 1; id <= count; id++) if (!answered[id]) print name[id] "\n  (no answer)" }
