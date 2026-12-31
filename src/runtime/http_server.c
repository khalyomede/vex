/* HTTP: the server, HttpServer.serve, and its connections.
   Needs: http.c, http_bodies.c, tasks.c, spawn.c, loop.c (cancelling a task), clock.c, memory.c,
   out_of_memory.c. */
#include "http_bodies.c"


/* The server. */
struct vex_Serve {
  vex_Frame frame;
  Result_Nothing_Error result;
  vex_HttpServer settings;
  vex_Stop stop;
  vex_AsyncFn_HttpRequest_to_HttpResponse handler;
  int fd, stopping, on_signal;
  int64_t deadline; /* once stopping: when the requests still answered are cancelled */
  VexError failed;  /* why it could not listen */
  vex_Task *task;
  vex_Conn *conns;
  int64_t count;
  vex_Conn *idle, *idle_last; /* those waiting for their client to send a request, the longest first */
  int held;         /* it is full, and waits for one to end, or to be idle for long enough */
  vex_Serve *stop_next;
  vex_Serve *signal_next; /* among the servers stopped by a signal */
};
static vex_Serve *vex_signal_serves = 0;
static void vex_http_signal_drain(void);
struct vex_Conn {
  vex_Frame frame;
  int result;
  vex_Serve *server;
  vex_Conn *before, *after;
  vex_Conn *idle_before, *idle_after;
  int64_t since; /* when it started waiting for this request */
  vex_Task *task;
  int fd, idle, closing, linger, keep, is_head;
  int busy;  /* how many reads, writes and requests since it last waited: see vex_conn_yield */
  char *in;  /* what was read and not used yet, len bytes from at: malloc(3), the loop's own */
  size_t at, len, cap;
  size_t seen;  /* how many of them do not end a head */
  int64_t until;
  int method;
  const char *path;
  vex_Map query;
  vex_Map headers;
  vex_Body body;
  char *out;
  size_t out_len, out_at, out_cap;
  int minor;
  char *why;  /* why a request is not let in, until the server answered it */
  vex_HttpRequest asked;  /* the request, when it asks to upgrade the connection */
  struct vex_WsCell *ws;  /* what the connection became */
};
/* A connection, a client's or the program's own: what is written goes at once, without
   waiting for more. */
