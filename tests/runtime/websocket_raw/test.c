/* WebSockets, given what a correct client never sends: frames that break the protocol, bad
   handshakes, a client that stops reading, answers no ping or hangs up. This process is
   the client, with blocking sockets; the server is the program of main.vex, compiled, then
   run again by vexc --run: both must answer the same. What each server logs is shown after
   what its client saw. */
#define _GNU_SOURCE
#define main vex_program_main
#include "main.c"
#undef main
#include <arpa/inet.h>
#include <sys/wait.h>

#define MANY 300

static int connect_server(void) {
  for (int tries = 0; tries < 500; tries++) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in a;
    memset(&a, 0, sizeof a);
    a.sin_family = AF_INET;
    a.sin_port = htons(18091);
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (connect(fd, (struct sockaddr *)&a, sizeof a) == 0) {
      struct timeval t = { 5, 0 };
      setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &t, sizeof t);
      return fd;
    }
    close(fd);
    usleep(10000);
  }
  printf("could not connect\n");
  exit(1);
}
static void send_all(int fd, const void *s, size_t n) {
  if (send(fd, s, n, MSG_NOSIGNAL) != (ssize_t)n) printf("write failed\n");
}
static int read_all(int fd, unsigned char *p, size_t n) {
  for (size_t i = 0; i < n;) {
    ssize_t k = read(fd, p + i, n - i);
    if (k <= 0) return 0;
    i += (size_t)k;
  }
  return 1;
}
#define KEY "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n"
#define UP "Upgrade: websocket\r\nConnection: keep-alive, Upgrade\r\nSec-WebSocket-Version: 13\r\n"
/* Sends a request, and shows the head of the answer when told to. */
static int ask(const char *what, const char *first, const char *headers) {
  int fd = connect_server();
  char text[1024];
  int n = snprintf(text, sizeof text, "%s HTTP/1.1\r\nHost: localhost\r\n%s\r\n", first, headers);
  send_all(fd, text, (size_t)n);
  size_t len = 0;
  while (len < sizeof text - 1 && !(len >= 4 && memcmp(text + len - 4, "\r\n\r\n", 4) == 0)) {
    if (!read_all(fd, (unsigned char *)text + len, 1)) break;
    len++;
  }
  text[len] = 0;
  if (what) {
    char *line = strtok(text, "\r\n");
    printf("%s: %s\n", what, line ? line : "nothing");
    while ((line = strtok(0, "\r\n")))
      if (strncmp(line, "date", 4) != 0 && strncmp(line, "content-", 8) != 0) printf("  %s\n", line);
  }
  return fd;
}
static int open_socket(const char *path) {
  char first[64];
  snprintf(first, sizeof first, "GET %s", path);
  return ask(0, first, UP KEY);
}
/* A frame: its first byte, a length as it is written, whether it is masked, its payload. */
static size_t frame(unsigned char *out, int first, uint64_t length, int width, int masked, const char *data, size_t n) {
  size_t k = 0;
  out[k++] = (unsigned char)first;
  out[k++] = (unsigned char)((masked ? 128 : 0) | (width == 0 ? (int)length : width == 2 ? 126 : 127));
  for (int i = width - 1; i >= 0; i--) out[k++] = (unsigned char)(length >> (8 * i));
  static const unsigned char mask[4] = { 0x37, 0xfa, 0x21, 0x3d };
  if (masked) for (int i = 0; i < 4; i++) out[k++] = mask[i];
  for (size_t i = 0; i < n; i++) out[k++] = (unsigned char)data[i] ^ (masked ? mask[i & 3] : 0);
  return k;
}
static void send_frame(int fd, int first, const char *data, size_t n) {
  unsigned char out[2048];
  send_all(fd, out, frame(out, first, n, n < 126 ? 0 : 2, 1, data, n));
}
static void send_text(int fd, const char *s) { send_frame(fd, 0x81, s, strlen(s)); }
/* Shows the next frame: 0 once the server closed the connection. */
static int show(int fd, const char *what) {
  unsigned char head[2], more[8], data[4096];
  errno = 0;
  if (!read_all(fd, head, 2)) {
    printf("%s: %s\n", what, errno == EAGAIN ? "nothing came" : errno ? "reset" : "closed");
    return 0;
  }
  uint64_t n = head[1] & 127;
  int extra = n == 126 ? 2 : n == 127 ? 8 : 0;
  if (extra) {
    n = 0;
    if (read_all(fd, more, (size_t)extra))
      for (int i = 0; i < extra; i++) n = n << 8 | more[i];
  }
  if (n > sizeof data || !read_all(fd, data, n)) {
    printf("%s: a frame of %llu bytes, cut\n", what, (unsigned long long)n);
    return 0;
  }
  int kind = head[0];
  if (kind == 0x88 && n >= 2) printf("%s: close %d \"%.*s\"\n", what, data[0] << 8 | data[1], (int)n - 2, data + 2);
  else if (kind == 0x88) printf("%s: close, no code\n", what);
  else if (n > 60) printf("%s: %02x, %llu bytes\n", what, kind, (unsigned long long)n);
  else {
    printf("%s: %02x \"", what, kind);
    for (uint64_t i = 0; i < n; i++) printf(data[i] < 32 || data[i] > 126 ? "\\x%02x" : "%c", data[i]);
    printf("\"\n");
  }
  return 1;
}
/* A whole exchange of raw bytes on a new socket: what the server answers, to the end. */
static void raw(const char *what, const unsigned char *bytes, size_t n) {
  int fd = open_socket("/echo");
  send_all(fd, bytes, n);
  while (show(fd, what)) {}
  close(fd);
}
static void one(const char *what, int first, uint64_t length, int width, int masked, const char *data, size_t n) {
  unsigned char out[2048];
  raw(what, out, frame(out, first, length, width, masked, data, n));
}
static void two(const char *what, int a, const char *s, int b, const char *t) {
  unsigned char out[2048];
  size_t n = frame(out, a, strlen(s), 0, 1, s, strlen(s));
  raw(what, out, n + frame(out + n, b, strlen(t), 0, 1, t, strlen(t)));
}
static double now(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (double)t.tv_sec + (double)t.tv_nsec / 1e9;
}

