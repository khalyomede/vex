/* Tcp(url =).connect(within =), and what a TcpConnection does: send, receive,
   receive_exactly, receive_until and secure.
   Needs: http_client.c (TLS on a connection), connecting.c, http.c, tls_tasks.c, channels.c
   (waiting for a turn), waiting.c, tasks.c, clock.c, bytes.c, concat.c, memory.c. */
#include "http_client.c"


/* A connection is a counted block, closed with its last user. What was read and not given yet
   stays in it (in), so a call takes only what it asked for, and one that fails takes nothing.
   One task receives at a time, or two would share what comes. Those that send take turns, in
   the order they asked, so each part arrives whole: the ones waiting are parked in gate, and
   the one that ends gives the turn to the first of them.
   It ends in two ways. The other side says that it sends nothing more (ended): what is sent
   may still leave. Or it is lost, for the reason in why: nothing more is sent, and once over,
   nothing more is read. What came before either is given first. */
struct vex_TcpCell {
  vex_Wire wire;
  const char *host;             /* whom it was opened to, for the certificate */
  unsigned char *in;            /* a block of room bytes, or 0 */
  int64_t first, length, room;  /* where the bytes to give start in it, and how many there are */
  int receiving, sending;       /* a task does, or was given its turn to */
  int ended, over;
  const char *why;
  vex_Task *turn;               /* the task given its turn to send, until it goes on */
  vex_Chan gate;
};
#define VEX_TCP_READ 16384
#define VEX_TCP_MOST 65536
static vex_TcpConnection vex_tcp_new(vex_Wire wire, const char *host) {
  struct vex_TcpCell *c = vex_alloc(sizeof *c);
  memset(c, 0, sizeof *c);
  c->wire = wire;
  c->host = host;
  return c;
}
static void vex_tcp_forget(vex_TcpConnection c) {
  if (c->in) vex_free(c->in);
  c->in = 0;
  c->first = c->length = c->room = 0;
}
__attribute__((noinline)) static void vex_tcp_release(vex_TcpConnection c) {
  if (!vex_drop(c)) return;
  vex_wire_close(&c->wire);
  vex_tcp_forget(c);
  vex_apart_release_text(c->host);
  if (c->why) vex_apart_release_text(c->why);
  vex_free(c);
}
/* Nothing more is sent. The first reason wins. Owns why. */
__attribute__((cold)) static void vex_tcp_lost(vex_TcpConnection c, const char *why) {
  if (c->why) vex_apart_release_text(why);
  else c->why = why;
}
/* The same, and nothing more is read. The tasks that wait for the connection go on. */
__attribute__((cold)) static void vex_tcp_cut(vex_TcpConnection c, const char *why) {
  vex_tcp_lost(c, why);
  c->over = 1;
  if (c->wire.fd >= 0) shutdown(c->wire.fd, SHUT_RDWR);
}
/* Why reading or writing just failed. */
__attribute__((cold)) static const char *vex_tcp_reason(vex_TcpConnection c) {
  if (c->wire.link) return vex_concat(1, vex_tls_why);
  if (errno == ECONNRESET || errno == EPIPE) return vex_concat(1, "The connection was lost: the other side ended it.");
  return vex_concat(1, "The connection was lost.");
}
__attribute__((cold)) static VexError vex_tcp_error(int kind, const char *text) { return (VexError){ kind, 0, (void *)vex_concat(1, text) }; }
__attribute__((cold)) static VexError vex_tcp_gone(vex_TcpConnection c) { return (VexError){ VEX_KIND_ConnectionLostError, 0, (void *)vex_apart_share(c->why) }; }
static void vex_tcp_result_drop(int ok, vex_TcpConnection made, VexError error) {
  if (ok) vex_tcp_release(made);
  else if (error.payload) vex_apart_release_text(error.payload);
}

/* Tcp.connect(within =), and the same for a PostgreSqlConnection. host is the text of the whole URL
   until the first step. */