static void vex_http_connection(int fd) {
  int one = 1;
  vex_nonblocking(fd);
  setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
}
/* Listens on every address of the machine, IPv6 and IPv4 when it can. */
static VexError vex_http_listen(int64_t port, int *out) {
  int one = 1, zero = 0, fd = socket(AF_INET6, SOCK_STREAM, 0), code = 0;
  if (fd >= 0) {
    struct sockaddr_in6 a;
    memset(&a, 0, sizeof a);
    a.sin6_family = AF_INET6;
    a.sin6_port = htons((uint16_t)port);
    a.sin6_addr = in6addr_any;
    setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &zero, sizeof zero);
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    if (bind(fd, (struct sockaddr *)&a, sizeof a) != 0) {
      code = errno;
      close(fd);
      fd = -1;
    }
  }
  if (fd < 0 && code != EADDRINUSE && code != EACCES && code != EPERM) {
    fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return vex_error_of(VEX_KIND_AddressError);
    struct sockaddr_in a;
    memset(&a, 0, sizeof a);
    a.sin_family = AF_INET;
    a.sin_port = htons((uint16_t)port);
    a.sin_addr.s_addr = htonl(INADDR_ANY);
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    if (bind(fd, (struct sockaddr *)&a, sizeof a) != 0) {
      code = errno;
      close(fd);
      fd = -1;
    }
  }
  if (fd < 0)
    return vex_error_of(code == EADDRINUSE ? VEX_KIND_PortInUseError : code == EACCES || code == EPERM ? VEX_KIND_PortPermissionError : VEX_KIND_AddressError);
  if (listen(fd, 4096) != 0) {
    code = errno;
    close(fd);
    return vex_error_of(code == EADDRINUSE ? VEX_KIND_PortInUseError : VEX_KIND_AddressError);
  }
  vex_nonblocking(fd);
  *out = fd;
  return vex_error_of(0);
}
static void vex_serve_unlist(vex_Serve *S) {
  for (vex_Serve **p = &S->stop->servers; *p; p = &(*p)->stop_next)
    if (*p == S) {
      *p = S->stop_next;
      break;
    }
}
__attribute__((cold)) static void vex_serve_end(vex_Serve *S) {
  if (S->fd >= 0) {
    vex_serve_unlist(S);
    close(S->fd);
    S->fd = -1;
  }
  if (S->on_signal) {
    S->on_signal = 0;
    for (vex_Serve **p = &vex_signal_serves; *p; p = &(*p)->signal_next)
      if (*p == S) {
        *p = S->signal_next;
        break;
      }
    vex_drained();
  }
  if (S->stop) vex_http_stop_release(S->stop);
  S->stop = 0;
  if (S->settings) vex_http_server_release(S->settings);
  S->settings = 0;
  vex_release_env(S->handler.env);
  S->handler.env = 0;
}
static int vex_conn_step(vex_Frame *f);
static void vex_conn_cancel(vex_Frame *f);
static void vex_conn_ws_handled(vex_Frame *f, vex_Task *t) { vex_ws_hooks.handled(((vex_Conn *)f)->ws, t); }
static const vex_FrameKind vex_conn_kind = { vex_conn_step, vex_conn_cancel, vex_conn_ws_handled };
static void vex_conn_start(vex_Serve *S, int fd) {
  vex_http_connection(fd);
  vex_Conn *c = vex_frame_of(sizeof *c, &vex_conn_kind);
  c->server = S;
  c->fd = fd;
  c->after = S->conns;
  if (S->conns) S->conns->before = c;
  S->conns = c;
  S->count++;
  c->task = vex_spawn(&c->frame);
  c->task->life = VEX_DETACHED;
}
/* A connection starts waiting for its client to send a request, or no longer does. */
static void vex_conn_idle(vex_Conn *c) {
  vex_Serve *S = c->server;
  if (S->held && !S->idle) vex_wait_cut(S->task);
  c->idle = 1;
  c->idle_after = 0;
  c->idle_before = S->idle_last;
  if (S->idle_last) S->idle_last->idle_after = c;
  else S->idle = c;
  S->idle_last = c;
}
static void vex_conn_not_idle(vex_Conn *c) {
  vex_Serve *S = c->server;
  if (!c->idle) return;
  c->idle = 0;
  if (c->idle_before) c->idle_before->idle_after = c->idle_after;
  else S->idle = c->idle_after;
  if (c->idle_after) c->idle_after->idle_before = c->idle_before;
  else S->idle_last = c->idle_before;
}
/* Makes room for one more connection, which waits to be accepted: the one that waited
   longest for its client to send a request is closed, as HTTP lets a server do, and its
   client connects again. One that waits since less than this many microseconds is kept, as
   its request may be on its way; so is one whose request just came. Gives 0 when there is
   none to close. */
#define VEX_IDLE_LEAST 100000
static int vex_serve_room(vex_Serve *S) {
  int64_t now = S->idle ? vex_now() : 0;
  for (vex_Conn *c; (c = S->idle) && c->since + VEX_IDLE_LEAST <= now;) {
    char byte;
    vex_conn_not_idle(c);
    if (recv(c->fd, &byte, 1, MSG_PEEK) > 0) continue;
    vex_Task *t = c->task;
    vex_cancel_task(t);
    vex_task_free(t);
    return 1;
  }
  return 0;
}
/* The server is full: it waits until a connection ends, or can be closed, or until a time. */
static int vex_serve_hold(vex_Serve *S, int64_t until) {
  S->held = 1;
  if (S->idle && S->idle->since + VEX_IDLE_LEAST < until) until = S->idle->since + VEX_IDLE_LEAST;
  return vex_wait_until(until);
}
/* It listens as soon as serve is called, so a test can spawn it then send it requests at
   once. Each connection's task is owned by this frame: a stopped program cancels them with it. */
