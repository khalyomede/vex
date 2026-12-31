# What vexc --lsp suggested for each program of a file, one suggestion per line: what the editor shows,
# then what it writes, $1 being a place to fill, then the imports it adds and their line, from 0. The first
# 8 are shown, or as many as the name of the program says: "== a type (3 shown)", or those that start with
# what is typed, as an editor does: "== a type (only Mcp)".
function field(name, text,    found) {
  if (!match(text, "\"" name "\":\"([^\"\\\\]|\\\\.)*\"")) return ""
  found = substr(text, RSTART + length(name) + 4, RLENGTH - length(name) - 5)
  return found
}
function whole(text) { gsub(/\\"/, "\"", text); gsub(/\\\\/, "\\", text); return text }
FNR == NR && /^== / { count++; name[count] = $0; next }
FNR == NR { if (index($0, "|") > 0) { cursor[count] = $0; sub(/^ +/, "", cursor[count]) }; next }
!match($0, /"id":[0-9]+,"result":\{"isIncomplete"/) { next }
{
  id = substr($0, RSTART + 5) + 0 - 1
  answered[id] = 1
  print name[id]
  print cursor[id]
  shown = match(name[id], /\([0-9]+ shown\)/) ? substr(name[id], RSTART + 1) + 0 : 8
  items = split($0, item, /\{"label":/)
  if (match(name[id], /\(only [A-Za-z]+\)/)) {
    typed = substr(name[id], RSTART + 6, RLENGTH - 7)
    kept = 1
    for (i = 2; i <= items; i++) if (index(field("label", "\"label\":" item[i]), typed) == 1) item[++kept] = item[i]
    items = kept
  }
  for (i = 2; i <= items && i - 1 <= shown; i++) {
    text = "\"label\":" item[i]
    line = "  " whole(field("label", text)) whole(field("detail", text))
    if (field("description", text) != "") line = line " -> " whole(field("description", text))
    line = line " | " whole(field("newText", text))
    added = index(text, "\"additionalTextEdits\":")
    if (added > 0) {
      edits = split(substr(text, added), edit, /"range":/)
      for (k = 2; k <= edits; k++) { match(edit[k], /"line":[0-9]+/); line = line " + " substr(edit[k], RSTART + 7, RLENGTH - 7) ": " field("newText", edit[k]) }
    }
    print line
  }
  if (items == 1) print "  (nothing)"
  if (items - 1 > shown) print "  ..."
}
# A server that stopped must not look like one that suggests nothing.
END { for (id = 1; id <= count; id++) if (!answered[id]) print name[id] "\n  (no answer)" }
