/* The HTTP server, given what a client sends to keep it busy: a body in tiny chunks, many
   requests after a body, a head a byte at a time, and what surrounds the chunks, or comes
   between requests, without end. Each must take a time in proportion to what is sent, and
   the other clients are answered meanwhile. This process is the client; the server is the
   program of main.vex, compiled, then run again by vexc --run: both must do the same. */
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
static int connect_server(void) {
  for (int tries = 0; tries < 500; tries++) {
    int fd = socket(AF_INET, SOCK_STREAM, 0), one = 1;
    struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons(18126), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    if (connect(fd, (struct sockaddr *)&a, sizeof a) == 0) {
      struct timeval t = { 15, 0 };
      setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &t, sizeof t);
      setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
      return fd;
    }
    close(fd);
    usleep(10000);
  }
  printf("could not connect\n");
  exit(1);
}

/* What is sent, made first. */
typedef struct { char *data; size_t len, cap; } Text;
static void add(Text *t, const void *s, size_t n) {
  if (t->len + n > t->cap) t->data = realloc(t->data, t->cap = 2 * (t->len + n));
  if (!t->data) exit(1);
  memcpy(t->data + t->len, s, n);
  t->len += n;
}
static void say(Text *t, const char *s) { add(t, s, strlen(s)); }
static void fill(Text *t, char c, size_t n) {
  while (n--) add(t, &c, 1);
}
static void chunk(Text *t, const char *s, size_t n, const char *extension) {
  char size[32];
  snprintf(size, sizeof size, "%zx", n);
  say(t, size);
  say(t, extension);
  say(t, "\r\n");
  add(t, s, n);
  say(t, "\r\n");
}
#define CHUNKED "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n"
#define GET "GET / HTTP/1.1\r\nHost: x\r\n\r\n"

/* Sends it all, at most `most` bytes at once, while reading what is answered until want
   bytes came, or the server closed, or 15 s passed: the time it took. */
static Text got;
static int64_t talk(int fd, const Text *out, size_t most, size_t want) {
  int64_t from = now_ms();
  got.len = 0;
  for (size_t at = 0; got.len < want && now_ms() - from < 15000;) {
    struct pollfd p = { fd, (short)(POLLIN | (at < out->len ? POLLOUT : 0)), 0 };
    poll(&p, 1, 1000);
    if (p.revents & POLLOUT) {
      size_t n = out->len - at;
      ssize_t k = send(fd, out->data + at, n < most ? n : most, MSG_NOSIGNAL | MSG_DONTWAIT);
      if (k > 0) at += (size_t)k;
    }
    if (p.revents & (POLLIN | POLLHUP | POLLERR)) {
      static char in[1 << 16];
      ssize_t k = recv(fd, in, sizeof in, MSG_DONTWAIT);
      if (k > 0) add(&got, in, (size_t)k);
      else if (k == 0 || (errno != EAGAIN && errno != EINTR)) break;
    }
  }
  return now_ms() - from;
}
/* The status of the answer at *at, its body compared with this one; *at is then after it. */
static int answer(size_t *at, const char *body, size_t n, int *same) {
  add(&got, "", 1);
  got.len--;
  char *head = got.data + *at, *end = *at < got.len ? strstr(head, "\r\n\r\n") : 0;
  if (!end) return 0;
  char *cl = memmem(head, (size_t)(end - head), "content-length: ", 16);
  size_t length = cl ? strtoul(cl + 16, 0, 10) : 0, left = got.len - (size_t)(end + 4 - got.data);
  *same = length == n && left >= n && (n == 0 || memcmp(end + 4, body, n) == 0);
  *at = (size_t)(end + 4 - got.data) + (length < left ? length : left);
  return atoi(head + 9);
}
static size_t answer_size(size_t n) {
  char length[32];
  return strlen("HTTP/1.1 200 OK\r\ncontent-type: text/plain\r\ncontent-length: \r\ndate: Thu, 01 Jan 1970 00:00:00 GMT\r\n\r\n") + (size_t)snprintf(length, sizeof length, "%zu", n) + n;
}
/* Tens of milliseconds are enough, so a slow machine passes; work that grows too fast does not. */
static const char *quick(int64_t ms) { return ms < 5000 ? "in time" : "too late"; }

static uint64_t state = 88172645463325252u;
static uint64_t next(void) {
  state ^= state << 13;
  state ^= state >> 7;
  return state ^= state << 17;
}
#define TINY 1000000
#define BODY (2900000 + TINY)
static char body[BODY];