__attribute__((cold)) static int vex_serve_step(vex_Frame *f) {
  vex_Serve *S = (vex_Serve *)f;
  switch (S->frame.state) {
  case 0:
    S->task = vex_running;
    if (S->fd < 0) {
      S->result = (Result_Nothing_Error){ 0, 0, S->failed };
      vex_serve_end(S);
      return VEX_DONE;
    }
    S->frame.state = 1;
  /* fallthrough */
  case 1:
    S->held = 0;
    for (int n = 0; !S->stop->fired; n++) {
      if (n == 64) return vex_wait_fd(S->fd, POLLIN);
      if (S->count >= S->settings->connections) {
        /* No connection is closed until another one needs its place. */
        if (!vex_fd_ready(S->fd, POLLIN)) return vex_wait_fd(S->fd, POLLIN);
        if (!vex_serve_room(S)) return vex_serve_hold(S, INT64_MAX);
      }
      int fd = accept(S->fd, 0, 0);
      if (fd >= 0) {
        vex_conn_start(S, fd);
        continue;
      }
      if (errno == EINTR || errno == ECONNABORTED) continue;
      if (errno == EAGAIN || errno == EWOULDBLOCK) return vex_wait_fd(S->fd, POLLIN);
      /* Out of descriptors, it is full too, but others than its connections may give some
         back. After another failure, it also tries again a little later, not at once. */
      if (errno != EMFILE && errno != ENFILE) return vex_wait_until(vex_sleep_until(100000));
      if (!vex_serve_room(S)) return vex_serve_hold(S, vex_sleep_until(100000));
    }
    vex_serve_unlist(S);
    close(S->fd);
    S->fd = -1;
    S->stopping = 1;
    S->deadline = vex_sleep_until(S->settings->stop_limit);
    for (vex_Conn *c = S->conns; c; c = c->after)
      if (c->idle) vex_wait_cut(c->task);
      else if (c->ws) vex_ws_hooks.stopping(c->ws);
    S->frame.state = 2;
  /* fallthrough */
  case 2:
    /* The requests being answered have until stop_timeout; each connection ending wakes it. */
    if (S->count && vex_now() < S->deadline) return vex_wait_until(S->deadline);
    /* Then those left are cancelled, like a stopped program cancels its tasks. */
    while (S->conns) {
      vex_Task *t = S->conns->task;
      vex_cancel_task(t);
      vex_task_free(t);
    }
    S->result = (Result_Nothing_Error){ 1, 0, (VexError){ 0, 0, 0 } };
    vex_serve_end(S);
    return VEX_DONE;
  }
  return VEX_DONE;
}
static void vex_serve_cancel(vex_Frame *f) { vex_serve_end((vex_Serve *)f); }
static void vex_conn_ended(vex_Frame *f, vex_Task *t);
static const vex_FrameKind vex_serve_kind = { vex_serve_step, vex_serve_cancel, vex_conn_ended };
__attribute__((unused)) static vex_Frame *vex_HttpServer_serve(vex_HttpServer settings, vex_Stop stop, vex_AsyncFn_HttpRequest_to_HttpResponse handler) {
  vex_Serve *S = vex_frame_of(sizeof *S, &vex_serve_kind);
  S->settings = vex_http_share(settings);
  S->stop = vex_http_share(stop);
  S->handler = handler;
  S->handler.env = vex_share_env(handler.env);
  S->fd = -1;
  S->failed = vex_http_listen(settings->port, &S->fd);
  if (S->fd >= 0) {
    S->stop_next = stop->servers;
    stop->servers = S;
    if (stop->on_signal) {
      S->on_signal = 1;
      S->signal_next = vex_signal_serves;
      vex_signal_serves = S;
      vex_draining++;
      vex_signal_drain = vex_http_signal_drain;
    }
  }
  return &S->frame;
}
/* stop.now(): each server serving until it stops; once is enough. */
static void vex_http_stop_fire(vex_Stop s) {
  if (s->fired) return;
  s->fired = 1;
  for (vex_Serve *S = s->servers; S; S = S->stop_next)
    if (S->task) vex_wait_cut(S->task);
}
__attribute__((unused)) static int vex_Stop_now(vex_Stop s) {
  vex_http_stop_fire(s);
  return 0;
}
/* A signal: each server stopped by one stops. */
__attribute__((cold)) static void vex_http_signal_drain(void) {
  for (vex_Serve *S = vex_signal_serves; S; S = S->signal_next)
    if (S->stop) vex_http_stop_fire(S->stop);
}

/* A connection. */
static void vex_conn_request_drop(vex_Conn *c) {
  if (c->path) vex_apart_release_text(c->path);
  c->path = 0;
  if (c->query.keys) vex_text_map_release(c->query);
  memset(&c->query, 0, sizeof c->query);
  vex_text_map_release(c->headers);
  memset(&c->headers, 0, sizeof c->headers);
  vex_body_drop(&c->body);
}
__attribute__((cold)) static void vex_conn_free(vex_Conn *c) {
  if (c->ws) vex_ws_hooks.end(c->ws);
  c->ws = 0;
  if (c->asked) vex_http_request_release(c->asked);
  c->asked = 0;
  if (c->fd >= 0) close(c->fd);
  c->fd = -1;
  vex_conn_request_drop(c);
  free(c->in);
  free(c->out);
  c->in = c->out = 0;
  vex_Serve *S = c->server;
  vex_conn_not_idle(c);
  if (c->before) c->before->after = c->after;
  else S->conns = c->after;
  if (c->after) c->after->before = c->before;
  S->count--;
}
/* A connection's task ended: its frame and itself are freed; the server waits for its last
   one, or for the first one when it is full. */
