/* The HTTP server, given what the client in Vex never sends: several requests on one
   connection, a chunked body, Expect: 100-continue, and requests the server answers itself.
   A child process is the client, with blocking sockets; the program of main.vex is the
   server, serving until a signal, which the child sends once it is done. */
#define _GNU_SOURCE
#define main vex_program_main
#include "main.c"
#undef main
#include <arpa/inet.h>
#include <sys/wait.h>

static int connect_server(void) {
  for (int tries = 0; tries < 200; tries++) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in a;
    memset(&a, 0, sizeof a);
    a.sin_family = AF_INET;
    a.sin_port = htons(18081);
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
static void send_text(int fd, const char *s) {
  size_t n = strlen(s);
  if (write(fd, s, n) != (ssize_t)n) printf("write failed\n");
}
/* Reads one response: its status line, and its body as its content-length says. Prints
   them, with whether it said connection: close, and gives 0 at the end of the stream. */
static char pending[1 << 16];
static size_t pending_len = 0;
static int read_more(int fd) {
  ssize_t n = read(fd, pending + pending_len, sizeof pending - pending_len);
  if (n <= 0) return 0;
  pending_len += (size_t)n;
  return 1;
}
static int response(int fd, const char *what) {
  char *end;
  while (!(end = memmem(pending, pending_len, "\r\n\r\n", 4)))
    if (!read_more(fd)) {
      printf("%s: %s\n", what, pending_len ? "cut" : "closed, nothing more");
      pending_len = 0;
      return 0;
    }
  size_t head = (size_t)(end - pending) + 4;
  char line[256];
  size_t ln = (size_t)((char *)memchr(pending, '\r', head) - pending);
  memcpy(line, pending, ln);
  line[ln] = '\0';
  pending[head - 1] = '\0';
  long length = 0;
  char *cl = strstr(pending, "content-length: ");
  if (cl) length = strtol(cl + 16, 0, 10);
  int closing = strstr(pending, "connection: close") != 0;
  int head_only = strstr(what, "HEAD") != 0 || strstr(line, " 100 ") != 0;
  size_t body = head_only ? 0 : (size_t)length;
  while (pending_len < head + body)
    if (!read_more(fd)) break;
  printf("%s: %s, body \"%.*s\"%s%s\n", what, line, (int)body, pending + head, cl ? "" : ", no length", closing ? ", closing" : "");
  memmove(pending, pending + head + body, pending_len - head - body);
  pending_len -= head + body;
  return 1;
}
static void closed(int fd, const char *what) {
  if (read_more(fd)) printf("%s: more came\n", what);
  else printf("%s: the server closed the connection\n", what);
  close(fd);
  pending_len = 0;
}

static void client(void) {
  int fd = connect_server();
  /* Two requests one after the other on the same connection, then two sent at once. */
  send_text(fd, "GET /one HTTP/1.1\r\nHost: x\r\n\r\n");
  response(fd, "keep-alive 1");
  send_text(fd, "GET /two?a=1 HTTP/1.1\r\nHost: x\r\n\r\n");
  response(fd, "keep-alive 2");
  send_text(fd, "GET /three HTTP/1.1\r\nHost: x\r\n\r\nGET /four HTTP/1.1\r\nHost: x\r\n\r\n");
  response(fd, "pipelined 1");
  response(fd, "pipelined 2");
  /* A chunked body, with an extension and a trailer. */
  send_text(fd, "POST /echo HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n3;x=y\r\npin\r\n1\r\ng\r\n0\r\nT: v\r\n\r\n");
  response(fd, "chunked");
  /* Asking before sending the body. */
  send_text(fd, "POST /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 4\r\nExpect: 100-continue\r\n\r\n");
  response(fd, "expect");
  send_text(fd, "pong");
  response(fd, "expect, then");
  send_text(fd, "HEAD /head HTTP/1.1\r\nHost: x\r\n\r\n");
  response(fd, "HEAD");
  /* Asking to close after this one. */
  send_text(fd, "GET /last HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n");
  response(fd, "close");
  closed(fd, "close");
  /* HTTP/1.0 closes after each one. */
  fd = connect_server();
  send_text(fd, "GET /old HTTP/1.0\r\n\r\n");
  response(fd, "1.0");
  closed(fd, "1.0");
  /* What the server answers itself, then it closes the connection. */
  static const char *refused[][2] = {
    { "no host", "GET / HTTP/1.1\r\n\r\n" },
    { "bad line", "GET  / HTTP/1.1\r\nHost: x\r\n\r\n" },
    { "bad path", "GET /%zz HTTP/1.1\r\nHost: x\r\n\r\n" },
    { "not a header", "GET / HTTP/1.1\r\nHost: x\r\nno colon\r\n\r\n" },
    { "two lengths", "POST /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 1\r\nTransfer-Encoding: chunked\r\n\r\n" },
    { "unknown method", "BREW /pot HTTP/1.1\r\nHost: x\r\n\r\n" },
    { "gzip", "POST /echo HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: gzip\r\n\r\n" },
    { "version 2", "GET / HTTP/2.0\r\nHost: x\r\n\r\n" },
    { "body too large", "POST /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 17\r\n\r\n" },
    { "chunks too large", "POST /echo HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n10\r\n0123456789abcdef\r\n1\r\nx\r\n0\r\n\r\n" },
  };
  for (size_t i = 0; i < sizeof refused / sizeof *refused; i++) {
    fd = connect_server();
    send_text(fd, refused[i][1]);
    response(fd, refused[i][0]);
    closed(fd, refused[i][0]);
  }
  /* A head over 16 KB. */
  fd = connect_server();
  char big[20000];
  strcpy(big, "GET / HTTP/1.1\r\nHost: x\r\nX: ");
  memset(big + strlen(big), 'a', 17000);
  big[29 + 17000] = '\0';
  send_text(fd, big);
  response(fd, "head too large");
  closed(fd, "head too large");
  /* Half a head, then nothing: 408 after header_timeout. */
  fd = connect_server();
  send_text(fd, "GET / HTTP/1.1\r\nHo");
  response(fd, "slow head");
  closed(fd, "slow head");
  /* Nothing at all: closed after header_timeout, without an answer. */
  fd = connect_server();
  response(fd, "silent");
  close(fd);
  /* A request in flight when the signal comes is freed with the rest. */
  fd = connect_server();
  send_text(fd, "POST /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 10\r\n\r\nhalf");
  usleep(50000);
  fflush(stdout);
  kill(getppid(), SIGTERM);
  usleep(200000);
}

int main(void) {
  setvbuf(stdout, 0, _IOFBF, 1 << 16);
  pid_t pid = fork();
  if (pid == 0) {
    client();
    fflush(stdout);
    _exit(0);
  }
  /* The server: stopped by the child's signal, it ends by that signal. */
  int code = vex_program_main();
  printf("the server ended by itself: %d\n", code);
  return code;
}
