/* Output.log.
   Needs: out_of_memory.c, and vex_output_error_kind, which generate writes from output_errors. */
#include "declared.h"


/* The text and a "\n" after it, so that one write takes both: length bytes of malloc(3). */
static char *vex_with_newline(const char *text, size_t *length) {
  size_t n = strlen(text);
  char *line = vex_malloc(n + 1);
  memcpy(line, text, n);
  line[n] = '\n';
  *length = n + 1;
  return line;
}
/* Output.log succeeds once the text and its newline are fully written. It writes with
   write(2), not stdio, so every failure is seen with its errno. An interrupted write
   is retried, and a full non-blocking output is waited for, as await promises. */
static Result_Nothing_Error vex_output_log(const char *message) {
  Result_Nothing_Error r = { 1, 0, { 0, 0 } };
  size_t length, written = 0;
  char *line = vex_with_newline(message, &length);
  while (written < length) {
    ssize_t n = write(STDOUT_FILENO, line + written, length - written);
    if (n >= 0) {
      written += (size_t)n;
    } else if (errno == EINTR) {
      continue;
    } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
      struct pollfd ready = { STDOUT_FILENO, POLLOUT, 0 };
      vex_poll(&ready, 1, -1);
    } else {
      r.ok = 0;
      r.error = (VexError){ vex_output_error_kind(errno), errno };
      break;
    }
  }
  free(line);
  return r;
}