/* A chunk of 2.9 MB, then a million of one byte. */
static void tiny_chunks(void) {
  Text out = { 0 };
  size_t at = 0, large = BODY - TINY;
  int same = 0;
  say(&out, CHUNKED);
  chunk(&out, body, large, "");
  for (size_t i = large; i < BODY; i++) chunk(&out, body + i, 1, "");
  say(&out, "0\r\n\r\n");
  int fd = connect_server();
  int64_t took = talk(fd, &out, SIZE_MAX, answer_size(BODY));
  int status = answer(&at, body, BODY, &same);
  printf("tiny chunks: %d, %s, %s\n", status, same ? "the same body" : "another body", quick(took));
  close(fd);
  free(out.data);
}
/* Requests sent at once, after one with a large body, while their answers are read. */
static void many_after(void) {
  Text out = { 0 };
  size_t at = 0;
  int same = 0, right = 0;
  say(&out, "POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 3900000\r\n\r\n");
  add(&out, body, BODY);
  for (int i = 0; i < 20000; i++) say(&out, GET);
  int fd = connect_server();
  int64_t took = talk(fd, &out, SIZE_MAX, answer_size(BODY) + 20000 * answer_size(0));
  int first = answer(&at, body, BODY, &same) == 200 && same;
  while (answer(&at, "", 0, &same) == 200 && same) right++;
  printf("many requests after a body: %s, then %d, %s\n", first ? "200" : "no", right, quick(took));
  close(fd);
  free(out.data);
}
/* The largest head there may be, a byte in each packet. */
static void spelled_head(void) {
  Text out = { 0 };
  size_t at = 0;
  int same = 0;
  say(&out, "GET / HTTP/1.1\r\nHost: x\r\nX: ");
  fill(&out, 'a', 16384 - out.len - 4);
  say(&out, "\r\n\r\n");
  int fd = connect_server();
  int64_t took = talk(fd, &out, 1, answer_size(0));
  printf("a head a byte at a time: %d, %s\n", answer(&at, "", 0, &same), quick(took));
  close(fd);
  free(out.data);
}
/* Bodies cut in chunks at random, with extensions and trailers, sent in pieces cut at
   random too, each one followed by the next request. */
static void random_chunks(void) {
  Text out = { 0 }, sent = { 0 };
  size_t sizes[60], want = 0, at = 0;
  for (int i = 0; i < 60; i++) {
    size_t n = sizes[i] = next() % (i % 3 ? 200 : 100000), from = sent.len;
    for (size_t k = 0; k < n; k++) {
      char c = "0123456789abcdef\r\n;: "[next() % 21];
      add(&sent, &c, 1);
    }
    say(&out, CHUNKED);
    for (size_t k = 0; k < n;) {
      size_t piece = 1 + next() % (next() % 2 ? 9 : 30000);
      if (piece > n - k) piece = n - k;
      static const char *const extensions[] = { "", "", "", ";a", " ", ";a=\"b\" ; c", "\t" };
      chunk(&out, sent.data + from + k, piece, extensions[next() % 7]);
      k += piece;
    }
    say(&out, next() % 2 ? "0\r\n" : "000;last\r\n");
    if (next() % 2) say(&out, "One: 1\r\nTwo: 2\r\n");
    say(&out, "\r\n");
    want += answer_size(n);
  }
  int fd = connect_server(), right = 0, same = 0;
  for (size_t done = 0; done < out.len;) {
    size_t n = 1 + next() % 40000;
    if (n > out.len - done) n = out.len - done;
    Text piece = { out.data + done, n, n };
    /* Only the last one waits for the answers, all of them. */
    if (done + n < out.len) {
      for (size_t k = 0; k < n;) {
        ssize_t w = send(fd, piece.data + k, n - k, MSG_NOSIGNAL);
        if (w <= 0) exit(1);
        k += (size_t)w;
      }
      if (next() % 4 == 0) usleep(300);
    } else talk(fd, &piece, SIZE_MAX, want);
    done += n;
  }
  for (size_t from = 0, i = 0; i < 60; from += sizes[i++])
    right += answer(&at, sent.data + from, sizes[i], &same) == 200 && same;
  printf("bodies cut at random: %d right of 60\n", right);
  close(fd);
  free(out.data);
  free(sent.data);
}
/* What surrounds the chunks: how it may be written, and how much of it there may be. */
static void around(const char *what, const Text *out) {
  size_t at = 0;
  int same = 0, fd = connect_server();
  talk(fd, out, SIZE_MAX, SIZE_MAX);
  int status = answer(&at, "hello", 5, &same);
  printf("%s: %d%s\n", what, status, status != 200 ? "" : same ? ", hello" : ", another body");
  close(fd);
}
static void surrounds(void) {
#define REST "\r\nhello\r\n0\r\n\r\nGET / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"
#define LAST "\r\n\r\nGET / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"
  static const char *const texts[][2] = {
    { "a chunk", "5" REST },
    { "zeros before a size", "0005" REST },
    { "an extension", "5;a=b" REST },
    { "a space after a size", "5 " REST },
    { "a letter after a size", "5z" REST },
    { "no size", ";a" REST },
    { "a size larger than any number", "10000000000000005" REST },
    { "a line feed alone after a size", "5\nhello\r\n0\r\n\r\n" },
    { "a line feed alone in an extension", "5;a\nb" REST },
    { "a return alone in an extension", "5;a\rb" REST },
    { "a chunk longer than it says", "5\r\nhello!\r\n0\r\n\r\n" },
    { "a trailer", "5\r\nhello\r\n0\r\nA: b" LAST },
    { "a line feed alone in a trailer", "5\r\nhello\r\n0\r\nA: b\nC: d" LAST },
    { "a return alone in a trailer", "5\r\nhello\r\n0\r\nA: b\rC: d" LAST },
    { "a line feed alone after the trailers", "5\r\nhello\r\n0\r\n\n" LAST },
  };
  for (size_t i = 0; i < sizeof texts / sizeof *texts; i++) {
    Text out = { 0 };
    say(&out, CHUNKED);
    say(&out, texts[i][1]);
    around(texts[i][0], &out);
    free(out.data);
  }
  /* 16 KB more than the body, 5 bytes, which come after the zeros, and one more. */
  static const char *const names[] = { "long extensions", "long trailers", "many zeros" };
  for (int kind = 0; kind < 3; kind++)
    for (int over = 0; over < 2; over++) {
      Text out = { 0 };
      char what[64];
      size_t n = 16384 + (kind == 2 ? 0 : 5) + (size_t)over;
      say(&out, CHUNKED);
      if (kind == 2) fill(&out, '0', n);
      say(&out, "5\r\nhello\r\n0");
      if (kind == 0) say(&out, ";"), fill(&out, 'a', n - 1 - 2);
      say(&out, "\r\n");
      /* A trailer's line counts with its end, and so does the last line. */
      if (kind == 1) say(&out, "A:"), fill(&out, 'a', n - 2 - 2 - 2), say(&out, "\r\n");
      say(&out, "\r\nGET / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n");
      snprintf(what, sizeof what, "%s%s", names[kind], over ? ", one byte too many" : "");
      around(what, &out);
      free(out.data);
    }
}
/* A process of its own sends this again and again, for 12 s at most: how long until the
   server stops reading it, header_timeout being 3 s. */
