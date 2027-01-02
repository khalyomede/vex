/* The server that the TLS tests ask, with the certificates it makes: one port for each case,
   and each connection its own way, in a process of its own, with blocking sockets. Run in an
   empty folder, it writes there the certificates that the clients trust, then the file cases,
   once it listens: a line for each case, which both clients read.

     <name> <port> <the host asked for> <the file trusted> <the limit, in ms> <bytes sent>

   The clients are compiled.c, on the C runtime, and run.ml, on the tasks of vexc --run. Both
   must say the same: see tls in tests/run.sh.

   The cases with a port of their own are not in that file: https.vex asks them, a program
   whose own server, a plain one, is behind those that pass on what they are told. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <netinet/tcp.h>
#include <openssl/err.h>
#include <openssl/pem.h>
#include <openssl/ssl.h>
#include <openssl/x509v3.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

#define DAY 86400
/* The answer has two bytes for each one asked: what a client gets is not what it sent. */
typedef struct {
  const char *name, *host, *trusted;
  int limit, size;
  const char *hosts;           /* those of the certificate, or 0 for its name only */
  const char *common_name;
  int from, until;             /* its dates, in days from today */
  int own;                     /* it is signed by itself, and not by the authority */
  int newest, oldest;          /* the versions spoken, or 0 for the usual ones */
  int asks;                    /* the client must have a certificate too */
  int trickle;                 /* a byte in each packet */
  int plain_first;             /* a byte each way before TLS, like a database; 2: and more with it */
  int cut;                     /* the end is not said */
  void (*instead)(int fd);     /* what is done instead of TLS */
  int port;                    /* its own, or 0 for the next one */
  int passes;                  /* the port of the plain server it is in front of */
  int pause;                   /* for how long, in ms, it stops reading once it passed 100 KB on */
  const char *answer;          /* what it says to a request, whatever it is */
} Case;

static void ends_at_once(int fd) { (void)fd; }
/* Waits for the client to leave, so it always leaves first. */
static void says_nothing(int fd) {
  char in[4096];
  while (read(fd, in, sizeof in) > 0) {}
}
static void says(int fd, const void *text, size_t length) {
  char in[4096];
  if (read(fd, in, sizeof in) > 0) send(fd, text, length, MSG_NOSIGNAL);
  shutdown(fd, SHUT_WR);
  says_nothing(fd);
}
static void speaks_http(int fd) {
  static const char text[] = "HTTP/1.1 400 Bad Request\r\ncontent-length: 0\r\n\r\n";
  says(fd, text, sizeof text - 1);
}
/* A server that takes TLS 1.1 although nobody offered it: the start of its answer. */
static void takes_an_old_version(int fd) {
  unsigned char hello[47] = { 22, 3, 2, 0, 42, 2, 0, 0, 38, 3, 2 };
  memset(hello + 11, 7, 32);
  hello[44] = 0xc0;
  hello[45] = 0x09;
  says(fd, hello, sizeof hello);
}
static void stops_in_the_middle(int fd) {
  static const unsigned char start[] = { 22, 3, 3, 0, 122, 2, 0, 0, 118, 3, 3 };
  says(fd, start, sizeof start);
}
static void speaks_first(int fd) {
  send(fd, "220 ready\r\n", 11, MSG_NOSIGNAL);
  says_nothing(fd);
}

