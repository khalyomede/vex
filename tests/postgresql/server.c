/* A server that speaks like PostgreSQL, for the tests of PostgreSqlConnection: the name of the database
   is the case it plays, in a process for each connection, with blocking sockets. Run in an empty folder,
   it writes there the file ready once it listens: see postgresql in tests/run.sh. The clients are main.vex, and
   transactions.vex, whose cases start with "begin" or "commit", or are the value that a query sends.
   tools/checks/postgresql.py runs other programs on a real PostgreSQL. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <netinet/tcp.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/sha.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <unistd.h>

#define PORT 18340
#define PORTS 4

static int fd, split, number; /* number: which connection to this database it is, from 1 */
static char out[1 << 20], name[64], asked[65536];
static size_t length;
static char state = 'I'; /* as the server says it: in a transaction (T), in one that an error ended (E), or not (I) */

static int is(const char *what) { return strcmp(name, what) == 0; }
static int starts(const char *what) { return strncmp(name, what, strlen(what)) == 0; }
/* What was put, sent at once, or a byte after the other. */
static void flush(void) {
  size_t step = split ? 1 : length;
  for (size_t at = 0; at < length; at += step) {
    if (send(fd, out + at, step, MSG_NOSIGNAL) <= 0) exit(0);
    if (split) usleep(50);
  }
  length = 0;
}
static void bytes(const void *from, size_t n) {
  memcpy(out + length, from, n);
  length += n;
}
static void number_of(int32_t n, int size) {
  unsigned char b[4] = { (unsigned char)(n >> 24), (unsigned char)(n >> 16), (unsigned char)(n >> 8), (unsigned char)n };
  bytes(b + 4 - size, (size_t)size);
}
static void text(const char *s) { bytes(s, strlen(s) + 1); }
/* A message is put between start, which gives where its length goes, and end. */
static size_t start(char kind) {
  bytes(&kind, 1);
  length += 4;
  return length - 4;
}
static void end(size_t at) {
  size_t whole = length;
  length = at;
  number_of((int32_t)(whole - at), 4);
  length = whole;
}
static void message(char kind, const char *content, size_t n) {
  size_t at = start(kind);
  bytes(content, n);
  end(at);
}
static void ready(char state) { message('Z', &state, 1); }
static void refuses(const char *severity, const char *code, const char *why, const char *constraint) {
  size_t at = start('E');
  /* The first severity is translated by the server, and the second is not. */
  text("SERREUR");
  bytes("V", 1), text(severity);
  bytes("C", 1), text(code);
  bytes("M", 1), text(why);
  text("Da detail that holds a value");
  if (constraint) bytes("n", 1), text(constraint);
  bytes("", 1);
  end(at);
}
static void columns(int n, const char *const *names, const int *types) {
  size_t at = start('T');
  number_of(n, 2);
  for (int i = 0; i < n; i++) {
    text(names[i]);
    number_of(0, 4), number_of(0, 2), number_of(types[i], 4), number_of(-1, 2), number_of(-1, 4), number_of(0, 2);
  }
  end(at);
}
static void row(int n, const char *const *values) {
  size_t at = start('D');
  number_of(n, 2);
  for (int i = 0; i < n; i++) {
    number_of(values[i] ? (int32_t)strlen(values[i]) : -1, 4);
    if (values[i]) bytes(values[i], strlen(values[i]));
  }
  end(at);
}
static void whole(void *to, size_t n) {
  for (size_t at = 0; at < n;) {
    ssize_t got = read(fd, (char *)to + at, n - at);
    if (got <= 0) exit(0);
    at += (size_t)got;
  }
}
static int32_t length_read(void) {
  unsigned char b[4];
  whole(b, 4);
  return (int32_t)((uint32_t)b[0] << 24 | (uint32_t)b[1] << 16 | (uint32_t)b[2] << 8 | b[3]);
}
/* Reads a message of the client, and gives its kind. */
static char reads(char *content, size_t *n) {
  char kind;
  whole(&kind, 1);
  *n = (size_t)length_read() - 4;
  whole(content, *n);
  content[*n] = 0;
  return kind;
}
static void leaves(void) {
  char in[4096];
  flush();
  shutdown(fd, SHUT_WR);
  while (read(fd, in, sizeof in) > 0) {}
  exit(0);
}
/* Says nothing more, until the client leaves. */
static void silent(void) {
  char in[4096];
  flush();
  while (read(fd, in, sizeof in) > 0) {}
  exit(0);
}