static pid_t flood(const char *start, const char *again, int out) {
  pid_t pid = fork();
  if (pid) return pid;
  Text t = { 0 };
  while (t.len < 60000) say(&t, again);
  int fd = connect_server();
  int64_t from = now_ms();
  if (send(fd, start, strlen(start), MSG_NOSIGNAL) < 0) exit(1);
  while (now_ms() - from < 12000 && send(fd, t.data, t.len, MSG_NOSIGNAL) > 0) {}
  int64_t took = now_ms() - from;
  _exit(write(out, &took, sizeof took) != sizeof took);
}
static void floods(int in) {
  int64_t took;
  int stopped = 0;
  for (int i = 0; i < 2; i++) stopped += read(in, &took, sizeof took) == sizeof took && took < 10000;
  while (waitpid(-1, 0, WNOHANG) > 0) {}
  printf("lines without end: %d of 2 stopped\n", stopped);
}

int main(void) {
  setvbuf(stdout, 0, _IOFBF, 1 << 16);
  for (size_t i = 0; i < BODY; i++) body[i] = "0123456789abcdef\r\n"[next() % 18];
  for (int run = 0; run < 2; run++) {
    printf("-- %s --\n", run ? "with vexc --run" : "compiled");
    fflush(stdout);
    pid_t server = fork();
    if (server == 0) {
      if (!run) exit(vex_program_main());
      execlp("vexc", "vexc", "--run", "main.vex", (char *)0);
      _exit(127);
    }
    int ends[2];
    if (pipe(ends) != 0) return 1;
    /* Meanwhile, two clients send empty lines before a request, and bytes that nothing
       reads after a request refused. */
    flood("\r\n", "\r\n\r\n\r\n\r\n", ends[1]);
    flood("GET\r\n\r\n", "nothing reads this", ends[1]);
    tiny_chunks();
    many_after();
    spelled_head();
    random_chunks();
    surrounds();
    floods(ends[0]);
    close(ends[0]);
    close(ends[1]);
    kill(server, SIGTERM);
    int status;
    waitpid(server, &status, 0);
    printf("the server ended by the signal: %s\n", WIFSIGNALED(status) && WTERMSIG(status) == SIGTERM ? "yes" : "no");
    fflush(stdout);
  }
  return 0;
}