__attribute__((cold)) static void vex_conn_ended(vex_Frame *f, vex_Task *t) {
  vex_Serve *S = (vex_Serve *)f;
  vex_free(t->frame);
  vex_task_free(t);
  if (S->stopping ? S->count == 0 : S->held) vex_wait_cut(S->task);
}
static void vex_conn_cancel(vex_Frame *f) { vex_conn_free((vex_Conn *)f); }
/* As much as is ever read before it is used: a head too large, and what one read brings
   after a body. */
#define VEX_CONN_IN_MAX (VEX_HTTP_HEAD_MAX + 1024)
static void vex_conn_room(vex_Conn *c, size_t cap) {
  c->in = vex_realloc(c->in, cap);
  c->cap = cap;
}
/* Reads what is there, after what was not used yet, moved to the front: >0 read, 0 the
   client closed, -1 nothing yet, -2 failed. */
static int vex_conn_read(vex_Conn *c) {
  if (c->at) memmove(c->in, c->in + c->at, c->len);
  c->at = 0;
  if (c->len == c->cap) vex_conn_room(c, c->cap ? VEX_CONN_IN_MAX : 4096);
  ssize_t n = read(c->fd, c->in + c->len, c->cap - c->len);
  if (n > 0) {
    c->len += (size_t)n;
    return 1;
  }
  if (n == 0) return 0;
  return vex_try_later() ? -1 : -2;
}
/* The first n bytes were used. */
static void vex_conn_drop_front(vex_Conn *c, size_t n) {
  c->at += n;
  c->len -= n;
  c->seen = 0;
}
/* Gives the other tasks a turn: after VEX_CONN_BUSY reads, writes or requests without a
   wait, since a client that always sends more, or always takes more, would never let them
   run. It then goes on at its state. */
#define VEX_CONN_BUSY 16
__attribute__((noinline)) static int vex_conn_yield(vex_Conn *c) {
  c->busy = 0;
  vex_ready_push(vex_running);
  return VEX_WAIT;
}
static int vex_conn_wait(vex_Conn *c, short events) {
  c->busy = 0;
  return vex_wait_fd_until(c->fd, events, c->until);
}
static void vex_conn_out_add(vex_Conn *c, const char *s, size_t n) {
  c->out = vex_grow(c->out, &c->out_cap, c->out_len + n, 512, 1);
  memcpy(c->out + c->out_len, s, n);
  c->out_len += n;
}
static void vex_conn_out_text(vex_Conn *c, const char *s) { vex_conn_out_add(c, s, strlen(s)); }
static void vex_conn_out_headers(vex_Conn *c, vex_Map headers) {
  for (int64_t i = 0; i < headers.length; i++) {
    vex_conn_out_text(c, ((const char **)headers.keys)[i]);
    vex_conn_out_add(c, ": ", 2);
    vex_conn_out_text(c, ((const char **)headers.values)[i]);
    vex_conn_out_add(c, "\r\n", 2);
  }
}
/* The response, written to c->out. */
static void vex_conn_write(vex_Conn *c, int status, vex_Map headers, const char *body, size_t n) {
  char line[96];
  time_t now = time(0);
  struct tm g;
  gmtime_r(&now, &g);
  c->out_len = 0;
  snprintf(line, sizeof line, "HTTP/1.1 %d %s\r\n", vex_http_codes[status], vex_http_reasons[status]);
  vex_conn_out_text(c, line);
  vex_conn_out_headers(c, headers);
  int code = vex_http_codes[status], empty = code == 204 || code == 304;
  if (code == 205) n = 0;
  if (!empty) {
    snprintf(line, sizeof line, "content-length: %zu\r\n", n);
    vex_conn_out_text(c, line);
  }
  strftime(line, sizeof line, "date: %a, %d %b %Y %H:%M:%S GMT\r\n", &g);
  vex_conn_out_text(c, line);
  if (c->closing) vex_conn_out_text(c, "connection: close\r\n");
  vex_conn_out_add(c, "\r\n", 2);
  if (!empty && !c->is_head) vex_conn_out_add(c, body, n);
}
/* Whether a list of tokens, like a Connection header, holds this one, in any case. */
static int vex_http_has_token(const char *list, const char *token) {
  size_t n = strlen(token);
  for (const char *p = list; *p;) {
    while (*p == ' ' || *p == '\t' || *p == ',') p++;
    const char *e = p;
    while (*e && *e != ',') e++;
    const char *t = e;
    while (t > p && (t[-1] == ' ' || t[-1] == '\t')) t--;
    if ((size_t)(t - p) == n && strncasecmp(p, token, n) == 0) return 1;
    p = e;
  }
  return 0;
}
/* Whether a page of this origin is let in: one of the list has its scheme, its host and its
   port. A browser writes nothing after them, and "null" for a page with no site. */
