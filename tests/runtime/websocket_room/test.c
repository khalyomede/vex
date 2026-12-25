/* A room keeps each text once, whoever it waits for, and never more of them than its
   capacity: three people who stay 90 messages behind, and one who never reads, take no more
   memory after 1,500 messages than after 100. This process is the people, with blocking
   sockets; the server is the program of main.vex, compiled, then run again by vexc --run.
   Then the frames a socket writes, of many sizes, to a side that takes a few bytes at a time. */
#define _GNU_SOURCE
#include <malloc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
/* What the program holds, in bytes, and the most it held: seen from the other process too. */
static struct { long now, most; } *held;
static void hold(void *p) {
  if (p && held && (held->now += (long)malloc_usable_size(p)) > held->most) held->most = held->now;
}
static void let_go(void *p) {
  if (p && held) held->now -= (long)malloc_usable_size(p);
}
static void *counted_malloc(size_t n) {
  void *p = malloc(n);
  hold(p);
  return p;
}
static void *counted_realloc(void *p, size_t n) {
  let_go(p);
  p = realloc(p, n);
  hold(p);
  return p;
}
static void counted_free(void *p) {
  let_go(p);
  free(p);
}
#define malloc counted_malloc
#define realloc counted_realloc
#define free counted_free
#define main vex_program_main
#include "main.c"
#undef main
#undef malloc
#undef realloc
#undef free
#include <arpa/inet.h>
#include <sys/wait.h>

#define BEHIND 90
static int read_all(int fd, unsigned char *p, size_t n) {
  for (size_t i = 0; i < n;) {
    ssize_t k = read(fd, p + i, n - i);
    if (k <= 0) return 0;
    i += (size_t)k;
  }
  return 1;
}
static int join_room(void) {
  for (int tries = 0; tries < 500; tries++) {
    int fd = socket(AF_INET, SOCK_STREAM, 0), small = 65536;
    /* What the server cannot give to the kernel, it holds. */
    setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &small, sizeof small);
    struct sockaddr_in a;
    memset(&a, 0, sizeof a);
    a.sin_family = AF_INET;
    a.sin_port = htons(18131);
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (connect(fd, (struct sockaddr *)&a, sizeof a) == 0) {
      struct timeval t = { 10, 0 };
      setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &t, sizeof t);
      static const char ask[] = "GET / HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n";
      if (write(fd, ask, sizeof ask - 1) < 0) break;
      char head[1024];
      size_t n = 0;
      while (n < sizeof head && !(n >= 4 && memcmp(head + n - 4, "\r\n\r\n", 4) == 0) && read_all(fd, (unsigned char *)head + n, 1)) n++;
      if (strncmp(head, "HTTP/1.1 101", 12) == 0) return fd;
      break;
    }
    close(fd);
    usleep(10000);
  }
  printf("could not join\n");
  exit(1);
}
/* The sizes are around those where a frame's head, or the way it is written, changes. */
static size_t size_of(int i, int mixed) {
  static const size_t sizes[] = { 8, 125, 126, 1024, 1025, 3000, 16384, 65535, 65536, 150000 };
  return mixed ? sizes[(i * 7 + i / 10) % 10] : 65536;
}
static char letter(int i, size_t at) { return (char)('a' + (i + at / 100) % 26); }
/* The text of the message i: its number, then letters. */
static void write_text(char *to, int i, size_t n) {
  for (size_t k = 0; k < n; k++) to[k] = letter(i, k);
  char number[16];
  memcpy(to, number, (size_t)snprintf(number, sizeof number, "%07d", i));
}
static size_t write_head(unsigned char *head, size_t n, int masked) {
  size_t k = 0;
  head[k++] = 0x81;
  if (n < 126) head[k++] = (unsigned char)(masked | (int)n);
  else if (n < 65536) {
    head[k++] = (unsigned char)(masked | 126);
    head[k++] = (unsigned char)(n >> 8);
    head[k++] = (unsigned char)n;
  } else {
    head[k++] = (unsigned char)(masked | 127);
    for (int i = 7; i >= 0; i--) head[k++] = (unsigned char)((uint64_t)n >> (8 * i));
  }
  return k;
}
static unsigned char wanted[1 << 18], given[1 << 18];
static void say(int fd, int i, int mixed) {
  size_t n = size_of(i, mixed), k = write_head(given, n, 128);
  memset(given + k, 0, 4);
  write_text((char *)given + k + 4, i, n);
  for (size_t at = 0; at < k + 4 + n;) {
    ssize_t w = write(fd, given + at, k + 4 + n - at);
    if (w <= 0) {
      printf("could not say a text\n");
      exit(1);
    }
    at += (size_t)w;
  }
}
/* Whether the next message is the message i, whole. */
static int hears(int fd, int i, int mixed) {
  size_t n = size_of(i, mixed), k = write_head(wanted, n, 0);
  write_text((char *)wanted + k, i, n);
  return read_all(fd, given, k + n) && memcmp(wanted, given, k + n) == 0;
}
/* The most memory a process had, in kilobytes. */
static long most_of(pid_t pid) {
  char path[64], line[256];
  long kb = -1;
  snprintf(path, sizeof path, "/proc/%d/status", (int)pid);
  FILE *f = fopen(path, "r");
  while (f && fgets(line, sizeof line, f)) sscanf(line, "VmHWM: %ld", &kb);
  if (f) fclose(f);
  return kb;
}
static void people(pid_t server, int run) {
  int talks = join_room(), never = join_room(), slow[3], wrong = 0, last = 0;
  for (int k = 0; k < 3; k++) slow[k] = join_room();
  usleep(50000);
  for (int mixed = 0; mixed < 2; mixed++) {
    int first = last + 1;
    last += mixed ? 1000 : 1500;
    for (int i = first; i <= last; i++) {
      say(talks, i, mixed);
      wrong += !hears(talks, i, mixed);
      for (int k = 0; k < 3; k++)
        if (i - BEHIND >= first) wrong += !hears(slow[k], i - BEHIND, mixed);
    }
    for (int k = 0; k < 3; k++)
      for (int i = last - BEHIND + 1; i <= last; i++) wrong += !hears(slow[k], i, mixed);
    printf("%d messages%s heard by the four who read, %d wrong\n", last - first + 1, mixed ? " of many sizes" : "", wrong);
    if (!mixed) {
      /* 90 messages are 6 MB. With --run, garbage is counted too. */
      long kb = run ? most_of(server) : held->most / 1024, most = run ? 64 * 1024 : 8 * 1024;
      printf("the server held little: %s\n", kb > 0 && kb < most ? "yes" : "no");
      if (kb <= 0 || kb >= most) printf("it held up to %ld KB\n", kb);
    }
  }
  int heard = 0;
  while (heard < last && hears(never, heard + 1, 0)) heard++;
  printf("the one who never read was cut, a part of the messages sent: %s\n", heard < 1000 ? "yes" : "no");
  kill(server, SIGTERM);
  close(talks);
  close(never);
  for (int k = 0; k < 3; k++) close(slow[k]);
  int status;
  waitpid(server, &status, 0);
  printf("the server ended by signal %d, exit %d\n", WIFSIGNALED(status) ? WTERMSIG(status) : 0, WIFEXITED(status) ? WEXITSTATUS(status) : 0);
}

