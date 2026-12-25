/* The HTTP server once it holds max_connections, here 3: a new connection takes the place of
   the one that waited longest for its client to send a request, or waits until there is
   room, and nobody gets an error. This process is the client; the server is the program of
   main.vex, compiled, then run again by vexc --run: both must do the same. header_timeout is
   3 s, so what takes less than 2 s did not wait for it. */
#define _GNU_SOURCE
#define main vex_program_main
#include "main.c"
#undef main
#include <arpa/inet.h>
#include <sys/wait.h>

static int64_t now_ms(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec * 1000LL + t.tv_nsec / 1000000;
}
static void pause_ms(int ms) { usleep((useconds_t)ms * 1000); }
/* Connected as soon as the system has it in its queue, before the server accepts it. */
static int open_one(void) {
  for (int tries = 0; tries < 500; tries++) {
    int fd = socket(AF_INET, SOCK_STREAM, 0), one = 1;
    struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons(18127), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    if (connect(fd, (struct sockaddr *)&a, sizeof a) == 0) {
      struct timeval t = { 10, 0 };
      setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &t, sizeof t);
      setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
      return fd;
    }
    close(fd);
    pause_ms(10);
  }
  printf("could not connect\n");
  exit(1);
}
static void say(int fd, const char *s) { if (send(fd, s, strlen(s), MSG_NOSIGNAL) < 0) {} }
static void ask(int fd, const char *path) {
  char text[200];
  snprintf(text, sizeof text, "GET %s HTTP/1.1\r\nHost: x\r\n\r\n", path);
  say(fd, text);
}
/* The status of the next answer, read with its short body: 0 when the server closed the
   connection, -1 when it cut it, -2 when nothing came. */
static int answer(int fd) {
  char in[4096];
  size_t n = 0;
  for (;;) {
    ssize_t k = recv(fd, in + n, sizeof in - 1 - n, 0);
    if (k == 0) return 0;
    if (k < 0) return errno == EAGAIN || errno == EWOULDBLOCK ? -2 : -1;
    n += (size_t)k;
    in[n] = 0;
    char *end = strstr(in, "\r\n\r\n"), *length = strstr(in, "content-length: ");
    if (end && (size_t)(end + 4 - in) + (length ? strtoul(length + 16, 0, 10) : 0) <= n) return atoi(in + 9);
  }
}
static int get(int fd, const char *path) {
  ask(fd, path);
  return answer(fd);
}
/* Whether the server closed it: it says nothing otherwise. */
static const char *state(int fd) {
  char c;
  ssize_t n = recv(fd, &c, 1, MSG_PEEK | MSG_DONTWAIT);
  return n == 0 ? "closed" : n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK) ? "open" : "cut";
}
static void drop(int *fds, int n) {
  for (int i = 0; i < n; i++) close(fds[i]);
  /* The server sees them closed before what comes next. */
  pause_ms(100);
}
static const char *soon(int64_t from) { return now_ms() - from < 2000 ? "soon" : "late"; }