typedef struct { vex_Frame frame; Result_TcpConnection_Error result; const char *host; vex_Dial dial; int64_t limit, until; int scheme; } vex_F_tcp_connect;
static int vex_tcp_connect_failed(vex_F_tcp_connect *F, VexError error) {
  F->result = (Result_TcpConnection_Error){ 0, 0, error };
  vex_apart_release_text(F->host);
  F->host = 0;
  return VEX_DONE;
}
static int vex_tcp_connect_step(vex_Frame *f) {
  vex_F_tcp_connect *F = (vex_F_tcp_connect *)f;
  int fd = -1, kind = 0;
  if (F->frame.state == 0) {
    const char *url = F->host;
    vex_UrlParts p = vex_url_of((vex_T_Url){ url });
    int database = F->scheme == VEX_URL_POSTGRESQL;
    if (p.scheme != F->scheme)
      return vex_tcp_connect_failed(F, vex_url_scheme_error(database ? "A PostgreSqlConnection takes a URL that starts with postgresql://" : "A Tcp takes a URL that starts with tcp://", p.scheme));
    if (*p.path)
      return vex_tcp_connect_failed(F, vex_tcp_error(VEX_KIND_UrlSchemeError, database
        ? "A PostgreSqlConnection takes a URL with only a host and a port, like postgresql://localhost:5432, and this one has more after them. The name of the database is given apart, in database."
        : "A Tcp takes a URL with only a host and a port, like tcp://localhost:6379, and this one has more after them."));
    F->host = vex_string_part(p.host, (size_t)(p.host_end - p.host));
    vex_apart_release_text(url);
    vex_dial_start(&F->dial, F->host, p.port, F->until);
    F->frame.state = 1;
  }
  if (vex_dial_step(&F->dial, &fd, &kind) == VEX_WAIT) return VEX_WAIT;
  if (kind == VEX_KIND_TimeoutError) return vex_tcp_connect_failed(F, vex_timeout_error("The connection was not open within", F->limit, "."));
  if (kind) return vex_tcp_connect_failed(F, vex_error_of(kind));
  F->result = (Result_TcpConnection_Error){ .ok = 1, .value = vex_tcp_new(vex_wire_of(fd), F->host) };
  F->host = 0;
  return VEX_DONE;
}
static void vex_tcp_connect_cancel(vex_Frame *f) {
  vex_F_tcp_connect *F = (vex_F_tcp_connect *)f;
  vex_dial_drop(&F->dial);
  if (F->host) vex_apart_release_text(F->host);
  if (F->frame.state == -1) vex_tcp_result_drop(F->result.ok, F->result.value, F->result.error);
}
/* Like for every call here, the limit starts when it is awaited. */
static vex_Frame *vex_tcp_connect_to(vex_T_Url url, vex_Duration limit, int scheme) {
  vex_F_tcp_connect *F = vex_frame_new(sizeof *F, vex_tcp_connect_step, vex_tcp_connect_cancel);
  F->host = vex_apart_share(url.f_value);
  F->scheme = scheme;
  F->limit = vex_Duration_total(limit);
  F->until = vex_sleep_until(F->limit);
  return &F->frame;
}
__attribute__((unused)) static vex_Frame *vex_Tcp_connect(vex_T_Tcp to, vex_Duration limit) { return vex_tcp_connect_to(to.f_url, limit, VEX_URL_TCP); }
/* Only for the library: see PostgreSqlClient. */
__attribute__((unused)) static vex_Frame *vex_Url_connect_postgresql(vex_T_Url url, vex_Duration limit) { return vex_tcp_connect_to(url, limit, VEX_URL_POSTGRESQL); }

/* connection.send(bytes =, within =). mine: it has its turn. held: TLS was given bytes that it
   has not sent, and wants the same ones again. */
