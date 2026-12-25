/* The HTTP client, given what a server in Vex never sends. This process is the server,
   answering each connection its own way, with blocking sockets; the client is the program
   of main.vex, compiled, then run again by vexc --run: both must do the same. */
#define _GNU_SOURCE
#define main vex_program_main
#include "main.c"
#undef main
#include <arpa/inet.h>
#include <sys/wait.h>

#define LARGE 24000000
static unsigned char *large;

static int send_all(int fd, const void *s, size_t n) {
  for (size_t at = 0; at < n;) {
    ssize_t k = send(fd, (const char *)s + at, n - at, MSG_NOSIGNAL);
    if (k <= 0) return 0;
    at += (size_t)k;
  }
  return 1;
}
static int say(int fd, const char *s) { return send_all(fd, s, strlen(s)); }
/* The same, a byte in each packet. */
static void spell(int fd, const char *s) {
  for (; *s; s++) {
    send_all(fd, s, 1);
    usleep(200);
  }
}
static int listen_on(int family, int port, int backlog) {
  int fd = socket(family, SOCK_STREAM, 0), one = 1, r;
  setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
  if (family == AF_INET) {
    struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons((uint16_t)port), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    r = bind(fd, (struct sockaddr *)&a, sizeof a);
  } else {
    struct sockaddr_in6 a = { .sin6_family = AF_INET6, .sin6_port = htons((uint16_t)port), .sin6_addr = in6addr_loopback };
    r = bind(fd, (struct sockaddr *)&a, sizeof a);
  }
  if (r != 0 || listen(fd, backlog) != 0) {
    printf("could not listen\n");
    exit(1);
  }
  return fd;
}
/* An address that does not answer: its queue, of one connection, is full. */
static int listen_silent(int family, int port, int *full) {
  int fd = listen_on(family, port, 0);
  struct sockaddr_storage a;
  socklen_t n = sizeof a;
  getsockname(fd, (struct sockaddr *)&a, &n);
  *full = socket(family, SOCK_STREAM, 0);
  if (connect(*full, (struct sockaddr *)&a, n) != 0) printf("could not fill a queue\n");
  return fd;
}
/* The request: its head, then as much of its body as came with it. */
static size_t read_request(int fd, char *in, size_t size, size_t *head) {
  size_t len = 0;
  for (*head = 0; !*head;) {
    ssize_t n = read(fd, in + len, size - 1 - len);
    if (n <= 0) return len;
    len += (size_t)n;
    in[len] = 0;
    char *end = strstr(in, "\r\n\r\n");
    if (end) *head = (size_t)(end - in) + 4;
  }
  return len;
}
#define OK "HTTP/1.1 200 OK\r\n"
#define HELLO "content-length: 5\r\n\r\nhello"
#define CHUNKED OK "Transfer-Encoding: Chunked\r\n\r\n"
static const char *const answers[] = {
  0,
  "HTTP/1.1 103 Early Hints\r\nlink: a\r\n\r\n" OK HELLO,
  0,                                                  /* 2: interim answers, a byte at a time */
  0,                                                  /* 3: interim answers without end */
  "HTTP/1.1 101 Switching Protocols\r\nupgrade: x\r\n\r\n" OK HELLO,
  "HTTP/1.1 299 Fine\r\n" HELLO,
  "HTTP/1.1 306 Unused\r\n" HELLO,
  "HTTP/1.1 499 No\r\n" HELLO,
  "HTTP/1.1 599\r\n" HELLO,
  "HTTP/1.1 600 Six\r\n" HELLO,
  "HTTP/1.1 099 Zero\r\n" HELLO,
  0,                                                  /* 11: a chunked body, a byte at a time */
  CHUNKED "z\r\nhello\r\n0\r\n\r\n",
  CHUNKED "5\r\nhelloXX0\r\n\r\n",
  CHUNKED "5\r\nhel",
  CHUNKED "fffffffffffffffff\r\nhello",
  CHUNKED "\r\n\r\n",
  OK "content-length: 10\r\n\r\nhello",
  OK "content-length: 9000000000000000\r\n\r\nhello",
  OK "content-length: 5x\r\n\r\nhello",
  OK "content-length: 0\r\n\r\nhello",
  OK "x: y\r\n\r\nuntil the end",
  0,                                                  /* 22: 66 KB of headers */
  0,                                                  /* 23: 256 headers */
  0,                                                  /* 24: 257 headers */
  "",
  OK "content-le",
  "HTTP/1.1 100 Continue\r\n\r\n",
  "SSH-2.0-OpenSSH_9.9\r\n\r\n",
  "HTTP/1.1 205 Reset Content\r\ncontent-length: 0\r\n\r\n",
  /* From here, the client accepts 5 bytes. */
  OK HELLO,
  OK "content-length: 6\r\n\r\n",
  CHUNKED "3\r\nhel\r\n2\r\nlo\r\n0\r\n\r\n",
  CHUNKED "3\r\nhel\r\n3\r\n",
  CHUNKED "ffffffffffffffffffff\r\n",
  OK "\r\nhello",
  OK "\r\nhello!",
  "HTTP/1.1 204 No Content\r\ncontent-length: 1000\r\n\r\n",
  "HTTP/1.1 304 Not Modified\r\ncontent-length: 1000\r\n\r\n",
  OK "content-length: 99999999999999999999999999\r\n\r\n",
  /* Then none. */
  CHUNKED "0\r\n\r\n",
};
/* The answers over the limit: the connection stays open, and nothing more comes, so the
   client must refuse the body with what it has, then close. */