#ifdef __clang__ /* a case changes some of what GOOD says, on purpose */
#pragma clang diagnostic ignored "-Winitializer-overrides"
#endif
#define GOOD .hosts = "DNS:db.example.com,DNS:localhost", .common_name = "db.example.com", .from = -1, .until = 30
static const Case cases[] = {
  { "silent", "db.example.com", "authority.pem", 500, 4, .instead = says_nothing },
  { "good", "db.example.com", "authority.pem", 20000, 4, GOOD },
  { "good, by its other name", "localhost", "authority.pem", 20000, 4, GOOD },
  { "good, with a dot at the end", "db.example.com.", "authority.pem", 20000, 4, GOOD },
  { "good, in capitals", "DB.Example.COM", "authority.pem", 20000, 4, GOOD },
  { "TLS 1.2 only", "db.example.com", "authority.pem", 20000, 4, GOOD, .newest = TLS1_2_VERSION },
  { "a byte in each packet", "db.example.com", "authority.pem", 20000, 100, GOOD, .trickle = 1 },
  { "3 MB each way", "db.example.com", "authority.pem", 20000, 3000000, GOOD },
  { "plain text, then TLS", "db.example.com", "authority.pem", 20000, 4, GOOD, .plain_first = 1 },
  { "by its address", "127.0.0.1", "authority.pem", 20000, 4, GOOD, .hosts = "IP:127.0.0.1" },
  { "a certificate for any name of a domain", "db.example.com", "authority.pem", 20000, 4, GOOD, .hosts = "DNS:*.example.com" },
  { "its own certificate, trusted", "db.example.com", "own.pem", 20000, 4, GOOD, .own = 1 },
  { "the one it is signed by is left out", "db.example.com", "leaf.pem", 20000, 4, GOOD },
  { "trusted by the computer", "db.example.com", "computer", 20000, 4, GOOD },
  { "not trusted by the computer", "db.example.com", "computer", 20000, 4, GOOD, .own = 1 },
  { "its own certificate, not trusted", "db.example.com", "authority.pem", 20000, 4, GOOD, .own = 1 },
  { "signed by somebody else", "db.example.com", "own.pem", 20000, 4, GOOD },
  { "out of date", "db.example.com", "authority.pem", 20000, 4, GOOD, .from = -30, .until = -1 },
  { "out of date, but trusted itself", "db.example.com", "old.pem", 20000, 4, GOOD, .from = -30, .until = -1, .own = 1 },
  { "not valid yet", "db.example.com", "authority.pem", 20000, 4, GOOD, .from = 1 },
  { "for another host", "mail.example.com", "authority.pem", 20000, 4, GOOD },
  { "for a name, not for the address", "127.0.0.1", "authority.pem", 20000, 4, GOOD },
  { "for a domain, not for what is under", "a.db.example.com", "authority.pem", 20000, 4, GOOD, .hosts = "DNS:*.example.com" },
  { "without a list of hosts", "db.example.com", "authority.pem", 20000, 4, GOOD, .hosts = 0 },
  { "no name at all", "-", "authority.pem", 20000, 4, GOOD },
  { "TLS 1.1 only", "db.example.com", "authority.pem", 20000, 4, GOOD, .oldest = TLS1_VERSION, .newest = TLS1_1_VERSION },
  { "TLS 1.1, not asked for", "db.example.com", "authority.pem", 20000, 4, .instead = takes_an_old_version },
  { "HTTP instead of TLS", "db.example.com", "authority.pem", 20000, 4, .instead = speaks_http },
  { "something before TLS", "db.example.com", "authority.pem", 20000, 4, .instead = speaks_first },
  { "cut at once", "db.example.com", "authority.pem", 20000, 4, .instead = ends_at_once },
  { "cut in the middle of the start", "db.example.com", "authority.pem", 20000, 4, .instead = stops_in_the_middle },
  { "cut after the answer", "db.example.com", "authority.pem", 20000, 4, GOOD, .cut = 1 },
  { "asks for a certificate", "db.example.com", "authority.pem", 20000, 4, GOOD, .asks = 1 },
#define WEB "localhost", "authority.pem", 0, 0, .hosts = "DNS:localhost,IP:127.0.0.1", .common_name = "localhost", .from = -1, .until = 30
  { "in front of a server", WEB, .port = 18251, .passes = 18260 },
  { "in front of a server, and slow", WEB, .port = 18252, .passes = 18260, .pause = 1300 },
  { "in front of a server, with its own certificate", WEB, .trusted = "web.pem", .port = 18253, .passes = 18260, .own = 1 },
  { "HTTP instead of HTTPS", WEB, .port = 18254, .instead = speaks_http },
  { "nothing instead of HTTPS", WEB, .port = 18255, .instead = says_nothing },
  { "an answer until the end", WEB, .port = 18256, .answer = "HTTP/1.1 200 OK\r\n\r\nall of it" },
  { "an answer until it is cut", WEB, .port = 18257, .answer = "HTTP/1.1 200 OK\r\n\r\nhalf of", .cut = 1 },
  { "an answer cut before its body", WEB, .port = 18258, .answer = "HTTP/1.1 200 OK\r\nconte", .cut = 1 },
  { "an answer cut in its body", WEB, .port = 18259, .answer = "HTTP/1.1 200 OK\r\ncontent-length: 10\r\n\r\nhalf", .cut = 1 },
  { "no answer", WEB, .port = 18261, .answer = "" },
  /* For tcp.vex: a byte in plain text, then TLS, and what it says back. */
  { "plain text, then TLS", WEB, .port = 18262, .size = 5, .plain_first = 1 },
  { "plain text, then more of it", WEB, .port = 18263, .size = 5, .plain_first = 2 },
  { "plain text, then somebody else", WEB, .trusted = "other.pem", .port = 18264, .size = 5, .plain_first = 1, .own = 1 },
  { "plain text, then TLS until it is cut", WEB, .port = 18265, .answer = "half of", .plain_first = 1, .cut = 1 },
  { "3 MB each way, after plain text", WEB, .port = 18266, .size = 3000000, .plain_first = 1 },
};
#define CASES ((int)(sizeof cases / sizeof *cases))
#define PORT 18200

