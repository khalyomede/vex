/* The server that the tests of Tcp ask: one port for each case, and each connection its own way,
   in a process of its own, with blocking sockets. Run in an empty folder, it writes there the
   file ready once it listens, and what two of the cases saw: see tcp in tests/run.sh. The client
   is main.vex. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#define PORT 18300

static void say(int fd, const char *text) { send(fd, text, strlen(text), MSG_NOSIGNAL); }
/* Waits for the client to leave, so it always leaves first. */
static void listens(int fd) {
  char in[4096];
  while (read(fd, in, sizeof in) > 0) {}
}
static void ends(int fd) {
  shutdown(fd, SHUT_WR);
  listens(fd);
}
/* What the program finds later as a file of this name. */
static void saw(const char *name) {
  FILE *f = fopen(name, "w");
  if (f) fclose(f);
}

static void in_one_part(int fd) {
  say(fd, "+OK.\nfive!and the rest");
  ends(fd);
}
static void byte_by_byte(int fd) {
  for (const char *p = "one\ntwo\nlast"; *p; p++) {
    send(fd, p, 1, MSG_NOSIGNAL);
    usleep(2000);
  }
  ends(fd);
}
static void silent(int fd) { listens(fd); }
static void ends_in_the_middle(int fd) {
  say(fd, "abc");
  ends(fd);
}
/* What it sent arrives, then the connection is reset. */
static void resets(int fd) {
  char in;
  struct linger at_once = { 1, 0 };
  say(fd, "abc");
  if (read(fd, &in, 1) == 1) setsockopt(fd, SOL_SOCKET, SO_LINGER, &at_once, sizeof at_once);
}
static void echoes(int fd) {
  static char in[65536];
  ssize_t n;
  while ((n = read(fd, in, sizeof in)) > 0)
    for (ssize_t at = 0, k; at < n; at += k)
      if ((k = send(fd, in + at, (size_t)(n - at), MSG_NOSIGNAL)) <= 0) return;
  ends(fd);
}
/* Reads nothing for a while: what the client sends has to wait. */
static void reads_later(int fd) {
  usleep(1500000);
  listens(fd);
}
/* Says which bytes came, and how many of each in a row, up to a point. It reads slowly at
   first, so that several tasks have to wait for their turn. */
static void counts(int fd) {
  static char in[65536];
  char text[64], last = 0;
  long times = 0;
  ssize_t n;
  usleep(200000);
  while ((n = read(fd, in, sizeof in)) > 0)
    for (ssize_t i = 0; i < n; i++) {
      if (in[i] != last && last) {
        snprintf(text, sizeof text, "%ld %c%s", times, last, in[i] == '.' ? "\n" : ", ");
        say(fd, text);
        times = 0;
      }
      last = in[i] == '.' ? 0 : in[i];
      times++;
      if (!last) times = 0;
    }
}
/* The end of the client is seen. */
static void waits_for_the_end(int fd) {
  listens(fd);
  saw("ended");
}
/* It has nothing more to say, and still reads. */
static void only_reads(int fd) {
  char in[16];
  say(fd, "bye");
  shutdown(fd, SHUT_WR);
  if (read(fd, in, sizeof in) == 5 && memcmp(in, "still", 5) == 0) saw("heard");
  listens(fd);
}
/* It never stops talking. */
static void talks(int fd) {
  static char out[65536];
  memset(out, 'x', sizeof out);
  while (send(fd, out, sizeof out, MSG_NOSIGNAL) > 0) {}
}

static void (*const cases[])(int fd) = {
  in_one_part, byte_by_byte, silent, ends_in_the_middle, resets, echoes, reads_later, counts, waits_for_the_end, only_reads, talks,
};
#define CASES ((int)(sizeof cases / sizeof *cases))
/* A port whose queue is full: connecting to it never ends. */
#define FULL 18350

static int listening(int port, int queue) {
  int fd = socket(AF_INET, SOCK_STREAM, 0), one = 1;
  struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons((uint16_t)port), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
  setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
  /* What a client sends to one that reads later must not all go in the system's buffers. */
  setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &(int){ 16384 }, sizeof(int));
  if (bind(fd, (struct sockaddr *)&a, sizeof a) != 0 || listen(fd, queue) != 0) {
    printf("the server cannot listen on the port %d\n", port);
    exit(2);
  }
  return fd;
}

int main(void) {
  struct pollfd all[CASES];
  signal(SIGCHLD, SIG_IGN);
  signal(SIGPIPE, SIG_IGN);
  for (int i = 0; i < CASES; i++) all[i] = (struct pollfd){ listening(PORT + i, 200), POLLIN, 0 };
  int full = listening(FULL, 0);
  for (int i = 0; i < 4; i++) {
    struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons(FULL), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    fcntl(fd, F_SETFL, O_NONBLOCK);
    connect(fd, (struct sockaddr *)&a, sizeof a);
  }
  saw("ready");
  for (;;) {
    if (poll(all, (nfds_t)CASES, -1) < 0) continue;
    for (int i = 0; i < CASES; i++) {
      if (!all[i].revents) continue;
      int fd = accept(all[i].fd, 0, 0), one = 1;
      if (fd < 0) continue;
      if (fork() == 0) {
        for (int j = 0; j < CASES; j++) close(all[j].fd);
        close(full);
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
        cases[i](fd);
        exit(0);
      }
      close(fd);
    }
  }
}