static int too_large(int number) { return number == 31 || number == 33 || number == 34 || number == 36 || number == 39; }
static void wait_for_close(int fd, int number) {
  char rest;
  if (poll(&(struct pollfd){ fd, POLLIN, 0 }, 1, 5000) != 1 || read(fd, &rest, 1) > 0) printf("%d is not closed\n", number);
}
/* Answers one connection. None comes when the client did not do what it should. */
static void serve(int server) {
  static char in[1 << 16];
  static int missing;
  if (missing || poll(&(struct pollfd){ server, POLLIN, 0 }, 1, 25000) != 1) {
    missing = 1;
    return;
  }
  int fd = accept(server, 0, 0), one = 1;
  setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
  size_t head, len = read_request(fd, in, sizeof in, &head);
  const char *path = strchr(in, '/') + 1;
  int number = atoi(path);
  if (strncmp(in, "POST /back ", 11) == 0) {
    /* The body sent back is the one given. */
    size_t at = 0, same = 1;
    char *cl = strstr(in, "content-length: ");
    size_t length = cl ? (size_t)atoll(cl + 16) : 0;
    for (size_t n = len - head; at < length; n = 0) {
      char *from = in + head;
      if (!n) {
        from = in;
        ssize_t k = read(fd, in, sizeof in);
        if (k <= 0) break;
        n = (size_t)k;
      }
      if (at + n > LARGE || memcmp(from, large + at, n) != 0) same = 0;
      at += n;
    }
    say(fd, OK);
    say(fd, same && at == LARGE ? "content-length: 4\r\n\r\nsame" : "content-length: 9\r\n\r\nnot equal");
  } else if (strncmp(path, "chunked ", 8) == 0) {
    /* Chunks of many sizes, a few bytes or more than the client reads at once. */
    say(fd, CHUNKED);
    size_t at = 0, k = 1;
    while (at < LARGE) {
      char line[32];
      if (k > LARGE - at) k = LARGE - at;
      send_all(fd, line, (size_t)snprintf(line, sizeof line, "%zx\r\n", k));
      send_all(fd, large + at, k);
      send_all(fd, "\r\n", 2);
      at += k;
      k = k > 400000 ? 1 + at % 7 : k * 3 + at % 5;
    }
    say(fd, "0\r\nmore: headers\r\n\r\n");
  } else if (strncmp(path, "sized ", 6) == 0) {
    char line[64];
    say(fd, OK);
    send_all(fd, line, (size_t)snprintf(line, sizeof line, "content-length: %d\r\n\r\n", LARGE));
    send_all(fd, large, LARGE);
  } else if (strncmp(path, "endless ", 8) == 0) {
    /* The line before a chunk, without end: the body stays empty. */
    static char line[1 << 20];
    memset(line, 'x', sizeof line);
    say(fd, CHUNKED "5;");
    while (send_all(fd, line, sizeof line)) {}
  } else if (strncmp(path, "growing ", 8) == 0) {
    say(fd, OK "\r\n");
    while (send_all(fd, large, 1 << 20)) {}
  } else if (strncmp(path, "head ", 5) == 0) say(fd, OK "content-length: 1000\r\n\r\n");
  else if (*path == ' ') say(fd, OK HELLO);
  else if (number == 2) spell(fd, "HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 102 Processing\r\n\r\nHTTP/1.1 103 Early Hints\r\nlink: b\r\n\r\nHTTP/1.1 204 No Content\r\n\r\n");
  else if (number == 3) {
    while (say(fd, "HTTP/1.1 103 Early Hints\r\n\r\n")) {}
  } else if (number == 11) spell(fd, "HTTP/1.1 200 OK\r\ntransfer-encoding: chunked\r\n\r\n5;a=b\r\nhello\r\n00A \r\n, 01234567\r\n0;last\r\nx: y\r\n\r\n");
  else if (number == 22) {
    char line[1026];
    memset(line, 'x', sizeof line);
    memcpy(line, "x: ", 3);
    memcpy(line + 1024, "\r\n", 2);
    say(fd, OK);
    for (int i = 0; i < 66 && send_all(fd, line, sizeof line); i++) {}
    say(fd, "\r\n");
  } else if (number == 23 || number == 24) {
    say(fd, OK "connection: close\r\n");
    for (int i = 0; i < number + 231; i++) {
      char line[32];
      send_all(fd, line, (size_t)snprintf(line, sizeof line, "x-%d: y\r\n", i));
    }
    say(fd, HELLO);
  } else {
    say(fd, answers[number]);
    if (too_large(number)) wait_for_close(fd, number);
  }
  close(fd);
}

