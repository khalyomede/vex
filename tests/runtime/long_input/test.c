/* Lines of the console's input longer than its buffer, which come in several times: half of
   one is kept while the program does something else, and nothing is lost, nor read twice.
   The runtime is the one vexc wrote for main.vex, in main.c. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
/* How the input is read: as it is, a few bytes at a time, or failing at the third read. */
static enum { AS_IT_IS, IN_PARTS, FAILING } happens;
static int reads;
static ssize_t tried_read(int fd, void *to, size_t n) {
  reads++;
  if (happens == IN_PARTS && n > 16) n = 16;
  if (happens == FAILING && reads == 3) {
    errno = EIO;
    return -1;
  }
  return read(fd, to, n);
}
#define read tried_read
#define main vex_program_main
#include "main.c"
#undef main
#undef read

#define PIPE (1 << 20)
static int to; /* what is written there is the input */
static void start(void) {
  int ends[2];
  if (pipe(ends) != 0 || fcntl(ends[1], F_SETPIPE_SZ, PIPE) < PIPE || dup2(ends[0], STDIN_FILENO) < 0) exit(2);
  close(ends[0]);
  to = ends[1];
  vex_stdin.ended = 0;
}
static void give(const char *text, size_t n) {
  if (write(to, text, n) != (ssize_t)n) exit(3);
}
static void says(const char *text) { give(text, strlen(text)); }
/* n letters, from the one at from in a text that repeats every 26. */
static void letters(size_t from, size_t n) {
  char *t = malloc(n);
  for (size_t i = 0; i < n; i++) t[i] = (char)('a' + (from + i) % 26);
  give(t, n);
  free(t);
}
/* Reads a line, and shows it: a long one by its length, and whether it is right. */
static void line(void) {
  const char *text;
  VexError e = { 0, 0, 0 };
  int found = vex_input_read(&text, &e);
  if (found == 0) printf("  the end\n");
  if (found < 0) {
    const char *message = vex_error_message(e);
    printf("  error: %s\n", message);
    vex_release_text(message);
  }
  if (found <= 0) return;
  size_t n = strlen(text), right = 0;
  while (right < n && text[right] == (char)('a' + right % 26)) right++;
  if (n < 100) printf("  \"%s\"\n", text);
  else printf("  a line of %zu bytes, %zu right%s\n", n, right, text[n - 1] == '\r' ? ", then \\r" : "");
  vex_release_text(text);
}

int main(void) {
  vex_leaks_start();

  printf("in two halves:\n");
  start();
  letters(0, 100000);
  printf("  there: %d, then: %d\n", vex_input_ready(), vex_input_ready());
  letters(100000, 200000);
  printf("  there: %d\n", vex_input_ready());
  says("\nnext\n");
  printf("  there: %d\n", vex_input_ready());
  line();
  printf("  there: %d\n", vex_input_ready());
  line();
  printf("  there: %d\n", vex_input_ready());

  printf("not a text, an empty line, and one with its \\r:\n");
  letters(0, 300000);
  says("\xff\nafter\n\n");
  letters(0, 70000);
  says("\r\n");
  for (int i = 0; i < 4; i++) line();

  printf("no end of the line at the end:\n");
  letters(0, 150000);
  close(to);
  for (int i = 0; i < 3; i++) line();

  printf("a buffer's length, more or less a byte:\n");
  start();
  for (int i = -1; i <= 1; i++) {
    letters(0, (size_t)(VEX_LINES_PART + i));
    says("\n");
  }
  close(to);
  for (int i = 0; i < 4; i++) line();

  printf("a few bytes at a time:\n");
  start();
  happens = IN_PARTS;
  letters(0, 1000000);
  says("\nnext\n");
  close(to);
  clock_t from = clock();
  line();
  line();
  printf("  in time: %s\n", (double)(clock() - from) / CLOCKS_PER_SEC < 2 ? "yes" : "no");
  line();

  printf("failing in the middle of the second line:\n");
  start();
  happens = FAILING;
  reads = 0;
  says("one\n");
  letters(0, 200000);
  says("\nthree\n");
  close(to);
  for (int i = 0; i < 5; i++) line();

  /* The program ends with half a line. */
  start();
  happens = AS_IT_IS;
  letters(0, 100000);
  printf("ends there: %d\n", vex_input_ready());
  return 0;
}