static int vex_origin_ok(vex_List_Url origins, const vex_UrlParts *page) {
  size_t n = (size_t)(page->host_end - page->host);
  for (int64_t i = 0; i < origins.length; i++) {
    vex_UrlParts p;
    if (!vex_url_parts(((vex_T_Url *)origins.items)[i].f_value, &p)) continue;
    if (p.scheme == page->scheme && p.port == page->port && (size_t)(p.host_end - p.host) == n && strncasecmp(p.host, page->host, n) == 0) return 1;
  }
  return 0;
}
/* Whether every site can use a path: it starts with one of the list. One that has a "." or a ".."
   between two "/" never is, even when they are those of a value, written %2F: it leads somewhere
   else than it says. A UrlPath writes both %2E when they are a whole segment. */
static int vex_path_open(vex_List_UrlPath open, const char *path) {
  if (!open.length) return 0;
  for (const char *p = path; *p;) {
    int dots = 0, others = 0;
    for (p += *p == '/' ? 1 : 3; *p && *p != '/' && strncmp(p, "%2F", 3) != 0;) {
      int written = strncmp(p, "%2E", 3) == 0;
      if (written || *p == '.') dots++;
      else others = 1;
      p += written ? 3 : 1;
    }
    if (!others && (dots == 1 || dots == 2)) return 0;
  }
  for (int64_t i = 0; i < open.length; i++)
    if (vex_UrlPath_starts_with((vex_T_UrlPath){ path }, ((vex_T_UrlPath *)open.items)[i])) return 1;
  return 0;
}
/* Why a request is not let in, to free, or 0 when it is: any site can make the browser of its
   visitor send a POST, a PUT, a PATCH, a DELETE or what opens a WebSocket, with the cookies of
   the visitor. Browsers then say which site it is, and programs say nothing. */
static char *vex_from_elsewhere(vex_Conn *c) {
  const char *origin = vex_text_map_of(c->headers, "origin"), *upgrade = vex_text_map_of(c->headers, "upgrade");
  const char *method = vex_http_method_names[c->method];
  if (!origin || !*origin || vex_path_open(c->server->settings->open, c->path)) return 0;
  int changes = strcmp(method, "GET") != 0 && strcmp(method, "HEAD") != 0 && strcmp(method, "OPTIONS") != 0;
  if (!changes && !(upgrade && vex_http_has_token(upgrade, "websocket"))) return 0;
  vex_UrlParts page;
  int is_site = vex_url_parts(origin, &page) && page.scheme <= VEX_URL_HTTPS && !*page.path;
  if (is_site && vex_origin_ok(c->server->settings->origins, &page)) return 0;
  size_t room = strlen(origin) + 200;
  char *why = vex_malloc(room);
  if (is_site) snprintf(why, room, "This server takes nothing from the pages of %s: this site is not in its origins.", origin);
  else if (strcmp(origin, "null") == 0)
    snprintf(why, room, "This server takes nothing from a page that does not say its site. A page of its own needs the header \"referrer-policy: same-origin\", instead of \"no-referrer\".");
  else snprintf(why, room, "This server takes nothing from this page: its header \"origin\" is not the start of a site's address, like https://example.com.");
  return why;
}
/* An answer of the server itself, after which it closes the connection. */
__attribute__((cold)) static void vex_conn_refuse(vex_Conn *c, int code) {
  vex_conn_request_drop(c);
  c->closing = 1;
  c->linger = 1;
  c->is_head = 0;
  int status = vex_http_status_of(code);
  vex_Map h = vex_http_headers(VEX_HTTP_PLAIN);
  const char *text = c->why ? c->why : vex_http_reasons[status];
  vex_conn_write(c, status, h, text, strlen(text));
  vex_text_map_release(h);
  free(c->why);
  c->why = 0;
}
/* Where the head that starts at p ends, after its empty line: 0 when it is not all in these
   n bytes, all seen then, so none is looked at again when more come. */