typedef struct { vex_Frame frame; Result_Nothing_Error result; vex_TcpConnection c; vex_Task *task; vex_Bytes bytes; int64_t sent, limit, until; int mine, held; } vex_F_tcp_send;
static void vex_tcp_next_sender(vex_TcpConnection c) {
  c->turn = c->gate.senders;
  c->sending = c->turn != 0;
  if (c->turn) vex_go_on(c->turn);
}
static void vex_tcp_send_leave(vex_F_tcp_send *F) {
  vex_TcpConnection c = F->c;
  if (F->mine || (F->task && c->turn == F->task)) vex_tcp_next_sender(c);
  vex_http_bytes_release(F->bytes);
  F->c = 0;
  vex_tcp_release(c);
}
static int vex_tcp_sent(vex_F_tcp_send *F, int ok, VexError error) {
  F->result = (Result_Nothing_Error){ ok, 0, error };
  vex_tcp_send_leave(F);
  return VEX_DONE;
}
/* A part may have left, so nothing can follow it. */
__attribute__((cold)) static int vex_tcp_send_late(vex_F_tcp_send *F) {
  vex_tcp_cut(F->c, vex_concat(3, "The connection was lost: some bytes were not sent within ", vex_limit_text(F->limit).text, "."));
  return vex_tcp_sent(F, 0, vex_timeout_error("The bytes were not sent within", F->limit, ", so the connection was cut."));
}
static int vex_tcp_send_step(vex_Frame *f) {
  vex_F_tcp_send *F = (vex_F_tcp_send *)f;
  vex_TcpConnection c = F->c;
  int late = vex_took_too_long();
  if (!F->mine && (!c->sending || c->turn == vex_running)) {
    c->turn = 0;
    c->sending = F->mine = 1;
  }
  if (c->why) return vex_tcp_sent(F, 0, vex_tcp_gone(c));
  if (!F->mine) {
    if (late) return vex_tcp_send_late(F);
    F->task = vex_running;
    return vex_chan_park(&c->gate, 0, F->until);
  }
  for (int writes = 0; F->sent < F->bytes.length; writes++) {
    /* The other tasks get a turn, and the limit counts, although there always was room. */
    if (writes == 16) return vex_now() >= F->until ? vex_tcp_send_late(F) : vex_wait_fd_until(c->wire.fd, POLLOUT, F->until);
    ssize_t n = vex_wire_write(&c->wire, F->bytes.items + F->sent, (size_t)(F->bytes.length - F->sent));
    F->held = n < 0 && c->wire.link;
    if (n >= 0) F->sent += n;
    else if (vex_try_later()) return late ? vex_tcp_send_late(F) : vex_wait_fd_until(c->wire.fd, c->wire.to_write, F->until);
    else {
      /* What came before is still there to read, unless TLS failed. */
      vex_tcp_lost(c, vex_tcp_reason(c));
      if (c->wire.link) c->over = 1;
      return vex_tcp_sent(F, 0, vex_tcp_gone(c));
    }
  }
  return vex_tcp_sent(F, 1, vex_error_of(0));
}
static void vex_tcp_send_cancel(vex_Frame *f) {
  vex_F_tcp_send *F = (vex_F_tcp_send *)f;
  if (!F->c) {
    if (F->result.error.payload) vex_apart_release_text(F->result.error.payload);
    return;
  }
  if (F->held || (F->sent && F->sent < F->bytes.length)) vex_tcp_cut(F->c, vex_concat(1, "The connection was lost: a task was cancelled while it was sending."));
  vex_tcp_send_leave(F);
}
__attribute__((unused)) static vex_Frame *vex_TcpConnection_send(vex_TcpConnection c, vex_Bytes bytes, vex_Duration limit) {
  vex_F_tcp_send *F = vex_frame_new(sizeof *F, vex_tcp_send_step, vex_tcp_send_cancel);
  F->c = vex_http_share(c);
  vex_apart_retain(bytes.items);
  F->bytes = bytes;
  F->limit = vex_Duration_total(limit);
  F->until = vex_sleep_until(F->limit);
  return &F->frame;
}

/* connection.receive(within =), receive_exactly(length =, within =) and receive_until(byte =,
   within =, max_size =), which wait for some bytes, for length of them, or for one that is
   byte in the first length ones. */