static void hmac(const unsigned char *key, size_t k, const char *data, size_t n, unsigned char *to) {
  HMAC(EVP_sha256(), key, (int)k, (const unsigned char *)data, n, to, 0);
}
/* The password is always "secret". */
static void scram(void) {
  char in[4096], first[512], said[1024], all[8192], proof[128];
  unsigned char salted[32], key[32], stored[32], signature[32], theirs[64], own[32];
  size_t n;
  size_t at = start('R');
  number_of(10, 4);
  if (is("scram other ways")) text("SCRAM-SHA-1");
  else text("SCRAM-SHA-256-PLUS"), text("SCRAM-SHA-256");
  bytes("", 1);
  end(at);
  flush();
  if (reads(in, &n) != 'p' || strcmp(in, "SCRAM-SHA-256") != 0) exit(1);
  snprintf(first, sizeof first, "%s", in + strlen(in) + 1 + 4 + 3); /* without "n,," */
  if (is("scram no proof")) {
    at = start('R');
    number_of(0, 4);
    end(at);
    return;
  }
  const char *nonce = strstr(first, "r=") + 2;
  const char *rounds = is("scram rounds") ? "1000001" : is("scram no rounds") ? "0" : is("scram odd rounds") ? "many" : "4096";
  snprintf(said, sizeof said, "r=%s%s,s=%s,i=%s", is("scram nonce") ? "other" : nonce, "Server3", is("scram salt") ? "%" : "c2FsdHNhbHQ=", rounds);
  if (is("scram nothing")) snprintf(said, sizeof said, "hello");
  at = start('R');
  number_of(11, 4);
  bytes(said, strlen(said));
  end(at);
  flush();
  if (reads(in, &n) != 'p') exit(1);
  char *last = strstr(in, ",p=");
  *last = 0;
  snprintf(proof, sizeof proof, "%s", last + 3);
  snprintf(all, sizeof all, "%s,%s,%s", first, said, in);
  PKCS5_PBKDF2_HMAC("secret", 6, (const unsigned char *)"saltsalt", 8, 4096, EVP_sha256(), 32, salted);
  hmac(salted, 32, "Client Key", 10, key);
  SHA256(key, 32, stored);
  hmac(stored, 32, all, strlen(all), signature);
  EVP_DecodeBlock(theirs, (const unsigned char *)proof, (int)strlen(proof));
  for (int i = 0; i < 32; i++)
    if ((theirs[i] ^ signature[i]) != key[i]) {
      refuses("FATAL", "28P01", "password authentication failed", 0);
      leaves();
    }
  hmac(salted, 32, "Server Key", 10, key);
  hmac(key, 32, all, strlen(all), own);
  if (is("scram signature")) own[31] ^= 1;
  unsigned char signed_text[64];
  EVP_EncodeBlock(signed_text, own, 32);
  at = start('R');
  number_of(12, 4);
  if (is("scram refused")) bytes("e=other-error", 13);
  else bytes("v=", 2), bytes(signed_text, strlen((char *)signed_text));
  end(at);
  at = start('R');
  number_of(0, 4);
  end(at);
}
static void login(void) {
  size_t at;
  if (is("http")) {
    bytes("HTTP/1.1 400 Bad Request\r\n\r\n", 28);
    leaves();
  }
  if (is("huge")) {
    bytes("R\x7f\xff\xff\xff", 5);
    silent();
  }
  if (is("short")) {
    bytes("R\0\0\0\3", 5);
    silent();
  }
  if (is("silent login")) silent();
  if (is("ends login")) leaves();
  if (is("too many")) {
    refuses("FATAL", "53300", "sorry, too many clients already", 0);
    leaves();
  }
  if (is("kerberos")) {
    at = start('R');
    number_of(7, 4);
    end(at);
    silent();
  }
  if (starts("scram")) scram();
  else {
    at = start('R');
    number_of(0, 4);
    end(at);
  }
  message('S', "server_version\00019.0", 20);
  message('K', "\0\0\0\1\0\0\0\2", 8);
  message('N', "", 1);
  ready('I');
  flush();
}

/* A text sent alone. The program waits for the answer, except to a setting, which comes before something else. */
static void commands(const char *said) {
  if (strncmp(said, "begin", 5) == 0) {
    if (is("begin silent")) silent();
    if (is("begin ends")) leaves();
    if (is("begin refused")) refuses("ERROR", "0A000", "no transactions here", 0);
    else {
      message('C', "BEGIN", 6);
      message('C', "SET", 4);
      if (!is("begin nothing")) state = 'T';
    }
  } else if (strcmp(said, "commit") == 0) {
    if (is("commit silent")) silent();
    if (is("commit ends")) leaves();
    if (is("commit fatal")) {
      refuses("FATAL", "57P01", "terminating connection due to administrator command", 0);
      leaves();
    }
    state = 'I';
    if (is("commit refused")) refuses("ERROR", "23505", "duplicate key, checked at the end", "books_pkey");
    else if (is("commit undone")) message('C', "ROLLBACK", 9);
    else message('C', "COMMIT", 7);
  } else if (strcmp(said, "rollback") == 0) {
    if (is("rollback silent")) silent();
    state = 'I';
    message('C', "ROLLBACK", 9);
  } else {
    message('C', "SET", 4);
    ready(state);
    return;
  }
  ready(state);
  flush();
}
/* Reads what is asked up to the end (S), and keeps it as a text: the kind of each message, its texts, and
   for the values, how many and each one. The limit is left out: it depends on the time. So does whether a
   transaction says it again, which is only kept before its first query and its commit. */