static size_t vex_http_head_end(const char *p, size_t n, size_t *seen) {
  for (const char *k = p + *seen; (k = memchr(k, '\n', (size_t)(p + n - k))); k++)
    if (k - p >= 3 && k[-1] == '\r' && k[-2] == '\n' && k[-3] == '\r') return (size_t)(k - p) + 1;
  *seen = n;
  return 0;
}
/* Header lines from p to e, each ending with CRLF, into a new map: 0, or 400. */
static int vex_http_header_lines(const char *p, const char *e, vex_Map *out) {
  *out = vex_text_map_new(16);
  while (p < e) {
    const char *eol = p;
    while (eol + 1 < e && !(eol[0] == '\r' && eol[1] == '\n')) eol++;
    if (eol + 1 >= e) return 400;
    const char *colon = p;
    while (colon < eol && *colon != ':') colon++;
    if (colon == p || colon == eol) return 400;
    for (const char *k = p; k < colon; k++)
      if (!vex_http_token_char((unsigned char)*k)) return 400;
    const char *v = colon + 1, *ve = eol;
    while (v < ve && (*v == ' ' || *v == '\t')) v++;
    while (ve > v && (ve[-1] == ' ' || ve[-1] == '\t')) ve--;
    if (!vex_http_value_ok(v, (size_t)(ve - v))) return 400;
    const char *value = vex_utf8_text(v, (size_t)(ve - v));
    if (!value) return 400;
    vex_http_header_add(out, vex_http_lower(p, (size_t)(colon - p)), value);
    p = eol + 2;
  }
  return 0;
}
/* The request's head, which ends at end: 0 once read, or the status to answer. */
static int vex_conn_head(vex_Conn *c, size_t end) {
  const char *p = c->in + c->at, *e = p + end - 2;
  const char *eol = p;
  while (!(eol[0] == '\r' && eol[1] == '\n')) eol++;
  const char *sp1 = memchr(p, ' ', (size_t)(eol - p));
  if (!sp1 || sp1 == p) return 400;
  const char *sp2 = memchr(sp1 + 1, ' ', (size_t)(eol - sp1 - 1));
  if (!sp2 || sp2 == sp1 + 1 || memchr(sp2 + 1, ' ', (size_t)(eol - sp2 - 1))) return 400;
  for (const char *k = p; k < sp1; k++)
    if (!vex_http_token_char((unsigned char)*k)) return 400;
  size_t vn = (size_t)(eol - sp2 - 1);
  const char *v = sp2 + 1;
  if (vn != 8 || strncmp(v, "HTTP/", 5) != 0 || v[5] < '0' || v[5] > '9' || v[6] != '.' || v[7] < '0' || v[7] > '9') return 400;
  if (v[5] != '1') return 505;
  int minor = v[7] - '0';
  c->method = 0;
  for (int i = 1; i < (int)(sizeof vex_http_method_names / sizeof *vex_http_method_names); i++)
    if (strlen(vex_http_method_names[i]) == (size_t)(sp1 - p) && strncmp(p, vex_http_method_names[i], (size_t)(sp1 - p)) == 0) c->method = i;
  if (!c->method) return 501;
  c->is_head = strcmp(vex_http_method_names[c->method], "HEAD") == 0;
  const char *t = sp1 + 1;
  size_t tn = (size_t)(sp2 - t);
  if (*t != '/') return 400;
  for (size_t i = 0; i < tn; i++)
    if ((unsigned char)t[i] < 33 || (unsigned char)t[i] > 126) return 400;
  if (!vex_http_target(t, tn, &c->path, &c->query)) return 400;
  if (vex_http_header_lines(eol + 2, e, &c->headers)) return 400;
  const char *host = vex_text_map_of(c->headers, "host");
  if (minor >= 1 && (!host || strchr(host, ','))) return 400;
  const char *te = vex_text_map_of(c->headers, "transfer-encoding"), *cl = vex_text_map_of(c->headers, "content-length");
  int chunked = 0;
  int64_t length = 0;
  if (te) {
    if (cl || minor == 0) return 400;
    if (strcasecmp(te, "chunked") != 0) return 501;
    chunked = 1;
  } else if (cl) {
    if (!*cl) return 400;
    for (const char *k = cl; *k; k++) {
      if (*k < '0' || *k > '9') return 400;
      if (length > (INT64_MAX - 9) / 10) return 413;
      length = length * 10 + (*k - '0');
    }
    if (length > c->server->settings->max_body) return 413;
  }
  c->body.request = 1;
  c->body.max = (uint64_t)c->server->settings->max_body;
  c->body.chunked = chunked;
  c->body.left = (uint64_t)length;
  const char *connection = vex_text_map_of(c->headers, "connection");
  c->minor = minor;
  c->keep = minor >= 1 && !(connection && vex_http_has_token(connection, "close"));
  c->why = vex_from_elsewhere(c);
  if (c->why) return 403;
  /* A client asking before it sends its body is told to go on. */
  const char *expect = vex_text_map_of(c->headers, "expect");
  if (expect && strcasecmp(expect, "100-continue") == 0 && minor >= 1 && (chunked || length > 0)) {
    static const char go_on[] = "HTTP/1.1 100 Continue\r\n\r\n";
    ssize_t w = send(c->fd, go_on, sizeof go_on - 1, 0);
    (void)w;
  }
  return 0;
}
/* Reads more of the body: what came after it is kept, for the next request. */
static int vex_conn_body(vex_Conn *c) {
  char after[VEX_HTTP_HEAD_MAX];
  const char *rest, *end;
  vex_Wire wire = vex_wire_of(c->fd);
  int took = vex_body_more(&c->body, &wire, after, sizeof after, &rest, &end);
  if (took == VEX_BODY_WHOLE && rest < end) {
    c->at = 0;
    c->len = (size_t)(end - rest);
    if (c->len > c->cap) vex_conn_room(c, VEX_CONN_IN_MAX);
    memcpy(c->in, rest, c->len);
  }
  return took;
}
/* The request read, given to the handler; the connection keeps nothing of it. */
static vex_HttpRequest vex_conn_request(vex_Conn *c) {
  struct vex_HttpReq *r = vex_alloc(sizeof *r);
  r->method = c->method;
  r->url = 0;
  r->tls.trust = 0;
  r->redirects = 0;
  r->path = c->path;
  r->query = c->query;
  r->headers = c->headers;
  r->body = vex_body_give(&c->body);
  c->path = 0;
  memset(&c->query, 0, sizeof c->query);
  memset(&c->headers, 0, sizeof c->headers);
  return r;
}
/* States: 1 reading a head, 2 a body, 3 the handler answering, 4 writing, 5 reading what
   is left before closing, after an answer of the server itself, 6 a WebSocket. Cold, like
   the other long steps of the server and the client: gcc then writes it small rather than
   fast, in half the time, and the system calls it makes take so much longer than the rest
   that a server answers as many requests. */
