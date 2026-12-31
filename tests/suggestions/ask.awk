# The programs of a file of this folder as messages to vexc --lsp, one per line: each program starts
# after a line like "== after a dot", and is opened alone, then asked what can be written at its |, or
# with -v method=hover, what the name there is, or with -v method=definition, where it is declared.
function json(text) { gsub(/\\/, "\\\\", text); gsub(/"/, "\\\"", text); return text }
function ask(    uri) {
  if (count == 0) return
  uri = "file://ROOT/" count ".vex"
  printf "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didOpen\",\"params\":{\"textDocument\":{\"uri\":\"%s\",\"languageId\":\"vex\",\"version\":1,\"text\":\"%s\"}}}\n", uri, program
  printf "{\"jsonrpc\":\"2.0\",\"id\":%d,\"method\":\"textDocument/%s\",\"params\":{\"textDocument\":{\"uri\":\"%s\"},\"position\":{\"line\":%d,\"character\":%d}}}\n", count + 1, method, uri, line, character
}
BEGIN {
  if (method == "") method = "completion"
  print "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"capabilities\":{\"textDocument\":{\"completion\":{\"completionItem\":{\"snippetSupport\":true,\"labelDetailsSupport\":true}},\"hover\":{\"contentFormat\":[\"markdown\"]}}}}}"
}
/^== / { ask(); count++; program = ""; lines = 0; next }
{
  at = index($0, "|")
  if (at > 0) { line = lines; character = at - 1; $0 = substr($0, 1, at - 1) substr($0, at + 1) }
  program = program (lines > 0 ? "\\n" : "") json($0)
  lines++
}
END { ask(); print "{\"jsonrpc\":\"2.0\",\"id\":1000,\"method\":\"shutdown\"}"; print "{\"jsonrpc\":\"2.0\",\"method\":\"exit\"}" }