int main(void) {
  large = malloc(LARGE);
  uint32_t x = 1;
  for (int i = 0; i < LARGE; i++) large[i] = (unsigned char)((x = x * 1664525 + 1013904223) >> 24);
  int server = listen_on(AF_INET, 18096, 16);
  int second = listen_on(AF_INET, 18097, 16);
  int silent[4], full[4];
  silent[0] = listen_silent(AF_INET6, 18097, &full[0]);
  silent[1] = listen_silent(AF_INET6, 18100, &full[1]);
  silent[2] = listen_silent(AF_INET, 18100, &full[2]);
  for (int run = 0; run < 2; run++) {
    printf("== %s ==\n", run ? "vexc --run" : "compiled");
    fflush(stdout);
    silent[3] = listen_silent(AF_INET6, 18101, &full[3]);
    pid_t client = fork();
    if (client == 0) {
      close(server);
      dup2(open("client.log", O_WRONLY | O_CREAT | O_TRUNC, 0644), 1);
      setenv("VEX_LEAKS", "client.leaks", 1);
      if (!run) exit(vex_program_main());
      execlp("vexc", "vexc", "--run", "main.vex", (char *)0);
      _exit(127);
    }
    struct timespec from, to;
    clock_gettime(CLOCK_MONOTONIC, &from);
    /* 29 answers, 14 with a small limit, two large ones, each given back, three without end,
       and one by name. */
    for (int i = 0; i < 29 + 14 + 4 + 3 + 1; i++) serve(server);
    serve(second);
    /* The client gives the last silent address up at first, then goes on waiting for it. */
    usleep(700000);
    fcntl(silent[3], F_SETFL, O_NONBLOCK);
    close(accept(silent[3], 0, 0));
    serve(silent[3]);
    int status;
    waitpid(client, &status, 0);
    clock_gettime(CLOCK_MONOTONIC, &to);
    close(silent[3]);
    close(full[3]);
    long long took = (to.tv_sec - from.tv_sec) * 1000LL + (to.tv_nsec - from.tv_nsec) / 1000000;
    if (took > 15000) printf("it took %lld ms\n", took);
    printf("-- what the client says, exit %d --\n", WIFEXITED(status) ? WEXITSTATUS(status) : -1);
    FILE *f = fopen("client.log", "r");
    for (int c; f && (c = fgetc(f)) != EOF;) putchar(c);
    if (f) fclose(f);
    long long left = -1;
    f = run ? 0 : fopen("client.leaks", "r");
    if (f && fscanf(f, "%lld", &left) != 1) left = -1;
    if (f) fclose(f);
    if (!run) printf("the client left %lld values alive\n", left);
  }
  return 0;
}