static void reads_query(void) {
  static char in[1 << 20];
  static int told, again;
  size_t n;
  asked[0] = 0;
  for (;;) {
    char kind = reads(in, &n);
    size_t have = strlen(asked);
    char *to = asked + have;
    size_t room = sizeof asked - have;
    if (kind == 'S') return;
    if (kind == 'P') snprintf(to, room, "P%s ", in + 1), again = 0;
    else if (kind == 'Q') {
      commands(in);
      if (strncmp(in, "begin", 5) == 0) told = 0;
      if (strncmp(in, "set local", 9) == 0 && told++) {
        again = 1;
        continue;
      }
      if (strcmp(in, "commit") == 0 && again) to += snprintf(to, room, "Qset local statement_timeout = N; ");
      room = sizeof asked - (size_t)(to - asked);
      char *digits = in + strcspn(in, "0123456789");
      const char *limit = !*digits ? "" : atoi(digits) > 0 ? "N" : "0";
      *digits = 0;
      snprintf(to, room, "Q%s%s; ", in, limit);
    } else if (kind == 'B') {
      unsigned char *b = (unsigned char *)in + 4;
      int count = b[0] << 8 | b[1];
      b += 2;
      to += snprintf(to, room, "B%d", count);
      while (count--) {
        int32_t size = (int32_t)((uint32_t)b[0] << 24 | (uint32_t)b[1] << 16 | (uint32_t)b[2] << 8 | b[3]);
        b += 4;
        if (size < 0) to += sprintf(to, " null");
        else to += sprintf(to, " '%.*s'", (int)size, (char *)b), b += size;
      }
      sprintf(to, " ");
    } else snprintf(to, room, "%c ", kind);
  }
}
/* The whole answer to a query: a row with what was asked, and the number of the connection. */
static void answers(void) {
  static const char *const names[] = { "asked", "number" };
  static const int types[] = { 25, 23 };
  char counted[16];
  snprintf(counted, sizeof counted, "%d", number);
  const char *values[] = { asked, counted };
  message('1', "", 0);
  message('2', "", 0);
  if (strstr(asked, "D E")) {
    columns(2, names, types);
    row(2, values);
    message('C', "SELECT 1", 9);
  } else {
    message('n', "", 0);
    message('C', is("update") ? "UPDATE 12" : "INSERT 0 3", is("update") ? 10 : 11);
  }
}
/* What a query of transactions.vex asks for, by its value. Whether it was one of these. */
static int asked_for(void) {
  static const char *const other[] = { "other" };
  static const int text_type[] = { 25 };
  const char *row_of[] = { "a" };
  if (strstr(asked, "'to be refused'")) {
    refuses("ERROR", "23505", "duplicate key", "books_pkey");
    if (state == 'T') state = 'E';
  } else if (strstr(asked, "'to be stopped'")) {
    refuses("ERROR", "57014", "canceling statement due to statement timeout", 0);
    if (state == 'T') state = 'E';
  } else if (strstr(asked, "'to end'")) leaves();
  else if (strstr(asked, "'to be silent'")) silent();
  else if (strstr(asked, "'to be slow'")) {
    usleep(150000);
    answers();
  } else if (strstr(asked, "'to be out'")) {
    /* As if the transaction had ended without a word. */
    state = 'I';
    answers();
  } else if (strstr(asked, "'to change a setting'")) {
    answers();
    message('S', "TimeZone\0Europe/Paris", 22);
  } else if (strstr(asked, "'to have other columns'")) {
    columns(1, other, text_type);
    row(1, row_of);
    message('C', "SELECT 1", 9);
  } else return 0;
  ready(state);
  return 1;
}
static void plays(void) {
  static const char *const names[] = { "asked", "number" };
  static const int types[] = { 25, 23 };
  for (int turn = 1;; turn++) {
    reads_query();
    if (asked_for()) {
      flush();
      continue;
    }
    if (is("silent answer")) silent();
    if (is("ends")) leaves();
    if (is("slow")) usleep(100000);
    if (is("ends in a row")) {
      message('1', "", 0);
      bytes("D\0\0\0\40ab", 7);
      leaves();
    }
    if (is("fatal")) {
      refuses("FATAL", "57P01", "terminating connection due to administrator command", 0);
      leaves();
    }
    if (is("refuses")) {
      refuses("ERROR", turn == 1 ? "23505" : "23503", turn == 1 ? "duplicate key" : "no such author", "books_pkey");
      ready('I');
    } else if (is("two refusals")) {
      refuses("ERROR", "42601", "the first", 0);
      refuses("ERROR", "42602", "the second", 0);
      ready('I');
    } else if (is("stopped")) {
      /* As when the limit of the server ends, or when someone stopped the query. */
      refuses("ERROR", "57014", "canceling statement due to user request", 0);
      ready('I');
    } else if (is("copy")) {
      message('1', "", 0);
      message('2', "", 0);
      message('H', "\0\0\0", 3);
      silent();
    } else if (is("unknown message")) {
      message('?', "", 0);
      silent();
    } else if (is("short row")) {
      const char *values[] = { "alone" };
      columns(2, names, types);
      row(1, values);
      message('C', "SELECT 1", 9);
      ready('I');
    } else if (is("wrong length")) {
      columns(2, names, types);
      message('D', "\0\2\0\0\0\1a\0\0\0\x9z", 12);
      message('C', "SELECT 1", 9);
      ready('I');
    } else if (is("not utf8")) {
      const char *values[] = { "\xff", "1" };
      columns(2, names, types);
      row(2, values);
      message('C', "SELECT 1", 9);
      ready('I');
    } else if (is("in between")) {
      message('N', "SNOTICE\0Mhello\0", 16);
      message('S', "TimeZone\0UTC", 13);
      answers();
      message('A', "\0\0\0\1channel\0hello", 18);
      ready('I');
    } else if (is("transaction")) {
      answers();
      ready('T');
    } else if (is("closes later")) {
      answers();
      ready('I');
      leaves();
    } else {
      answers();
      ready(state);
    }
    flush();
  }
}
/* What comes before anything else: TLS, asked for by a request of its own. */
static void starts_up(int *counts) {
  static char in[8192];
  int32_t size = length_read();
  whole(in, (size_t)size - 4);
  char *at = in + 4;
  while (*at && strcmp(at, "database") != 0) at += strlen(at) + 1 + strlen(at + strlen(at) + 1) + 1;
  snprintf(name, sizeof name, "%s", at + 9);
  split = strstr(name, "split") != 0;
  unsigned h = 0;
  for (char *p = name; *p; p++) h = h * 31 + (unsigned char)*p;
  number = __sync_add_and_fetch(&counts[h % 4096], 1);
  if (is("settings")) {
    /* What the program asked for first, as an answer to its query. */
    for (int i = 4; i < size - 6; i++)
      if (!in[i]) in[i] = ' ';
    login();
    reads_query();
    snprintf(asked, sizeof asked, "%s D E ", in + 4);
    answers();
    ready('I');
    leaves();
  }
}
/* The answers to who asks for TLS, on the ports that follow. */
static void tls_answers(int which) {
  char in[8];
  whole(in, 8);
  if (which == 1) bytes("N", 1);
  if (which == 2) bytes("X", 1);
  /* What someone in the middle would add, for the program to believe it came by TLS. */
  if (which == 3) bytes("SR\0\0\0\x8\0\0\0\0", 10);
  silent();
}

