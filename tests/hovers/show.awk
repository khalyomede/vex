# What vexc --lsp says of the name at the | of each program of a file: its declaration, then its text,
# as they are sent, in Markdown.
FNR == NR && /^== / { count++; name[count] = $0; next }
FNR == NR { if (index($0, "|") > 0) { cursor[count] = $0; sub(/^ +/, "", cursor[count]) }; next }
!match($0, /"id":[0-9]+,"result":(null|\{"contents")/) { next }
{
  id = substr($0, RSTART + 5) + 0 - 1
  if (id > count) next
  answered[id] = 1
  print name[id]
  print cursor[id]
  if (!match($0, /"value":"([^"\\]|\\.)*"/)) { print "  (nothing)"; next }
  text = substr($0, RSTART + 9, RLENGTH - 10)
  shown = ""
  for (i = 1; i <= length(text); i++) {
    c = substr(text, i, 1)
    if (c == "\\") { c = substr(text, ++i, 1); if (c == "n") c = "\n" }
    shown = shown c
  }
  lines = split(shown, line, "\n")
  for (i = 1; i <= lines; i++) print (line[i] == "" ? "" : "  " line[i])
}
# A server that stopped must not look like one that has nothing to say.
END { for (id = 1; id <= count; id++) if (!answered[id]) print name[id] "\n  (no answer)" }