enum { VEX_TCP_SOME, VEX_TCP_EXACTLY, VEX_TCP_UNTIL };
typedef struct {
  vex_Frame frame;
  union { Result_Maybe_Bytes_Error some; Result_Bytes_Error all; } result;
  vex_TcpConnection c;
  int what, mine;
  int64_t length, byte;
  int64_t seen;  /* how many bytes were looked at, and are not byte */
  int64_t limit, until;
} vex_F_tcp_receive;
static void vex_tcp_receive_leave(vex_F_tcp_receive *F) {
  vex_TcpConnection c = F->c;
  if (F->mine) c->receiving = 0;
  F->c = 0;
  vex_tcp_release(c);
}
static int vex_tcp_receive_failed(vex_F_tcp_receive *F, VexError error) {
  if (F->what == VEX_TCP_SOME) F->result.some = (Result_Maybe_Bytes_Error){ .ok = 0, .error = error };
  else F->result.all = (Result_Bytes_Error){ .ok = 0, .error = error };
  vex_tcp_receive_leave(F);
  return VEX_DONE;
}
__attribute__((cold)) static int vex_tcp_receive_late(vex_F_tcp_receive *F) {
  char text[96] = VEX_NOTHING_RECEIVED;
  if (F->what == VEX_TCP_EXACTLY) snprintf(text, sizeof text, "Only %lld of the %lld bytes came within", (long long)F->c->length, (long long)F->length);
  else if (F->what == VEX_TCP_UNTIL) snprintf(text, sizeof text, "The byte %lld did not come within", (long long)F->byte);
  return vex_tcp_receive_failed(F, vex_timeout_error(text, F->limit, "."));
}
/* Nothing more comes, and what came is not enough. */
__attribute__((cold)) static int vex_tcp_receive_over(vex_F_tcp_receive *F) {
  char text[96];
  if (!F->c->ended) return vex_tcp_receive_failed(F, vex_tcp_gone(F->c));
  if (F->what == VEX_TCP_SOME) {
    F->result.some = (Result_Maybe_Bytes_Error){ .ok = 1 };
    vex_tcp_receive_leave(F);
    return VEX_DONE;
  }
  if (F->what == VEX_TCP_EXACTLY) snprintf(text, sizeof text, "The connection ended after %lld of the %lld bytes.", (long long)F->c->length, (long long)F->length);
  else snprintf(text, sizeof text, "The connection ended before the byte %lld came.", (long long)F->byte);
  return vex_tcp_receive_failed(F, vex_tcp_error(VEX_KIND_ConnectionLostError, text));
}
/* How many of the bytes that came to give, or -1 when they are not enough. */
static int64_t vex_tcp_enough(vex_F_tcp_receive *F) {
  vex_TcpConnection c = F->c;
  if (F->what == VEX_TCP_SOME) return !c->length ? -1 : c->length < VEX_TCP_MOST ? c->length : VEX_TCP_MOST;
  if (F->what == VEX_TCP_EXACTLY) return c->length < F->length ? -1 : F->length;
  int64_t most = c->length < F->length ? c->length : F->length;
  const unsigned char *from = c->in + c->first, *at = F->seen < most ? memchr(from + F->seen, (int)F->byte, (size_t)(most - F->seen)) : 0;
  F->seen = most;
  return at ? at - from + 1 : -1;
}
/* The first n bytes that came. Those that stay are copied when they are fewer: the block
   itself is then given, without a copy of a large answer. */
static vex_Bytes vex_tcp_give(vex_TcpConnection c, int64_t n) {
  int64_t left = c->length - n;
  if (!n) return vex_bytes_of(0, "");
  if (c->first || left > n) {
    vex_Bytes given = vex_bytes_of(n, (const char *)c->in + c->first);
    c->first = left ? c->first + n : 0;
    c->length = left;
    return given;
  }
  unsigned char *in = c->in, *rest = left ? vex_alloc((size_t)left) : 0;
  if (left) memcpy(rest, in + n, (size_t)left);
  vex_Bytes given = { n, vex_fit(in, n, c->room, 1) };
  c->in = rest;
  c->length = c->room = left;
  return given;
}
/* Room for what comes next, after the bytes there: the block grows as they come, never from a
   length that the other side said. */