/* Three connections kept open: a fourth takes the place of the one idle for longest. */
static void idle_ones(void) {
  int fds[5];
  for (int i = 0; i < 3; i++) {
    fds[i] = open_one();
    get(fds[i], "/");
    pause_ms(20);
  }
  /* The first one asks again, so the second is now the oldest. */
  int again = get(fds[0], "/");
  pause_ms(300);
  printf("three idle, and nobody else: %d, %s, %s, %s\n", again, state(fds[0]), state(fds[1]), state(fds[2]));
  int64_t from = now_ms();
  fds[3] = open_one();
  int status = get(fds[3], "/");
  printf("a fourth: %d, %s; the others: %s, %s, %s\n", status, soon(from), state(fds[0]), state(fds[1]), state(fds[2]));
  from = now_ms();
  fds[4] = open_one();
  status = get(fds[4], "/");
  printf("a fifth: %d, %s; the others: %s, %s, %s\n", status, soon(from), state(fds[0]), state(fds[2]), state(fds[3]));
  status = get(fds[0], "/");
  printf("one kept: %d\n", status);
  drop(fds, 5);
}
/* Three that never send anything do not keep the places either. */
static void silent_ones(void) {
  int fds[4];
  for (int i = 0; i < 3; i++) fds[i] = open_one();
  int64_t from = now_ms();
  fds[3] = open_one();
  int status = get(fds[3], "/");
  printf("after three silent ones: %d, %s\n", status, soon(from));
  drop(fds, 4);
}
/* Three being answered are not closed: the others wait for them to end. */
static void busy_ones(void) {
  int fds[6], statuses[6];
  for (int i = 0; i < 3; i++) {
    fds[i] = open_one();
    say(fds[i], "GET /slow HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n");
  }
  pause_ms(100);
  for (int i = 3; i < 6; i++) {
    fds[i] = open_one();
    ask(fds[i], "/");
  }
  pause_ms(100);
  printf("while three are answered, the others: %s, %s, %s\n", state(fds[3]), state(fds[4]), state(fds[5]));
  int64_t from = now_ms();
  for (int i = 0; i < 6; i++) statuses[i] = answer(fds[i]);
  printf("then: %d, %d, %d, %d, %d, %d, %s\n", statuses[0], statuses[1], statuses[2], statuses[3], statuses[4], statuses[5], soon(from));
  drop(fds, 6);
}
/* A crowd that comes at once, each sending its request a moment later. */
static void crowd(void) {
  int fds[40], right = 0;
  for (int i = 0; i < 40; i++) fds[i] = open_one();
  pause_ms(20);
  for (int i = 0; i < 40; i++) say(fds[i], "GET / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n");
  int64_t from = now_ms();
  for (int i = 0; i < 40; i++) right += answer(fds[i]) == 200;
  printf("a crowd: %d right of 40, %s\n", right, soon(from));
  drop(fds, 40);
}
/* A request that started has header_timeout to come whole: the next one waits for that. */
static void started_ones(void) {
  int fds[4];
  for (int i = 0; i < 3; i++) say(fds[i] = open_one(), "GET / HT");
  pause_ms(100);
  int64_t from = now_ms();
  fds[3] = open_one();
  int status = get(fds[3], "/");
  printf("after three that stopped in a request: %d, %s; they got: %d, %d, %d\n", status, soon(from), answer(fds[0]), answer(fds[1]), answer(fds[2]));
  drop(fds, 4);
}
/* A WebSocket is a connection too, and is not closed for another one. */
static void sockets(void) {
  int fds[4];
  for (int i = 0; i < 3; i++) {
    fds[i] = open_one();
    say(fds[i], "GET /socket HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n");
    printf("%s%d", i ? ", " : "three WebSockets: ", answer(fds[i]));
  }
  fds[3] = open_one();
  ask(fds[3], "/");
  pause_ms(500);
  printf("; another: %s; they are: %s, %s, %s\n", state(fds[3]), state(fds[0]), state(fds[1]), state(fds[2]));
  close(fds[1]);
  int64_t from = now_ms();
  int status = answer(fds[3]);
  printf("once one ended: %d, %s\n", status, soon(from));
  fds[1] = fds[3];
  drop(fds, 3);
}
/* Many clients that connect, ask once or more, wait or not, and leave: none is lost, but
   those closed while idle. */
static void many(void) {
  int ends[2], lost = 0, asked = 0, got[2];
  if (pipe(ends) != 0) exit(1);
  for (int p = 0; p < 8; p++) {
    if (fork()) continue;
    int bad = 0, sent = 0;
    unsigned seed = (unsigned)p * 7919 + 1;
    for (int64_t from = now_ms(); now_ms() - from < 1500;) {
      int fd = open_one(), times = 1 + rand_r(&seed) % 4;
      for (int i = 0; i < times; i++) {
        int status = get(fd, "/");
        /* Closed while idle: the request may be sent again on another connection. */
        if (i > 0 && status <= 0) break;
        sent++;
        bad += status != 200;
        if (rand_r(&seed) % 4 == 0) pause_ms((int)(rand_r(&seed) % 130));
      }
      close(fd);
    }
    got[0] = bad;
    got[1] = sent;
    _exit(write(ends[1], got, sizeof got) != sizeof got);
  }
  for (int p = 0; p < 8; p++)
    if (read(ends[0], got, sizeof got) == sizeof got) {
      lost += got[0];
      asked += got[1];
    }
  for (int p = 0; p < 8; p++) wait(0);
  close(ends[0]);
  close(ends[1]);
  printf("many clients: %s, %d lost\n", asked > 100 ? "hundreds of requests" : "too few requests", lost);
}

int main(void) {
  setvbuf(stdout, 0, _IOFBF, 1 << 16);
  for (int run = 0; run < 2; run++) {
    printf("-- %s --\n", run ? "with vexc --run" : "compiled");
    fflush(stdout);
    pid_t server = fork();
    if (server == 0) {
      if (!run) exit(vex_program_main());
      execlp("vexc", "vexc", "--run", "main.vex", (char *)0);
      _exit(127);
    }
    close(open_one());
    idle_ones();
    silent_ones();
    busy_ones();
    crowd();
    started_ones();
    sockets();
    fflush(stdout);
    many();
    /* Stopped while it is full, and another one waits. */
    int fds[4];
    for (int i = 0; i < 4; i++) ask(fds[i] = open_one(), "/slow");
    pause_ms(100);
    kill(server, SIGTERM);
    int64_t from = now_ms();
    int status;
    printf("stopped while full: %d, %d, %d, %s", answer(fds[0]), answer(fds[1]), answer(fds[2]), answer(fds[3]) <= 0 ? "closed" : "answered");
    waitpid(server, &status, 0);
    printf(", ended by the signal: %s, %s\n", WIFSIGNALED(status) && WTERMSIG(status) == SIGTERM ? "yes" : "no", soon(from));
    for (int i = 0; i < 4; i++) close(fds[i]);
    fflush(stdout);
  }
  return 0;
}
