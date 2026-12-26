/* Input: the console's input, a line at a time.
   Needs: bytes.c (whether a line is a text), clock.c, memory.c, out_of_memory.c. */
#include "lines.c"

/* The console's input, read with read(2) into a buffer of its own rather than stdio's, so
   the event loop can see whether a line is there before waiting for stdin. */
static struct {
  char *data;
  size_t start, length; /* what was read and not used yet: length bytes, from start */
  size_t capacity;
  int ended, error;
} vex_stdin;
/* Reads what stdin gives at once, after the buffer; 0 at the end or on an error. Called
   when no whole line is left, so only the start of one is moved to the front. */
static int vex_input_fill(void) {
  if (vex_stdin.start) {
    memmove(vex_stdin.data, vex_stdin.data + vex_stdin.start, vex_stdin.length);
    vex_stdin.start = 0;
  }
  if (vex_stdin.capacity - vex_stdin.length < 4096) {
    vex_stdin.capacity = vex_stdin.capacity * 2 + 65536;
    vex_stdin.data = vex_realloc(vex_stdin.data, vex_stdin.capacity);
  }
  ssize_t n;
  do n = read(STDIN_FILENO, vex_stdin.data + vex_stdin.length, vex_stdin.capacity - vex_stdin.length);
  while (n < 0 && errno == EINTR);
  if (n > 0) vex_stdin.length += (size_t)n;
  else if (n == 0) vex_stdin.ended = 1;
  else vex_stdin.error = errno;
  return n > 0;
}
static int vex_input_has_line(void) {
  return vex_stdin.ended || vex_stdin.error || (vex_stdin.length && memchr(vex_stdin.data + vex_stdin.start, '\n', vex_stdin.length));
}
/* Whether the next line, the end or an error is there, reading only what stdin already has. */
static int vex_input_ready(void) {
  while (!vex_input_has_line()) {
    if (!vex_fd_ready(STDIN_FILENO, POLLIN)) return 0;
    vex_input_fill();
  }
  return 1;
}
/* The next line of the input: 1 with its text, without its "\n", 0 once the input ended,
   or -1 with the error. */
static int vex_input_read(const char **text, VexError *e) {
  while (!vex_input_has_line()) vex_input_fill();
  char *data = vex_stdin.data + vex_stdin.start;
  char *end = vex_stdin.length ? memchr(data, '\n', vex_stdin.length) : NULL;
  /* The lines read before an error come first. */
  if (!end && vex_stdin.error) {
    *e = (VexError){ VEX_KIND_UnknownInputError, vex_stdin.error, 0 };
    vex_stdin.error = 0;
    return -1;
  }
  if (!end && vex_stdin.length == 0) return 0;
  size_t n = end ? (size_t)(end - data) : vex_stdin.length;
  size_t taken = end ? n + 1 : n;
  Result_String_Error r = vex_Bytes_to_string((vex_Bytes){ (int64_t)n, (unsigned char *)data });
  vex_stdin.start += taken;
  vex_stdin.length -= taken;
  if (!r.ok) {
    *e = (VexError){ VEX_KIND_NotUtf8TextError, 0, 0 };
    return -1;
  }
  *text = r.value;
  return 1;
}
static Result_Maybe_String_Error vex_input_line(void) {
  const char *text = NULL;
  VexError e = { 0, 0, 0 };
  int found = vex_input_read(&text, &e);
  if (found < 0) return (Result_Maybe_String_Error){ 0, { 0 }, e };
  if (found == 0) return (Result_Maybe_String_Error){ 1, { 0 }, e };
  const char **box = vex_alloc(sizeof *box);
  *box = text;
  return (Result_Maybe_String_Error){ 1, { box }, e };
}
/* A reader of the console's input is a node, read at its first next(), which keeps what
   it read: the line's text and the node of the line after it, the end, or the error. */
struct vex_InputNode {
  int state; /* 0: not read yet, 1: a line, 2: the end, 3: an error */
  const char *text;
  vex_InputNode *next;
  VexError error;
};
static vex_InputNode *vex_input_node(void) {
  vex_InputNode *node = vex_alloc(sizeof *node);
  *node = (vex_InputNode){ 0, NULL, NULL, { 0, 0, 0 } };
  return node;
}
/* Frees the nodes no longer used one after the other, so a long chain of lines read and
   kept is freed without going deeper on the stack. */
static void vex_release_input(vex_InputNode *node) {
  while (node && vex_drop(node)) {
    vex_InputNode *next = node->next;
    if (node->text) vex_release_text(node->text);
    vex_free(node);
    node = next;
  }
}
static vex_InputReader vex_input_lines(void) { return (vex_InputReader){ vex_input_node() }; }
static Result_Maybe_InputLine_Error vex_InputReader_next(vex_InputReader r) {
  vex_InputNode *node = r.node;
  if (node->state == 0) {
    int found = vex_input_read(&node->text, &node->error);
    node->state = found > 0 ? 1 : found == 0 ? 2 : 3;
    if (found > 0) node->next = vex_input_node();
  }
  if (node->state == 3) return (Result_Maybe_InputLine_Error){ 0, { 0 }, node->error };
  if (node->state == 2) return (Result_Maybe_InputLine_Error){ 1, { 0 }, (VexError){ 0, 0, 0 } };
  vex_InputLine *line = vex_alloc(sizeof *line);
  vex_retain(node);
  *line = (vex_InputLine){ node };
  return (Result_Maybe_InputLine_Error){ 1, { line }, (VexError){ 0, 0, 0 } };
}
static const char *vex_InputLine_text(vex_InputLine a) { return vex_share(a.node->text); }
static vex_InputReader vex_InputLine_next(vex_InputLine a) {
  vex_retain(a.node->next);
  return (vex_InputReader){ a.node->next };
}