static void must(int done, const char *what) {
  if (done) return;
  printf("the server failed: %s\n", what);
  ERR_print_errors_fp(stdout);
  exit(2);
}
static X509 *certificate(const char *name, const char *hosts, int from, int until, EVP_PKEY *key, X509 *signer, EVP_PKEY *signer_key) {
  static int serial = 1;
  X509 *x = X509_new();
  X509V3_CTX about;
  must(x && X509_set_version(x, 2) && ASN1_INTEGER_set(X509_get_serialNumber(x), serial++), "a certificate");
  X509_gmtime_adj(X509_getm_notBefore(x), (long)from * DAY);
  X509_gmtime_adj(X509_getm_notAfter(x), (long)until * DAY);
  X509_NAME *subject = X509_NAME_new();
  must(X509_NAME_add_entry_by_txt(subject, "CN", MBSTRING_ASC, (const unsigned char *)name, -1, -1, 0), "a name");
  X509_set_subject_name(x, subject);
  X509_NAME_free(subject);
  X509_set_issuer_name(x, X509_get_subject_name(signer ? signer : x));
  X509_set_pubkey(x, key);
  X509V3_set_ctx(&about, signer ? signer : x, x, 0, 0, 0);
  const struct { int nid; const char *value; } more[] = {
    { NID_basic_constraints, hosts || signer ? "critical,CA:FALSE" : "critical,CA:TRUE" }, { NID_subject_key_identifier, "hash" }, { NID_subject_alt_name, hosts },
  };
  for (int i = 0; i < 3; i++) {
    if (!more[i].value) continue;
    X509_EXTENSION *e = X509V3_EXT_conf_nid(0, &about, more[i].nid, more[i].value);
    must(e && X509_add_ext(x, e, -1), "an extension");
    X509_EXTENSION_free(e);
  }
  must(X509_sign(x, signer_key ? signer_key : key, EVP_sha256()) > 0, "signing");
  return x;
}
static void save(const char *file, X509 *x) {
  FILE *f = fopen(file, "w");
  must(f && PEM_write_X509(f, x) && fclose(f) == 0, file);
}

/* It looks at the clock instead of sleeping: in a virtual machine, like the one of OrbStack on a
   Mac, usleep(20) can take 3 ms, and a byte at a time then lasts seconds. */
static void pause_20_us(void) {
  struct timespec from, t;
  clock_gettime(CLOCK_MONOTONIC, &from);
  do clock_gettime(CLOCK_MONOTONIC, &t);
  while ((t.tv_sec - from.tv_sec) * 1000000000L + t.tv_nsec - from.tv_nsec < 20000);
}
/* A socket whose other end gives fd what is written there, a byte at a time. */
static int trickling(int fd) {
  int ends[2], one = 1;
  must(socketpair(AF_UNIX, SOCK_STREAM, 0, ends) == 0, "a pair of sockets");
  setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
  if (fork() != 0) {
    close(ends[1]);
    close(fd);
    return ends[0];
  }
  close(ends[0]);
  for (int open = 1; open;) {
    struct pollfd both[2] = { { fd, POLLIN, 0 }, { ends[1], POLLIN, 0 } };
    char in[4096];
    poll(both, 2, -1);
    for (int i = 0; i < 2; i++) {
      if (!both[i].revents) continue;
      ssize_t n = read(both[i].fd, in, i ? 1 : sizeof in);
      if (n <= 0) open = 0;
      else if (send(both[!i].fd, in, (size_t)n, MSG_NOSIGNAL) != n) open = 0;
      if (i) pause_20_us();
    }
  }
  exit(0);
}
static long now(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec * 1000 + t.tv_nsec / 1000000;
}
/* In front of a plain server: what the client says goes there, and what it answers comes back,
   until one of them ends. */