static void vex_tcp_room(vex_TcpConnection c, int64_t more) {
  if (c->first) memmove(c->in, c->in + c->first, (size_t)c->length);
  c->first = 0;
  if (c->room - c->length >= more) return;
  int64_t room = c->length + more;
  if (room < c->room * 2) room = c->room * 2;
  c->in = c->in ? vex_resize(c->in, (size_t)room) : vex_alloc((size_t)room);
  c->room = room;
}
static int vex_tcp_receive_wait(vex_F_tcp_receive *F, short events) {
  /* Thousands of connections may wait at once, most of them for a first byte. */
  if (!F->c->length) vex_tcp_forget(F->c);
  return vex_wait_fd_until(F->c->wire.fd, events, F->until);
}
static int vex_tcp_receive_step(vex_Frame *f) {
  vex_F_tcp_receive *F = (vex_F_tcp_receive *)f;
  vex_TcpConnection c = F->c;
  int late = vex_took_too_long();
  if (!F->mine) {
    if (F->what == VEX_TCP_EXACTLY && F->length < 0) return vex_tcp_receive_failed(F, vex_error_of(VEX_KIND_NegativeLengthError));
    if (F->what == VEX_TCP_UNTIL && (F->byte < 0 || F->byte > 255)) return vex_tcp_receive_failed(F, vex_error_of(VEX_KIND_ConversionError));
    if (c->receiving) return vex_tcp_receive_failed(F, vex_tcp_error(VEX_KIND_ConnectionBusyError, "Another task already receives on this connection."));
    c->receiving = F->mine = 1;
  }
  for (int reads = 0;; reads++) {
    int64_t give = vex_tcp_enough(F);
    if (give >= 0) {
      vex_Bytes given = vex_tcp_give(c, give);
      if (F->what == VEX_TCP_SOME) {
        vex_Bytes *value = vex_alloc(sizeof *value);
        *value = given;
        F->result.some = (Result_Maybe_Bytes_Error){ .ok = 1, .value = { value } };
      } else F->result.all = (Result_Bytes_Error){ .ok = 1, .value = given };
      vex_tcp_receive_leave(F);
      return VEX_DONE;
    }
    if (F->what == VEX_TCP_UNTIL && c->length >= F->length) {
      char text[96];
      snprintf(text, sizeof text, "The byte %lld is not in the first %lld byte%s.", (long long)F->byte, (long long)F->length, F->length == 1 ? "" : "s");
      return vex_tcp_receive_failed(F, vex_tcp_error(VEX_KIND_ResponseTooLargeError, text));
    }
    if (c->over) return vex_tcp_receive_over(F);
    /* The other tasks get a turn, and the limit counts, although something always came. What
       TLS holds already would not wake the task: it is read first. */
    if (reads >= 16 && !(c->wire.link && SSL_pending(c->wire.link))) return vex_now() >= F->until ? vex_tcp_receive_late(F) : vex_tcp_receive_wait(F, POLLIN);
    vex_tcp_room(c, F->what == VEX_TCP_SOME ? VEX_TCP_MOST : VEX_TCP_READ);
    ssize_t n = vex_wire_read(&c->wire, c->in + c->length, (size_t)(c->room - c->length));
    if (n > 0) c->length += n;
    else if (n < 0 && vex_try_later()) return late ? vex_tcp_receive_late(F) : vex_tcp_receive_wait(F, c->wire.to_read);
    else {
      if (n < 0) vex_tcp_lost(c, vex_tcp_reason(c));
      c->ended = !c->why;
      c->over = 1;
    }
  }
}
static void vex_tcp_receive_cancel(vex_Frame *f) {
  vex_F_tcp_receive *F = (vex_F_tcp_receive *)f;
  if (F->c) vex_tcp_receive_leave(F);
  else if (F->what == VEX_TCP_SOME) {
    vex_Bytes *value = F->result.some.value.value;
    if (F->result.some.error.payload) vex_apart_release_text(F->result.some.error.payload);
    if (value) {
      vex_http_bytes_release(*value);
      vex_free(value);
    }
  } else if (F->result.all.ok) vex_http_bytes_release(F->result.all.value);
  else if (F->result.all.error.payload) vex_apart_release_text(F->result.all.error.payload);
}
static vex_Frame *vex_tcp_receiving(vex_TcpConnection c, int what, int64_t length, int64_t byte, vex_Duration limit) {
  vex_F_tcp_receive *F = vex_frame_new(sizeof *F, vex_tcp_receive_step, vex_tcp_receive_cancel);
  F->c = vex_http_share(c);
  F->what = what;
  F->length = length;
  F->byte = byte;
  F->limit = vex_Duration_total(limit);
  F->until = vex_sleep_until(F->limit);
  return &F->frame;
}
__attribute__((unused)) static vex_Frame *vex_TcpConnection_receive(vex_TcpConnection c, vex_Duration limit) { return vex_tcp_receiving(c, VEX_TCP_SOME, 0, 0, limit); }
__attribute__((unused)) static vex_Frame *vex_TcpConnection_receive_exactly(vex_TcpConnection c, int64_t length, vex_Duration limit) { return vex_tcp_receiving(c, VEX_TCP_EXACTLY, length, 0, limit); }
__attribute__((unused)) static vex_Frame *vex_TcpConnection_receive_until(vex_TcpConnection c, int64_t byte, vex_Duration limit, vex_FileSize max) {
  return vex_tcp_receiving(c, VEX_TCP_UNTIL, vex_FileSize_total(max), byte, limit);
}

