/* No memory left: the program says so on its error output, then ends with the exit code 134.
   No signal ends it, which could save all its memory in a file, and it asks for no memory
   to say it. The runtime is the one vexc wrote for main.vex, in main.c. */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>
/* How many blocks the system still gives; asking for more after a refusal is wrong. */
static int left = 1 << 30;
static int given(void) {
  if (left == 0) {
    left = -1;
    return 0;
  }
  if (left < 0) _exit(1);
  left--;
  return 1;
}
static void *few_malloc(size_t n) { return given() ? malloc(n) : 0; }
static void *few_realloc(void *p, size_t n) { return given() ? realloc(p, n) : 0; }
static void *few_calloc(size_t n, size_t size) { return given() ? calloc(n, size) : 0; }
#define malloc few_malloc
#define realloc few_realloc
#define calloc few_calloc
#define main vex_program_main
#include "main.c"
#undef main
#undef malloc
#undef realloc
#undef calloc

static void a_text(void) { vex_concat(2, "a text ", "and more"); }
static void a_list(void) {
  void *items = vex_alloc(0);
  for (int64_t i = 0;; i++) items = vex_room(items, i, sizeof i);
}
static void a_line(void) {
  int ends[2];
  if (pipe(ends) != 0 || dup2(ends[0], STDIN_FILENO) < 0) _exit(2);
  if (fork() == 0) {
    /* Nobody else reads the pipe: writing there ends this process once the line is not read. */
    close(ends[0]);
    close(STDIN_FILENO);
    char part[1000] = { 0 };
    memset(part, 'x', sizeof part);
    for (int i = 0; i < 1000; i++)
      if (write(ends[1], part, sizeof part) < 0) break;
    _exit(0);
  }
  close(ends[1]);
  const char *text;
  VexError e;
  vex_input_read(&text, &e);
}

int main(void) {
  vex_leaks_start();
  static const struct { const char *name; void (*runs)(void); int blocks; } tried[] = {
    { "the first text", a_text, 0 }, { "a list that grows", a_list, 5 }, { "the buffer of the input", a_line, 0 }, { "a long line", a_line, 3 },
  };
  for (size_t i = 0; i < sizeof tried / sizeof *tried; i++) {
    int said[2], status;
    if (pipe(said) != 0) return 2;
    pid_t child = fork();
    if (child == 0) {
      dup2(said[1], STDERR_FILENO);
      left = tried[i].blocks;
      tried[i].runs();
      _exit(0);
    }
    close(said[1]);
    char message[200] = "";
    ssize_t n = read(said[0], message, sizeof message - 1);
    if (n > 0 && message[n - 1] == '\n') message[n - 1] = 0;
    waitpid(child, &status, 0);
    close(said[0]);
    printf("%s: \"%s\", ", tried[i].name, message);
    if (WIFEXITED(status)) printf("exit %d\n", WEXITSTATUS(status));
    else printf("signal %d\n", WTERMSIG(status));
    fflush(stdout);
  }
  return 0;
}