static void client(pid_t server) {
  char big[1200];
  memset(big, 'z', sizeof big);

  /* Handshakes. */
  close(ask("handshake", "GET /echo", UP KEY));
  usleep(50000);
  close(ask("allowed origin", "GET /echo", UP KEY "Origin: https://chat.example.com\r\n"));
  usleep(50000);
  close(ask("other origin", "GET /echo", UP KEY "Origin: https://evil.example.com\r\n"));
  static const char *const allowed[] = {"https://CHAT.example.com", "https://chat.example.com:443", "http://local.example.com", "http://local.example.com:80", "https://example.com:8443"};
  static const char *const others[] = {
      "null",
      "",
      "http://chat.example.com",
      "https://chat.example.com:8443",
      "https://chat.example.com.evil.com",
      "https://evil-chat.example.com",
      "https://chat.example.com/",
      "https://chat.example.com@evil.com",
      "https://chat.example.com https://evil.com",
      "https://local.example.com",
      "https://example.com",
      "https://example.com:08443",
      "https://socket.example.com",
      "https://socket.example.com/books",
      "https://query.example.com",
      "https://query.example.com?a=b",
      "wss://chat.example.com",
      "http://ws.example.com",
      "ws://ws.example.com",
      "chat.example.com",
      "*",
  };
  char what[200], headers[400];
  for (size_t i = 0; i < sizeof allowed / sizeof *allowed; i++) {
    snprintf(what, sizeof what, "origin %s", allowed[i]);
    snprintf(headers, sizeof headers, UP KEY "Origin: %s\r\n", allowed[i]);
    close(ask(what, "GET /echo", headers));
    usleep(50000);
  }
  for (size_t i = 0; i < sizeof others / sizeof *others; i++) {
    snprintf(what, sizeof what, "origin \"%s\"", others[i]);
    snprintf(headers, sizeof headers, UP KEY "Origin: %s\r\n", others[i]);
    close(ask(what, "GET /echo", headers));
  }
  close(ask("no upgrade", "GET /echo", ""));
  close(ask("no connection header", "GET /echo", "Upgrade: websocket\r\nSec-WebSocket-Version: 13\r\n" KEY));
  close(ask("post", "POST /echo", UP KEY));
  close(ask("version 8", "GET /echo", "Upgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 8\r\n" KEY));
  close(ask("no key", "GET /echo", UP));
  close(ask("short key", "GET /echo", UP "Sec-WebSocket-Key: dGhlIHNhbXBsZQ==\r\n"));
  close(ask("no extension", "GET /echo", UP KEY "Sec-WebSocket-Extensions: permessage-deflate\r\n"));
  usleep(50000);

  /* Messages. */
  int fd = open_socket("/echo");
  send_text(fd, "hello");
  show(fd, "text");
  send_frame(fd, 0x82, "\0\1\377", 3);
  show(fd, "bytes");
  send_text(fd, "");
  show(fd, "empty");
  send_frame(fd, 0x81, big, 1000);
  show(fd, "largest");
  /* "\303\251" is cut between two frames, with a ping between them. */
  send_frame(fd, 0x01, "caf\303", 4);
  send_frame(fd, 0x89, "are you there", 13);
  send_frame(fd, 0x00, "\251", 1);
  send_frame(fd, 0x80, "", 0);
  show(fd, "ping between fragments");
  show(fd, "fragments");
  send_frame(fd, 0x8a, "nobody asked", 12);
  /* A byte at a time. */
  unsigned char slow[32];
  size_t n = frame(slow, 0x81, 4, 0, 1, "slow", 4);
  for (size_t i = 0; i < n; i++) {
    send_all(fd, slow + i, 1);
    usleep(1000);
  }
  show(fd, "byte by byte");
  /* Several at once are answered in order. */
  unsigned char three[64];
  n = frame(three, 0x81, 1, 0, 1, "1", 1);
  n += frame(three + n, 0x81, 1, 0, 1, "2", 1);
  n += frame(three + n, 0x81, 1, 0, 1, "3", 1);
  send_all(fd, three, n);
  for (int i = 0; i < 3; i++) show(fd, "at once");
  send_frame(fd, 0x88, "\003\350done", 6);
  while (show(fd, "client closes")) {}
  close(fd);
  one("close without a code", 0x88, 0, 0, 1, "", 0);
  one("close with a code of its own", 0x88, 6, 0, 1, "\017\241bye!", 6);

  /* What breaks the protocol. */
  one("not masked", 0x81, 2, 0, 0, "hi", 2);
  one("reserved bit", 0xC1, 2, 0, 1, "hi", 2);
  one("unknown kind", 0x83, 2, 0, 1, "hi", 2);
  one("unknown control", 0x8B, 0, 0, 1, "", 0);
  one("rest of nothing", 0x80, 2, 0, 1, "hi", 2);
  two("message inside a message", 0x01, "a", 0x81, "b");
  one("ping in fragments", 0x09, 1, 0, 1, "p", 1);
  one("long ping", 0x89, 126, 2, 1, big, 126);
  one("length written long", 0x81, 2, 2, 1, "hi", 2);
  one("length above 63 bits", 0x82, UINT64_C(1) << 63, 8, 1, "hi", 2);
  one("not UTF-8", 0x81, 2, 0, 1, "\303\050", 2);
  one("surrogate", 0x81, 3, 0, 1, "\355\240\200", 3);
  one("byte 0", 0x81, 3, 0, 1, "a\0b", 3);
  one("too large", 0x82, 1001, 2, 1, big, 1001);
  one("far too large, only announced", 0x82, UINT64_C(1) << 40, 8, 1, "hi", 2);
  fd = open_socket("/echo");
  send_frame(fd, 0x01, big, 600);
  send_frame(fd, 0x80, big, 600);
  while (show(fd, "too large in fragments")) {}
  close(fd);
  one("close with half a code", 0x88, 1, 0, 1, "\003", 1);
  one("close with a reserved code", 0x88, 2, 0, 1, "\003\355", 2);
  one("close with a reason not UTF-8", 0x88, 4, 0, 1, "\003\350\377\377", 4);

  /* Hanging up. */
  fd = open_socket("/echo");
  close(fd);
  usleep(100000);

  /* Limits: a receive, then pings: answered, the socket goes on; not answered, it is lost. */
  fd = open_socket("/wait");
  show(fd, "receive gives up");
  show(fd, "and says so once");
  send_text(fd, "still here");
  show(fd, "then goes on");
  close(fd);
  usleep(100000);
  fd = open_socket("/ping");
  double from = now();
  for (int i = 0; i < 3; i++) {
    show(fd, "pinged");
    send_frame(fd, 0x8a, "", 0);
  }
  send_text(fd, "alive");
  show(fd, "alive after pongs");
  while (show(fd, "no pong")) {}
  printf("lost in time: %s\n", now() - from >= 0.95 && now() - from < 3 ? "yes" : "no");
  close(fd);
  /* A server kept busy for longer than two pings sends its ping late: the other side still
     has all its time to answer. The signals stop it for as long on any machine. */
  fd = open_socket("/ping");
  show(fd, "pinged");
  send_frame(fd, 0x8a, "", 0);
  usleep(50000);
  kill(server, SIGSTOP);
  usleep(600000);
  kill(server, SIGCONT);
  show(fd, "pinged late");
  send_frame(fd, 0x8a, "", 0);
  send_text(fd, "alive");
  show(fd, "alive after a late ping");
  send_frame(fd, 0x88, "\003\350", 2);
  while (show(fd, "late, then closed")) {}
  close(fd);

  /* A client that does not read. */
  fd = open_socket("/flood");
  usleep(1500000);
  close(fd);

  /* Two tasks on one socket, and a close from the program. */
  fd = open_socket("/room");
  send_text(fd, "hi");
  show(fd, "room");
  send_text(fd, "kick");
  show(fd, "kicked");
  send_frame(fd, 0x88, "\017\241", 2);
  show(fd, "kicked, then");
  close(fd);
  usleep(50000);

  /* Many at once. */
  static int all[MANY];
  int right = 0;
  for (int i = 0; i < MANY; i++) all[i] = open_socket("/room");
  for (int i = 0; i < MANY; i++) {
    char text[32];
    snprintf(text, sizeof text, "%d", i);
    send_text(all[i], text);
  }
  for (int i = 0; i < MANY; i++) {
    unsigned char got[64];
    char want[32];
    int k = snprintf(want, sizeof want, "room: %d", i);
    if (read_all(all[i], got, (size_t)k + 2) && got[0] == 0x81 && got[1] == k && memcmp(got + 2, want, (size_t)k) == 0) right++;
  }
  printf("many: %d of %d answered\n", right, MANY);
  for (int i = 0; i < MANY; i++) {
    send_frame(all[i], 0x88, "\003\350", 2);
    unsigned char got[4];
    if (!read_all(all[i], got, 4) || got[0] != 0x88) printf("many: no close\n");
    close(all[i]);
  }
  usleep(200000);

  /* Stopping: each socket is told 1001; a handler that does not look has stop_timeout. */
  fd = open_socket("/echo");
  int asleep = open_socket("/sleep");
  send_text(fd, "last");
  show(fd, "before the stop");
  from = now();
  kill(server, SIGTERM);
  show(fd, "stopped");
  show(asleep, "stopped, asleep");
  send_frame(fd, 0x88, "\003\351", 2);
  send_frame(asleep, 0x88, "\003\351", 2);
  show(fd, "stopped, then");
  show(asleep, "stopped, asleep, then");
  int status;
  waitpid(server, &status, 0);
  printf("stopped within its limit: %s\n", now() - from < 3 ? "yes" : "no");
  printf("the server ended by signal %d, exit %d\n", WIFSIGNALED(status) ? WTERMSIG(status) : 0, WIFEXITED(status) ? WEXITSTATUS(status) : 0);
  close(fd);
  close(asleep);
}