int main(void) {
  int *counts = mmap(0, 4096 * sizeof(int), PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0), on = 1;
  struct pollfd listening[PORTS];
  signal(SIGCHLD, SIG_IGN);
  for (int i = 0; i < PORTS; i++) {
    struct sockaddr_in at = { .sin_family = AF_INET, .sin_port = htons((uint16_t)(PORT + i)), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    listening[i] = (struct pollfd){ socket(AF_INET, SOCK_STREAM, 0), POLLIN, 0 };
    setsockopt(listening[i].fd, SOL_SOCKET, SO_REUSEADDR, &on, sizeof on);
    if (bind(listening[i].fd, (struct sockaddr *)&at, sizeof at) != 0 || listen(listening[i].fd, 64) != 0) {
      perror("listen");
      return 1;
    }
  }
  fclose(fopen("ready", "w"));
  for (;;) {
    poll(listening, PORTS, -1);
    for (int i = 0; i < PORTS; i++) {
      if (!listening[i].revents) continue;
      fd = accept(listening[i].fd, 0, 0);
      if (fork() == 0) {
        for (int k = 0; k < PORTS; k++) close(listening[k].fd);
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &on, sizeof on);
        if (i) tls_answers(i);
        starts_up(counts);
        login();
        plays();
      }
      close(fd);
    }
  }
}