static void pass_on(const Case *c, SSL *s, int fd) {
  struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons((uint16_t)c->passes), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
  int to = socket(AF_INET, SOCK_STREAM, 0);
  long until = 0;
  char bytes[16384];
  size_t n, passed = 0;
  if (connect(to, (struct sockaddr *)&a, sizeof a) != 0) return;
  struct pollfd both[2] = { { to, POLLIN, 0 }, { fd, POLLIN, 0 } };
  for (;;) {
    if (c->pause && !until && passed > 100000) until = now() + c->pause;
    long left = until > now() ? until - now() : 0;
    int held = SSL_pending(s) > 0;
    both[0].revents = both[1].revents = 0;
    poll(both, left ? 1 : 2, left ? (int)left : held ? 0 : -1);
    if (both[0].revents) {
      ssize_t k = read(to, bytes, sizeof bytes);
      if (k <= 0 || !SSL_write_ex(s, bytes, (size_t)k, &n)) break;
    }
    if (!left && (held || both[1].revents)) {
      if (!SSL_read_ex(s, bytes, sizeof bytes, &n)) break;
      for (size_t at = 0; at < n;) {
        ssize_t k = send(to, bytes + at, n - at, MSG_NOSIGNAL);
        if (k <= 0) break;
        at += (size_t)k;
      }
      passed += n;
    }
  }
  close(to);
}
static void serve(const Case *c, SSL_CTX *context, int fd) {
  if (c->instead) {
    c->instead(fd);
    return;
  }
  char byte;
  if (c->plain_first && (read(fd, &byte, 1) != 1 || write(fd, "S, then more", c->plain_first == 2 ? 12 : 1) < 0)) return;
  if (c->trickle) fd = trickling(fd);
  SSL *s = SSL_new(context);
  SSL_set_fd(s, fd);
  if (SSL_accept(s) == 1 && (c->passes || c->answer)) {
    char in[4096];
    size_t n;
    if (c->passes) pass_on(c, s, fd);
    else if (SSL_read_ex(s, in, sizeof in, &n) && c->answer[0]) SSL_write_ex(s, c->answer, strlen(c->answer), &n);
    if (!c->cut) SSL_shutdown(s);
  } else if (SSL_is_init_finished(s)) {
    size_t size = (size_t)c->size, at = 0, n;
    unsigned char *in = malloc(size), *out = malloc(size * 2);
    while (at < size && SSL_read_ex(s, in + at, size - at, &n)) at += n;
    for (size_t i = 0; i < at; i++) out[i * 2] = in[i], out[i * 2 + 1] = (unsigned char)~in[i];
    if (at == size) SSL_write_ex(s, out, size * 2, &n);
    if (!c->cut) SSL_shutdown(s);
  }
  /* What the client still says is read, or closing would take back what was just sent. */
  shutdown(fd, SHUT_WR);
  says_nothing(fd);
}

int main(void) {
  static SSL_CTX *contexts[CASES];
  static struct pollfd listening[CASES];
  signal(SIGCHLD, SIG_IGN);
  signal(SIGPIPE, SIG_IGN);
  EVP_PKEY *authority_key = EVP_EC_gen("P-256"), *key = EVP_EC_gen("P-256");
  must(authority_key && key, "keys");
  X509 *authority = certificate("The authority of the tests", 0, -365, 365, authority_key, 0, 0);
  save("authority.pem", authority);
  FILE *f = fopen("cases.new", "w");
  must(f != 0, "the file cases");
  for (int i = 0; i < CASES; i++) {
    const Case *c = &cases[i];
    if (!c->instead) {
      X509 *x = certificate(c->common_name, c->hosts, c->from, c->until, key, c->own ? 0 : authority, c->own ? 0 : authority_key);
      SSL_CTX *t = contexts[i] = SSL_CTX_new(TLS_server_method());
      /* Only for the old versions, which this level refuses above 0. */
      if (c->oldest) SSL_CTX_set_security_level(t, 0);
      SSL_CTX_set_min_proto_version(t, c->oldest);
      SSL_CTX_set_max_proto_version(t, c->newest);
      if (c->asks) SSL_CTX_set_verify(t, SSL_VERIFY_PEER | SSL_VERIFY_FAIL_IF_NO_PEER_CERT, 0);
      must(SSL_CTX_use_certificate(t, x) && SSL_CTX_use_PrivateKey(t, key), "a server");
      if (strcmp(c->trusted, "authority.pem") != 0 && strcmp(c->trusted, "computer") != 0 && strncmp(c->name, "signed", 6) != 0) save(c->trusted, x);
      X509_free(x);
    }
    int fd = socket(AF_INET, SOCK_STREAM, 0), one = 1;
    int port = c->port ? c->port : PORT + i;
    struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons((uint16_t)port), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    /* The client cannot send much more than what it passed on. */
    if (c->pause) setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &(int){ 16384 }, sizeof(int));
    must(bind(fd, (struct sockaddr *)&a, sizeof a) == 0 && listen(fd, 200) == 0, "listening");
    listening[i] = (struct pollfd){ fd, POLLIN, 0 };
    if (!c->port) fprintf(f, "%s|%d|%s|%s|%d|%d|\n", c->name, port, c->host[0] == '-' ? "" : c->host, c->trusted, c->limit, c->size);
  }
  must(fclose(f) == 0 && rename("cases.new", "cases") == 0, "the file cases");
  for (;;) {
    if (poll(listening, CASES, -1) < 0) continue;
    for (int i = 0; i < CASES; i++) {
      if (!listening[i].revents) continue;
      int fd = accept(listening[i].fd, 0, 0);
      if (fd < 0) continue;
      if (fork() == 0) {
        for (int j = 0; j < CASES; j++) close(listening[j].fd);
        serve(&cases[i], contexts[i], fd);
        exit(0);
      }
      close(fd);
    }
  }
}