/* The server's log, the same line several times in a row being shown once, with a count. */
static void show_log(void) {
  printf("-- the server's log --\n");
  FILE *f = fopen("server.log", "r");
  if (!f) return;
  char last[512] = "", line[512];
  int count = 0;
  for (;;) {
    char *got = fgets(line, sizeof line, f);
    if (got && strcmp(line, last) == 0) {
      count++;
      continue;
    }
    if (count > 1) printf("%d times ", count);
    fputs(last, stdout);
    if (!got) break;
    strcpy(last, line);
    count = 1;
  }
  fclose(f);
}

int main(void) {
  for (int run = 0; run < 2; run++) {
    printf("== %s ==\n", run ? "vexc --run" : "compiled");
    fflush(stdout);
    pid_t server = fork();
    if (server == 0) {
      int log = open("server.log", O_WRONLY | O_CREAT | O_TRUNC, 0644);
      dup2(log, 1);
      setenv("VEX_LEAKS", "server.leaks", 1);
      if (!run) exit(vex_program_main());
      execlp("vexc", "vexc", "--run", "main.vex", (char *)0);
      _exit(127);
    }
    client(server);
    show_log();
    long long left = -1;
    FILE *f = run ? 0 : fopen("server.leaks", "r");
    if (f && fscanf(f, "%lld", &left) != 1) left = -1;
    if (f) fclose(f);
    if (!run) printf("the server left %lld values alive\n", left);
  }
  return 0;
}
