/* TLS on the C runtime, under what HttpRequest and WebSocketRequest do: a task for each case
   of server.c, all at the same time, in the order of the file cases. Each one secures its
   connection, sends its bytes, then reads until the end. run.ml does the same on the tasks of
   vexc --run, and both must print the same. The runtime is the one vexc wrote for main.vex.

   compiled <times>: how many times, one after the other: what OpenSSL holds must not grow
   from the second to the last one. Only the first one is shown. */
#define main vex_program_main
#include "main.c"
#undef main
#include <arpa/inet.h>

/* What OpenSSL allocates, all that it has not given back. */
static int64_t held;
static void *counted_malloc(size_t size, const char *file, int line) {
  size_t *p = malloc(sizeof(max_align_t) + size);
  (void)file, (void)line;
  if (!p) return 0;
  *p = size;
  held += (int64_t)size;
  return (char *)p + sizeof(max_align_t);
}
static void counted_free(void *p, const char *file, int line) {
  (void)file, (void)line;
  if (!p) return;
  size_t *from = (size_t *)((char *)p - sizeof(max_align_t));
  held -= (int64_t)*from;
  free(from);
}
static void *counted_realloc(void *p, size_t size, const char *file, int line) {
  void *to = counted_malloc(size, file, line);
  if (!p || !to) return to;
  size_t before = *(size_t *)((char *)p - sizeof(max_align_t));
  memcpy(to, p, before < size ? before : size);
  counted_free(p, file, line);
  return to;
}

typedef struct {
  vex_A_ExitCode base;
  char name[80], host[80], trusted[40];
  int port, fd, ended;       /* ended: its place among those that ended, from 1 */
  size_t size, sent, got, wrong;
  int64_t limit, until;
  SSL *link;
  unsigned char *out;
  char said[700];
} Client;
#define MOST 64
static Client *clients[MOST];
static vex_Task tasks[MOST];
static int count, ended;

static unsigned char byte_at(size_t i) { return (unsigned char)(i * 7 + i / 251); }
static int over(Client *F, const char *how) {
  if (F->sent || F->got) snprintf(F->said, sizeof F->said, "sent %zu, read %zu, %zu wrong, then %s", F->sent, F->got, F->wrong, how);
  else snprintf(F->said, sizeof F->said, "%s", how);
  vex_tls_end(F->link);
  close(F->fd);
  free(F->out);
  F->ended = ++ended;
  return VEX_DONE;
}
static vex_Tls trusted_by(const char *file) {
  static char text[8192];
  if (strcmp(file, "computer") == 0) return (vex_Tls){ 0 };
  FILE *f = fopen(file, "r");
  text[f ? fread(text, 1, sizeof text - 1, f) : 0] = 0;
  if (f) fclose(f);
  Result_Tls_Error r = vex_Tls_trusting(text);
  if (!r.ok) {
    printf("%s: %s\n", file, vex_error_message(r.error));
    exit(2);
  }
  return r.value;
}
static int refused(Client *F, VexError e) {
  static const struct { int kind; const char *name; } names[] = {
    { VEX_KIND_CertificateError, "CertificateError" }, { VEX_KIND_TlsProtocolError, "TlsProtocolError" },
    { VEX_KIND_ConnectionLostError, "ConnectionLostError" }, { VEX_KIND_TimeoutError, "TimeoutError" },
  };
  char how[600];
  for (int i = 0; i < 4; i++)
    if (names[i].kind == e.kind) snprintf(how, sizeof how, "%s: %s", names[i].name, (const char *)e.payload);
  vex_release_text(e.payload);
  return over(F, how);
}
static int client_step(vex_Frame *f) {
  Client *F = (Client *)f;
  VexError error;
  int what;
  switch (f->state) {
  case 1: goto securing;
  case 2: goto sending;
  case 3: goto reading;
  default: break;
  }
  struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons((uint16_t)F->port), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
  char byte = 'S';
  F->fd = socket(AF_INET, SOCK_STREAM, 0);
  if (connect(F->fd, (struct sockaddr *)&a, sizeof a) != 0) return over(F, "no connection");
  if (strncmp(F->name, "plain", 5) == 0 && (write(F->fd, &byte, 1) != 1 || read(F->fd, &byte, 1) != 1)) return over(F, "no plain text");
  /* What is said first, or the end, must be there already. */
  if (strncmp(F->name, "something", 9) == 0 || strcmp(F->name, "cut at once") == 0) poll(&(struct pollfd){ F->fd, POLLIN, 0 }, 1, 10000);
  vex_nonblocking(F->fd);
  F->out = malloc(F->size);
  for (size_t i = 0; i < F->size; i++) F->out[i] = byte_at(i);
  F->until = vex_sleep_until(F->limit);
  vex_Tls tls = trusted_by(F->trusted);
  int started = vex_tls_secure(&F->link, tls, F->fd, F->host, &error);
  /* The connection keeps what it needs of it. */
  if (tls.trust && vex_drop(tls.trust)) tls.trust->end(tls.trust);
  if (!started) return refused(F, error);
  f->state = 1;
securing:
  if (vex_tls_secure_step(F->link, F->fd, F->limit, F->until, &error) == VEX_WAIT) return VEX_WAIT;
  if (error.kind) return refused(F, error);
  f->state = 2;
sending:
  if (vex_took_too_long()) return over(F, "too late");
  while (F->sent < F->size) {
    size_t n = vex_tls_write(F->link, F->out + F->sent, F->size - F->sent, &what);
    F->sent += n;
    if (what == VEX_TLS_TO_READ || what == VEX_TLS_TO_WRITE) return vex_tls_wait(F->fd, what, F->until);
    if (what != VEX_TLS_DONE) return over(F, vex_tls_why);
  }
  f->state = 3;
reading:
  if (vex_took_too_long()) return over(F, "too late");
  for (;;) {
    unsigned char in[5000];
    size_t n = vex_tls_read(F->link, in, sizeof in, &what);
    for (size_t i = 0; i < n; i++, F->got++) F->wrong += in[i] != (F->got % 2 ? (unsigned char)~byte_at(F->got / 2) : byte_at(F->got / 2));
    if (what == VEX_TLS_TO_READ || what == VEX_TLS_TO_WRITE) return vex_tls_wait(F->fd, what, F->until);
    if (what == VEX_TLS_ENDED) return over(F, "the end");
    if (what != VEX_TLS_DONE) return over(F, vex_tls_why);
  }
}
static void no_cancel(vex_Frame *f) { (void)f; }

