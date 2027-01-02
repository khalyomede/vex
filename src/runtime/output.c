/* Output.log, and the error that ends a program.
   Needs: out_of_memory.c, vex_output_error_kind, which generate writes from output_errors, and
   vex_error_message. */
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
/* The text and its newline, fully written with write(2), not stdio, so every failure is seen
   with its errno, which this gives, or 0. An interrupted write is retried, and a full
   non-blocking output is waited for, as await promises. */
static int vex_write_line(int fd, const char *text) {
  int failed = 0;
  size_t length, written = 0;
  char *line = vex_with_newline(text, &length);
  while (written < length) {
    ssize_t n = write(fd, line + written, length - written);
    if (n >= 0) {
      written += (size_t)n;
    } else if (errno == EINTR) {
      continue;
    } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
      struct pollfd ready = { fd, POLLOUT, 0 };
      vex_poll(&ready, 1, -1);
    } else {
      failed = errno;
      break;
    }
  }
  free(line);
  return failed;
}
/* Output.log succeeds once the text and its newline are fully written. */
static Result_Nothing_Error vex_output_log(const char *message) {
  int failed = vex_write_line(STDOUT_FILENO, message);
  if (failed) return (Result_Nothing_Error){ 0, 0, { vex_output_error_kind(failed), failed } };
  return (Result_Nothing_Error){ 1, 0, { 0, 0 } };
}
/* A try at the top level met this error, which ends the program: its message goes to the error
   output. When this fails too, nothing else can be said. */
__attribute__((cold)) static void vex_end_with_error(VexError error) {
  const char *message = vex_error_message(error);
  vex_write_line(STDERR_FILENO, message);
  vex_release_text(message);
  vex_release_Error(error);
}