/* A socket's frames, in a process of its own: each payload is written as it is, or masked
   for a client, and released once it is written. */
static void frames(int client) {
  int pair[2], small = 4096, wrong = 0;
  if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) exit(1);
  setsockopt(pair[0], SOL_SOCKET, SO_SNDBUF, &small, sizeof small);
  fcntl(pair[0], F_SETFL, O_NONBLOCK);
  fcntl(pair[1], F_SETFL, O_NONBLOCK);
  vex_WebSocket ws = vex_ws_new(1000, 1000, (vex_AsyncFn_WebSocket_to_WebSocketClose){ 0 });
  ws->fd = pair[0];
  ws->client = client;
  int put = 0, got = 0, most = 0;
  size_t have = 0;
  unsigned char head[14];
  int64_t before = vex_live;
  while (got < 3000) {
    /* Up to 40 frames wait. */
    for (int more = put % 41 + 1; more > 0 && put < 3000 && ws->frames_length < 40; more--, put++) {
      size_t n = put % 3 ? (size_t)(put % 200) : size_of(put, 1);
      char *text = n ? vex_alloc(n) : 0;
      for (size_t k = 0; k < n; k++) text[k] = letter(put, k);
      vex_ws_frame(ws, 2, text, n, put & 1);
      if (ws->frames_length > most) most = (int)ws->frames_length;
    }
    vex_ws_flush(ws);
    /* A frame may come in parts, and a part of the next one with it. */
    ssize_t r = read(pair[1], given + have, sizeof given - have < 5000 ? sizeof given - have : 5000);
    if (r > 0) have += (size_t)r;
    for (;;) {
      if (have < 2) break;
      size_t n = given[1] & 127, extra = n == 126 ? 2 : n == 127 ? 8 : 0, k = 2 + extra + (client ? 4 : 0);
      if (have < k) break;
      if (extra) n = 0;
      for (size_t i = 0; i < extra; i++) n = n << 8 | given[2 + i];
      if (have < k + n) break;
      memcpy(head, given, k);
      wrong += n != (got % 3 ? (size_t)(got % 200) : size_of(got, 1)) || (given[1] >> 7) != client;
      for (size_t i = 0; i < n; i++)
        if ((char)(given[k + i] ^ (client ? head[k - 4 + (i & 3)] : 0)) != letter(got, i)) {
          wrong++;
          break;
        }
      have -= k + n;
      memmove(given, given + k + n, have);
      got++;
    }
  }
  printf("%s: 3000 frames, up to %d waiting, %d wrong, all released: %s\n", client ? "a client" : "a server", most, wrong,
         vex_live == before && !ws->frames_length && !ws->waiting && ws->queued == ws->written ? "yes" : "no");
  /* What never leaves is released with the socket. */
  for (int i = 0; i < 100; i++) vex_ws_frame(ws, 2, vex_alloc(100000), 100000, 1);
  vex_ws_flush(ws);
  vex_ws_release(ws);
  printf("values alive after: %lld\n", (long long)(vex_live - before + 1));
  close(pair[1]);
}

int main(void) {
  /* Something lost would be waited for. */
  alarm(100);
  frames(0);
  frames(1);
  held = mmap(0, sizeof *held, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
  if (held == MAP_FAILED) return 1;
  for (int run = 0; run < 2; run++) {
    printf("== %s ==\n", run ? "vexc --run" : "compiled");
    fflush(stdout);
    pid_t server = fork();
    if (server == 0) {
      setenv("VEX_LEAKS", "server.leaks", 1);
      if (!run) exit(vex_program_main());
      execlp("vexc", "vexc", "--run", "main.vex", (char *)0);
      _exit(127);
    }
    people(server, run);
    long long left = -1;
    FILE *f = run ? 0 : fopen("server.leaks", "r");
    if (f && fscanf(f, "%lld", &left) != 1) left = -1;
    if (f) fclose(f);
    if (!run) printf("the server left %lld values alive\n", left);
  }
  return 0;
}
