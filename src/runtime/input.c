/* Input: the console's input, a line at a time.
   Needs: lines.c (long lines), bytes.c (whether a line is a text), clock.c, memory.c,
   out_of_memory.c. */
#include "lines.c"

/* The console's input, read with read(2) into a buffer of its own rather than stdio's, so
   the event loop can see whether a line is there before waiting for stdin. A line that does
   not fit in the buffer goes to a block of its own (see vex_LongLine). What was read stays
   here until a line is taken, so a task that stops waiting loses nothing for the next. */
static struct {
  char *data;           /* VEX_LINES_PART bytes, from the first read on */
  size_t start, length; /* what was read and not used yet: length bytes, from start */
  size_t searched;      /* how many of these were looked at for a "\n" */
  const char *end;      /* the first one, or 0 when there is none in what was looked at */
  vex_LongLine line;    /* the line before them, when it is too long for the buffer */
  int ended, error;
} vex_stdin;
/* Reads what stdin gives at once, after what was read. Called when the line there has no end
   yet: it is moved to the front, and takes a block of its own once the buffer is too small. */
static void vex_input_fill(void) {
  if (!vex_stdin.data) vex_stdin.data = vex_malloc(VEX_LINES_PART);
  if (vex_stdin.start) {
    memmove(vex_stdin.data, vex_stdin.data + vex_stdin.start, vex_stdin.length);
    vex_stdin.start = 0;
  }
  if (VEX_LINES_PART - vex_stdin.length < 4096) {
    vex_long_line_start(&vex_stdin.line, vex_stdin.data, vex_stdin.length);
    vex_stdin.length = vex_stdin.searched = 0;
  }
  char *to = vex_stdin.line.block ? vex_long_line_next(&vex_stdin.line) : vex_stdin.data + vex_stdin.length;
  ssize_t n;
  do n = read(STDIN_FILENO, to, VEX_LINES_PART - vex_stdin.length);
  while (n < 0 && errno == EINTR);
  if (n == 0) vex_stdin.ended = 1;
  else if (n < 0) vex_stdin.error = errno;
  else if (vex_stdin.line.block) vex_stdin.length = vex_long_line_came(&vex_stdin.line, (size_t)n, vex_stdin.data);
  else vex_stdin.length += (size_t)n;
}
/* Whether the end of the next line came. Each byte is looked at once, whatever the reads. */
static int vex_input_line_ended(void) {
  if (vex_stdin.line.block) return vex_stdin.line.ended;
  if (!vex_stdin.end && vex_stdin.searched < vex_stdin.length) {
    vex_stdin.end = memchr(vex_stdin.data + vex_stdin.start + vex_stdin.searched, '\n', vex_stdin.length - vex_stdin.searched);
    vex_stdin.searched = vex_stdin.length;
  }
  return vex_stdin.end != 0;
}
static int vex_input_has_line(void) { return vex_input_line_ended() || vex_stdin.ended || vex_stdin.error; }
/* Whether the next line, the end or an error is there, reading only what stdin already has:
   VEX_INPUT_READS times at most, so a line that never ends stops neither the other tasks nor
   a limit. */
#define VEX_INPUT_READS 64
static int vex_input_ready(void) {
  for (int reads = 0; !vex_input_has_line(); reads++) {
    if (reads == VEX_INPUT_READS || !vex_fd_ready(STDIN_FILENO, POLLIN)) return 0;
    vex_input_fill();
  }
  return 1;
}
/* Whether the running task goes on: see VEX_WAIT_INPUT. A line there when the limit is over
   wins. The start of one that came before the limit stays in vex_stdin, for the next read. */
static int vex_input_came(int known, int64_t limit, int64_t *until, int *late) {
  *late = vex_took_too_long();
  if (known || vex_input_ready()) {
    *late = 0;
    return 1;
  }
  /* An input always ready, whose line never ends, wakes the task before its time does. */
  if (*until && vex_now() >= *until) *late = 1;
  if (*late) return 1;
  if (!*until) *until = vex_sleep_until(limit);
  vex_wait_fd_until(STDIN_FILENO, POLLIN, *until);
  return 0;
}
__attribute__((cold)) static VexError vex_input_timeout(int64_t limit) { return vex_timeout_error("No line was typed within", limit, "."); }
/* The next line of the input: 1 with its text, without its "\n", 0 once the input ended,
   or -1 with the error. */
static int vex_input_read(const char **text, VexError *e) {
  while (!vex_input_has_line()) vex_input_fill();
  /* The lines read before an error come first. */
  if (vex_stdin.error && !vex_input_line_ended()) {
    *e = (VexError){ VEX_KIND_UnknownInputError, vex_stdin.error, 0 };
    vex_stdin.error = 0;
    return -1;
  }
  if (vex_stdin.line.block) *text = vex_long_line_taken(&vex_stdin.line);
  else {
    if (vex_stdin.length == 0) return 0;
    char *data = vex_stdin.data + vex_stdin.start;
    size_t n = vex_stdin.end ? (size_t)(vex_stdin.end - data) : vex_stdin.length, taken = n + (vex_stdin.end != 0);
    Result_String_Error r = vex_Bytes_to_string((vex_Bytes){ (int64_t)n, (unsigned char *)data });
    *text = r.ok ? r.value : 0;
    vex_stdin.start += taken;
    vex_stdin.length -= taken;
    vex_stdin.searched = 0;
    vex_stdin.end = 0;
  }
  if (vex_input_has_line()) vex_fd_read_ahead(STDIN_FILENO);
  if (*text) return 1;
  *e = vex_error_of(VEX_KIND_NotUtf8TextError);
  return -1;
}
/* Once VEX_WAIT_INPUT said whether the limit is over. */
static Result_Maybe_String_Error vex_input_line(int late, int64_t limit) {
  if (late) return (Result_Maybe_String_Error){ 0, { 0 }, vex_input_timeout(limit) };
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
   it read: the line's text and the node of the line after it, the end, or the error. A limit
   that is over read nothing, so it is not kept. */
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
static int vex_input_known(vex_InputReader r) { return r.node->state != 0; }
static Result_Maybe_InputLine_Error vex_InputReader_next(vex_InputReader r, int late, int64_t limit) {
  vex_InputNode *node = r.node;
  if (late) return (Result_Maybe_InputLine_Error){ 0, { 0 }, vex_input_timeout(limit) };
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