int main(int argc, char **argv) {
  int times = argc > 1 ? atoi(argv[1]) : 1;
  int64_t before = 0;
  CRYPTO_set_mem_functions(counted_malloc, counted_realloc, counted_free);
  vex_leaks_start();
  vex_signals_start();
  for (int time = 1; time <= times; time++) {
    FILE *f = fopen("cases", "r");
    char line[400];
    count = ended = 0;
    while (f && fgets(line, sizeof line, f)) {
      Client *F = vex_frame_new(sizeof *F, client_step, no_cancel);
      char *at = line, *fields[6];
      for (int i = 0; i < 6; i++) fields[i] = strsep(&at, "|");
      snprintf(F->name, sizeof F->name, "%s", fields[0]);
      snprintf(F->host, sizeof F->host, "%s", fields[2]);
      snprintf(F->trusted, sizeof F->trusted, "%s", fields[3]);
      F->port = atoi(fields[1]);
      F->limit = atoll(fields[4]) * 1000;
      F->size = (size_t)atoll(fields[5]);
      clients[count] = F;
      tasks[count] = (vex_Task){ .frame = &F->base.frame };
      vex_ready_push(&tasks[count++]);
    }
    if (f) fclose(f);
    vex_loop();
    for (int i = 0; i < count && time == 1; i++) printf("%s: %s\n", clients[i]->name, clients[i]->said);
    if (time == 1) printf("the silent one held nobody back: %s\n", count && clients[0]->ended == count ? "yes" : "no");
    for (int i = 0; i < count; i++) vex_free(clients[i]);
    /* The first times fill what OpenSSL keeps for the whole program. Its last 16 errors go
       first: their texts are not as long each time, since the cases do not end in the same order. */
    OPENSSL_thread_stop();
    if (time == 2) before = held;
  }
  if (times > 2) printf("what OpenSSL holds after %d more times: %s\n", times - 2, held <= before ? "the same" : "more");
  return 0;
}