/* connection.secure(tls =, within =): the descriptor goes to the connection it gives, made, so
   nobody can send in plain text on it by mistake, whether TLS starts or not. */
typedef struct { vex_Frame frame; Result_TcpConnection_Error result; vex_TcpConnection c, made; vex_Tls tls; int64_t limit, until; } vex_F_tcp_secure;
static void vex_tcp_secure_leave(vex_F_tcp_secure *F) {
  vex_TcpConnection c = F->c;
  /* Still there: TLS did not start. */
  if (F->made) {
    vex_tcp_release(F->made);
    vex_apart_release_text(c->why);
    c->why = vex_concat(1, "TLS did not start on this connection, so it was closed.");
    F->made = 0;
  }
  if (F->tls.trust && vex_drop(F->tls.trust)) F->tls.trust->end(F->tls.trust);
  F->c = 0;
  vex_tcp_release(c);
}
static int vex_tcp_secure_failed(vex_F_tcp_secure *F, VexError error) {
  F->result = (Result_TcpConnection_Error){ 0, 0, error };
  vex_tcp_secure_leave(F);
  return VEX_DONE;
}
static int vex_tcp_secure_step(vex_Frame *f) {
  vex_F_tcp_secure *F = (vex_F_tcp_secure *)f;
  vex_TcpConnection c = F->c;
  VexError error = vex_error_of(0);
  if (F->frame.state == 0) {
    if (c->why) return vex_tcp_secure_failed(F, vex_tcp_gone(c));
    if (c->receiving || c->sending) return vex_tcp_secure_failed(F, vex_tcp_error(VEX_KIND_ConnectionBusyError, "Another task sends or receives on this connection, so TLS cannot start."));
    int early = c->length > 0;
    F->made = vex_tcp_new(c->wire, vex_apart_share(c->host));
    c->wire = vex_wire_of(-1);
    vex_tcp_forget(c);
    c->ended = 0;
    vex_tcp_cut(c, vex_concat(1, "TLS started on this connection: use the one that secure gives."));
    F->frame.state = 1;
    if (F->made->wire.link) return vex_tcp_secure_failed(F, vex_tcp_error(VEX_KIND_TlsProtocolError, "This connection uses TLS already."));
    if (early) return vex_tcp_secure_failed(F, vex_tcp_error(VEX_KIND_TlsProtocolError, VEX_TLS_EARLY));
  }
  if (vex_wire_secure(&F->made->wire, F->tls, F->made->host, F->limit, F->until, &error) == VEX_WAIT) return VEX_WAIT;
  if (error.kind) return vex_tcp_secure_failed(F, error);
  F->result = (Result_TcpConnection_Error){ .ok = 1, .value = F->made };
  F->made = 0;
  vex_tcp_secure_leave(F);
  return VEX_DONE;
}
static void vex_tcp_secure_cancel(vex_Frame *f) {
  vex_F_tcp_secure *F = (vex_F_tcp_secure *)f;
  if (F->c) vex_tcp_secure_leave(F);
  else vex_tcp_result_drop(F->result.ok, F->result.value, F->result.error);
}
__attribute__((unused)) static vex_Frame *vex_TcpConnection_secure(vex_TcpConnection c, vex_Tls tls, vex_Duration limit) {
  vex_F_tcp_secure *F = vex_frame_new(sizeof *F, vex_tcp_secure_step, vex_tcp_secure_cancel);
  F->c = vex_http_share(c);
  if (tls.trust) vex_apart_retain(tls.trust);
  F->tls = tls;
  F->limit = vex_Duration_total(limit);
  F->until = vex_sleep_until(F->limit);
  return &F->frame;
}
