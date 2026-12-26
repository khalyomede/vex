/* failing <how> <command>...: runs the command with a console's input that fails in the
   middle of a line, and prints what the command prints. Only the system makes a real input
   fail, so it is one of these:

     socket    its other side is closed before it read what it was sent: what it wrote
               can be read, then reading fails once, then the input ends.
     terminal  its other side is closed: reading fails until it is opened again. Once the
               command printed a line starting with "error", the next part is written there,
               and the other side closed again: a line goes on after a failure. */
#define _GNU_SOURCE
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

#define PARTS 3
static char parts[PARTS][200000];

static void give(int fd, const char *text) {
  for (size_t n = strlen(text); n;) {
    ssize_t k = write(fd, text, n);
    if (k <= 0) return; /* the command ended */
    text += k;
    n -= (size_t)k;
  }
}
/* The terminal's other side, where nothing is changed in what is written. */
static int other_side(int terminal) {
  struct termios t;
  int fd = open(ptsname(terminal), O_RDWR | O_NOCTTY);
  if (fd < 0 || tcgetattr(fd, &t) < 0) return fd;
  cfmakeraw(&t);
  tcsetattr(fd, TCSANOW, &t);
  return fd;
}

int main(int count, char **arguments) {
  int input, given[2], printed[2], status = 0, next = 1;
  if (count < 3) return 2;
  int terminal = strcmp(arguments[1], "terminal") == 0;
  signal(SIGPIPE, SIG_IGN);
  strcpy(parts[0], "one\ntwo starts");
  /* The second failure is in a line longer than what is read at once. */
  strcpy(parts[1], ", and ends\nthree\n");
  memset(parts[1] + strlen(parts[1]), 'a', 100000);
  memset(parts[2], 'b', 100000);
  strcat(parts[2], "\nfour starts");
  if (terminal) {
    input = posix_openpt(O_RDWR | O_NOCTTY);
    if (input < 0 || grantpt(input) < 0 || unlockpt(input) < 0) return 2;
    given[0] = other_side(input);
    fcntl(input, F_SETFD, FD_CLOEXEC);
  } else {
    if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, given) < 0) return 2;
    input = given[1];
    give(input, "never read");
  }
  give(given[0], parts[0]);
  close(given[0]);
  if (pipe2(printed, O_CLOEXEC) < 0) return 2;
  pid_t command = fork();
  if (command == 0) {
    signal(SIGPIPE, SIG_DFL);
    dup2(input, 0);
    dup2(printed[1], 1);
    dup2(printed[1], 2);
    execvp(arguments[2], arguments + 2);
    _exit(127);
  }
  close(printed[1]);
  if (!terminal) close(input);
  FILE *lines = fdopen(printed[0], "r");
  char line[4096];
  while (fgets(line, sizeof line, lines)) {
    fputs(line, stdout);
    if (!terminal || next == PARTS || strncmp(line, "error", 5) != 0) continue;
    int fd = other_side(input);
    if (fd < 0) continue;
    give(fd, parts[next++]);
    close(fd);
  }
  waitpid(command, &status, 0);
  fflush(stdout);
  if (WIFSIGNALED(status)) printf("ended by the signal %d\n", WTERMSIG(status));
  return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}