__attribute__((cold)) static int vex_conn_step(vex_Frame *f) {
  vex_Conn *c = (vex_Conn *)f;
  vex_Serve *S = c->server;
  int late, r, took = VEX_BODY_MORE;
  size_t end = 0;
  switch (c->frame.state) {
  case 1: goto reading_head;
  case 2: goto reading_body;
  case 3: goto handled;
  case 4: goto writing;
  case 5: goto lingering;
  case 6: goto socket;
  default: break;
  }
next_request:
  c->until = vex_sleep_until(S->settings->header_limit);
  c->since = vex_clock;
  c->frame.state = 1;
  if (++c->busy > VEX_CONN_BUSY) return vex_conn_yield(c);
reading_head:
  late = vex_took_too_long();
  for (;;) {
    /* Empty lines before a request are dropped. */
    size_t skip = 0;
    while (skip < c->len && (c->in[c->at + skip] == '\r' || c->in[c->at + skip] == '\n')) skip++;
    if (skip) vex_conn_drop_front(c, skip);
    if (c->len) vex_conn_not_idle(c);
    end = c->len ? vex_http_head_end(c->in + c->at, c->len, &c->seen) : 0;
    if (end) break;
    if (c->len > VEX_HTTP_HEAD_MAX) {
      vex_conn_refuse(c, 431);
      goto write;
    }
    if (late || (S->stopping && c->len == 0)) {
      if (c->len == 0) goto close;
      vex_conn_refuse(c, 408);
      goto write;
    }
    if (++c->busy > VEX_CONN_BUSY) {
      late = vex_now() >= c->until;
      if (!late) return vex_conn_yield(c);
      continue;
    }
    r = vex_conn_read(c);
    if (r == 0 || r == -2) goto close;
    if (r == -1) {
      if (!c->len && !c->idle) vex_conn_idle(c);
      return vex_conn_wait(c, POLLIN);
    }
  }
  if (end > VEX_HTTP_HEAD_MAX + 2) {
    vex_conn_refuse(c, 431);
    goto write;
  }
  r = vex_conn_head(c, end);
  if (r) {
    vex_conn_refuse(c, r);
    goto write;
  }
  vex_conn_drop_front(c, end);
  c->until = vex_sleep_until(S->settings->header_limit);
  c->frame.state = 2;
  {
    const char *came = c->in + c->at, *from = came;
    took = vex_body_start(&c->body, &from, came + c->len);
    vex_conn_drop_front(c, (size_t)(from - came));
  }
reading_body:
  late = vex_took_too_long();
  while (took != VEX_BODY_WHOLE) {
    if (took == VEX_BODY_CUT) goto close;
    if (took == VEX_BODY_LATER && !late) return vex_conn_wait(c, POLLIN);
    if (took == VEX_BODY_MORE && ++c->busy > VEX_CONN_BUSY) {
      late = vex_now() >= c->until;
      if (!late) return vex_conn_yield(c);
      took = VEX_BODY_LATER;
    }
    if (took != VEX_BODY_MORE) {
      vex_conn_refuse(c, took == VEX_BODY_BAD ? 400 : took == VEX_BODY_LARGE ? 413 : 408);
      goto write;
    }
    took = vex_conn_body(c);
  }
  c->frame.state = 3;
  {
    int upgrades = vex_text_map_of(c->headers, "upgrade") != 0;
    vex_HttpRequest request = vex_conn_request(c);
    if (upgrades) c->asked = vex_http_share(request);
    vex_callee = S->handler.fn(S->handler.env, request);
    vex_http_request_release(request);
  }
  return VEX_CALL;
handled: {
  vex_HttpResponse response = ((vex_http_A *)vex_callee)->result;
  vex_free(vex_callee);
  c->closing = !c->keep || S->stopping;
  if (response->open) vex_ws_hooks.upgrade(c, response);
  else if (response->broken) {
    vex_Map h = vex_http_headers(0);
    vex_conn_write(c, vex_http_status_of(500), h, "", 0);
    vex_text_map_release(h);
  } else vex_conn_write(c, response->status, response->headers, (const char *)response->body.items, (size_t)response->body.length);
  vex_http_response_release(response);
  if (c->asked) vex_http_request_release(c->asked);
  c->asked = 0;
}
write:
  c->out_at = 0;
  c->frame.state = 4;
  c->until = vex_sleep_until(S->settings->header_limit);
writing:
  if (vex_took_too_long()) goto close;
  while (c->out_at < c->out_len) {
    ssize_t n = send(c->fd, c->out + c->out_at, c->out_len - c->out_at, 0);
    if (n > 0) {
      c->out_at += (size_t)n;
      c->until = vex_sleep_until(S->settings->header_limit);
      if (c->out_at < c->out_len && ++c->busy > VEX_CONN_BUSY) return vex_conn_yield(c);
      continue;
    }
    if (n < 0 && vex_try_later()) return vex_conn_wait(c, POLLOUT);
    goto close;
  }
  c->out_len = c->out_at = 0;
  /* The room of a large response is not kept while the client asks for nothing. */
  if (c->out_cap > VEX_HTTP_HEAD_MAX) {
    free(c->out);
    c->out = 0;
    c->out_cap = 0;
  }
  if (c->ws) {
    vex_ws_hooks.take(c);
    c->frame.state = 6;
    goto socket;
  }
  if (!c->closing) goto next_request;
  if (!c->linger) goto close;
  /* What the client still sends is read and dropped for a moment, so closing does not
     reset the connection before it read the answer. */
  shutdown(c->fd, SHUT_WR);
  c->until = vex_sleep_until(1000000);
  c->frame.state = 5;
lingering:
  for (;;) {
    char junk[VEX_HTTP_HEAD_MAX];
    if (vex_took_too_long()) goto close;
    ssize_t n = read(c->fd, junk, sizeof junk);
    if (n > 0 && ++c->busy <= VEX_CONN_BUSY) continue;
    if (n > 0 && vex_now() < c->until) return vex_conn_yield(c);
    if (n < 0 && vex_try_later()) return vex_conn_wait(c, POLLIN);
    goto close;
  }
socket:
  r = vex_ws_hooks.run(c->ws);
  if (r != VEX_DONE) return r;
close:
  vex_conn_free(c);
  return VEX_DONE;
}
