/* The WebSocket client, given what a correct server never sends. This process is the
   server, answering each connection its own way, with blocking sockets; the client is the
   program of main.vex, compiled, then run again by vexc --run: both must do the same. */
#define _GNU_SOURCE
#define main vex_program_main
#include "main.c"
#undef main
#include <arpa/inet.h>
#include <sys/wait.h>

static void send_all(int fd, const char *s, size_t n) {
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
/* Shows the client's next frame: 0 once it hung up. */
static int show(int fd) {
  unsigned char head[6], data[126];
  if (!read_all(fd, head, 6)) {
    printf("  the client hung up\n");
    return 0;
  }
  int n = head[1] & 127;
  if (!(head[1] & 128) || n > 125 || !read_all(fd, data, (size_t)n)) {
    printf("  a frame that is not masked, too long or cut\n");
    return 0;
  }
  for (int i = 0; i < n; i++) data[i] ^= head[2 + (i & 3)];
  if (head[0] == 0x88 && n >= 2) printf("  the client closes with %d \"%.*s\"\n", data[0] << 8 | data[1], n - 2, data + 2);
  else printf("  the client sends %02x \"%.*s\"\n", head[0], n, data);
  return 1;
}
static void serve(int server, int number) {
  int fd = accept(server, 0, 0);
  char text[2048], key[25] = "", accept[29], out[256];
  size_t len = 0;
  while (len < sizeof text - 1 && !(len >= 4 && memcmp(text + len - 4, "\r\n\r\n", 4) == 0) && read_all(fd, (unsigned char *)text + len, 1)) len++;
  text[len] = 0;
  char *at = strstr(text, "sec-websocket-key: ");
  if (at) {
    memcpy(key, at + 19, 24);
    memset(at + 19, '?', 24);
  }
  printf("%d\n", number);
  if (number == 1) printf("%s", text);
  if (!vex_ws_key_ok(key)) printf("  a bad key\n");
  vex_ws_accept(key, accept);
  int n = snprintf(out, sizeof out, "HTTP/1.1 101 Switching Protocols\r\nUpgrade: WebSocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: %s\r\n", accept);
  if (number == 1) {
    /* A message comes in the same packet as the answer. */
    n += snprintf(out + n, sizeof out - (size_t)n, "\r\n%c%c%s", 0x81, 5, "hello");
    send_all(fd, out, (size_t)n);
    show(fd);
    send_all(fd, "\x89\x02hi", 4);
    show(fd);
    send_all(fd, "\x88\x05\x03\xe8" "bye", 7);
    while (show(fd)) {}
  } else if (number <= 5) {
    static const char *const after[] = { "\x81\x82\1\1\1\1hi", "\x81\x7e\x00\x7e", "\x81\x02\xff\xff", "" };
    send_all(fd, out, (size_t)n);
    send_all(fd, "\r\n", 2);
    if (number < 5) {
      send_all(fd, after[number - 2], number == 2 ? 8 : 4);
      while (show(fd)) {}
    }
  } else if (number == 6) send_all(fd, "HTTP/1.1 403 Forbidden\r\ncontent-length: 0\r\n\r\n", 45);
  else if (number == 7) {
    out[n - 4] ^= 1;
    send_all(fd, out, (size_t)n);
    send_all(fd, "\r\n", 2);
    while (show(fd)) {}
  } else if (number == 8) {
    send_all(fd, out, (size_t)n);
    send_all(fd, "Sec-WebSocket-Extensions: permessage-deflate\r\n\r\n", 48);
    while (show(fd)) {}
  } else if (number == 9) {
    send_all(fd, "HTTP/1.1 101 Switching Protocols\r\n\r\n", 36);
    while (show(fd)) {}
  } else if (number == 10) send_all(fd, "SSH-2.0-OpenSSH_9.9\r\n\r\n", 23);
  else if (number == 11) {
    /* Nothing. */
  } else if (number == 12) send_all(fd, out, (size_t)n);
  else if (number == 13) {
    char line[1026];
    memset(line, 'x', sizeof line);
    memcpy(line, "x: ", 3);
    memcpy(line + 1024, "\r\n", 2);
    send_all(fd, out, (size_t)n);
    for (int i = 0; i < 40; i++)
      if (send(fd, line, sizeof line, MSG_NOSIGNAL) < 0) break;
    /* The client stops reading long before the end. */
    char rest;
    while (read(fd, &rest, 1) > 0) {}
  } else if (number == 15) {
    /* Another answer comes before the one that opens the socket. */
    send_all(fd, "HTTP/1.1 103 Early Hints\r\nlink: a\r\n\r\n", 37);
    send_all(fd, out, (size_t)n);
    send_all(fd, "\r\n\x81\x02hi", 6);
    show(fd);
    send_all(fd, "\x88\x05\x03\xe8" "bye", 7);
    while (show(fd)) {}
  } else if (number == 16) {
    /* Such answers, without end. */
    while (send(fd, "HTTP/1.1 103 Early Hints\r\n\r\n", 28, MSG_NOSIGNAL) > 0) {}
  } else show(fd);
  close(fd);
}

int main(void) {
  int server = socket(AF_INET, SOCK_STREAM, 0), one = 1;
  setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
  struct sockaddr_in a;
  memset(&a, 0, sizeof a);
  a.sin_family = AF_INET;
  a.sin_port = htons(18094);
  a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  if (bind(server, (struct sockaddr *)&a, sizeof a) != 0 || listen(server, 16) != 0) {
    printf("could not listen\n");
    return 1;
  }
  for (int run = 0; run < 2; run++) {
    printf("== %s ==\n", run ? "vexc --run" : "compiled");
    fflush(stdout);
    pid_t client = fork();
    if (client == 0) {
      close(server);
      dup2(open("client.log", O_WRONLY | O_CREAT | O_TRUNC, 0644), 1);
      setenv("VEX_LEAKS", "client.leaks", 1);
      if (!run) exit(vex_program_main());
      execlp("vexc", "vexc", "--run", "main.vex", (char *)0);
      _exit(127);
    }
    for (int i = 1; i <= 16; i++) serve(server, i);
    int status;
    waitpid(client, &status, 0);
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
  close(server);
  return 0;
}
