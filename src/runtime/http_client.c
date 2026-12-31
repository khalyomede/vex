/* HTTP: a client making its connection safe for https://, reading the head of an answer, then
   HttpRequest.send(within =), which follows redirects when it is asked to.
   WebSocketRequest.open, in websocket_client.c, connects and reads that head the same way.
   Needs: connecting.c, http.c, http_bodies.c, http_server.c (the lines of a head), tls_tasks.c,
   clock.c, memory.c, out_of_memory.c. */
#include "connecting.c"


/* TLS on a connection, as vex_wire_read and vex_wire_write use it. */
static ssize_t vex_wire_said(short *waits, short usual, size_t n, int what) {
  *waits = what == VEX_TLS_TO_READ ? POLLIN : what == VEX_TLS_TO_WRITE ? POLLOUT : usual;
  errno = what == VEX_TLS_TO_READ || what == VEX_TLS_TO_WRITE ? EAGAIN : ECONNRESET;
  return what == VEX_TLS_DONE || what == VEX_TLS_ENDED ? (ssize_t)n : -1;
}
static ssize_t vex_wire_tls_read(vex_Wire *w, void *into, size_t room) {
  int what;
  size_t n = vex_tls_read(w->link, into, room, &what);
  return vex_wire_said(&w->to_read, POLLIN, n, what);
}
static ssize_t vex_wire_tls_write(vex_Wire *w, const void *from, size_t length) {
  int what;
  size_t n = vex_tls_write(w->link, from, length, &what);
  if (what == VEX_TLS_ENDED) what = vex_tls_failed(VEX_TLS_LOST, "The connection was lost: the other side ended it.");
  return vex_wire_said(&w->to_write, POLLOUT, n, what);
}
/* Makes a connection safe, up to a time: VEX_WAIT, or VEX_DONE, with nothing in *error, or why
   it is not safe. It is called again after each wait. */
static int vex_wire_secure(vex_Wire *w, vex_Tls tls, const char *host, int64_t limit, int64_t until, VexError *error) {
  if (!w->link) {
    vex_tls_hooks.read = vex_wire_tls_read;
    vex_tls_hooks.write = vex_wire_tls_write;
    vex_tls_hooks.shut = vex_tls_shut;
    vex_tls_hooks.end = vex_tls_end;
    if (!vex_tls_secure(&w->link, tls, w->fd, host, error)) return VEX_DONE;
  }
  return vex_tls_secure_step(w->link, w->fd, limit, until, error);
}
/* The error of a kind that a client met. A connection lost is one that TLS says was cut, and
   it just said how. */
static VexError vex_client_error(int kind) {
  return kind == VEX_KIND_ConnectionLostError ? (VexError){ kind, 0, (void *)vex_concat(1, vex_tls_why) } : vex_error_of(kind);
}

/* The head of an answer: its status line and its headers, up to the empty line after
   them, as they come. A server may send interim answers (1xx) before the real one, like 103
   Early Hints: they are skipped, and count in the size a head may have, so a server cannot
   send them without end. */
#define VEX_ANSWER_HEAD_MAX 65536
#define VEX_ANSWER_LINES_MAX 256
typedef struct { char *in; size_t len, cap, seen, skipped; } vex_Answer;
/* The status code of a status line, or 0 when it is not one of HTTP/1.x. */
static int vex_answer_code(const char *p) {
  const char *eol = p;
  while (!(eol[0] == '\r' && eol[1] == '\n')) eol++;
  if (eol - p < 12 || strncmp(p, "HTTP/1.", 7) != 0 || p[8] != ' ' || p[9] < '1' || p[9] > '5' || p[10] < '0' || p[10] > '9' || p[11] < '0' || p[11] > '9' ||
      (eol - p > 12 && p[12] != ' '))
    return 0;
  return (p[9] - '0') * 100 + (p[10] - '0') * 10 + (p[11] - '0');
}
/* Reads the head of an answer: where it ends in a->in, with its code, or 0 when it is not
   all there, or with *kind, when it never will be. upgrade: a 101 was asked for. */
static size_t vex_answer_read(vex_Answer *a, vex_Wire *wire, size_t max, int upgrade, int *code, int *kind) {
  *kind = 0;
  for (;;) {
    size_t end = a->len ? vex_http_head_end(a->in, a->len, &a->seen) : 0;
    if (a->skipped + (end ? end - 1 : a->len) >= max) break;
    if (end) {
      *code = vex_answer_code(a->in);
      if (*code >= 200 || (*code == 101 && upgrade)) return end;
      if (*code < 100 || *code == 101) break;
      a->skipped += end;
      a->len -= end;
      a->seen = 0;
      memmove(a->in, a->in + end, a->len);
      continue;
    }
    a->in = vex_grow(a->in, &a->cap, a->len + 1, 4096, 1);
    ssize_t n = vex_wire_read(wire, a->in + a->len, a->cap - a->len);
    if (n > 0) {
      a->len += (size_t)n;
      continue;
    }
    if (n < 0 && vex_try_later()) return 0;
    if (n < 0 && wire->link) *kind = VEX_KIND_ConnectionLostError;
    else if (a->len || a->skipped) break;
    else *kind = VEX_KIND_ConnectionResetError;
    return 0;
  }
  *kind = VEX_KIND_InvalidResponseError;
  return 0;
}
/* The headers of a head which ends at end: 0 when they are not valid, or more than
   VEX_ANSWER_LINES_MAX. */
static int vex_answer_headers(const char *head, size_t end, vex_Map *out) {
  const char *p = head, *e = head + end - 2;
  int lines = 0;
  while (!(p[0] == '\r' && p[1] == '\n')) p++;
  p += 2;
  for (const char *k = p; k < e; k = (const char *)memchr(k, '\n', (size_t)(e - k)) + 1)
    if (++lines > VEX_ANSWER_LINES_MAX) return 0;
  if (!vex_http_header_lines(p, e, out)) return 1;
  vex_text_map_release(*out);
  return 0;
}

/* Redirects. A path without its "." and "..", in place: how long it is then. */
static size_t vex_http_no_dots(char *path, size_t n) {
  size_t out = 0;
  for (size_t i = 0, e; i < n; i = e) {
    for (e = i + 1; e < n && path[e] != '/'; e++) {}
    size_t k = e - i - 1;
    int up = k == 2 && path[i + 1] == '.' && path[i + 2] == '.';
    if (up) while (out && path[--out] != '/') {}
    if (!up && !(k == 1 && path[i + 1] == '.')) {
      memmove(path + out, path + i, e - i);
      out += e - i;
    } else if (e == n) path[out++] = '/';
  }
  return out;
}
/* The URL that a location header says, read from the URL that gave it (RFC 3986, 5.2): a whole
   one, or only its end, like "/books". What follows a "#" is not for servers. */
static const char *vex_http_located(const char *from, const char *to) {
  size_t n = strcspn(to, "#");
  if (to[strcspn(to, ":/?#")] == ':') return vex_string_part(to, n);
  size_t scheme = strcspn(from, ":") + 1, host = scheme + 2 + strcspn(from + scheme + 2, "/?#");
  size_t path = host + strcspn(from + host, "?#"), query = path + strcspn(from + path, "#"), keep;
  if (n == 0) keep = query;
  else if (to[0] == '?') keep = path;
  else if (to[0] == '/') keep = n > 1 && to[1] == '/' ? scheme : host;
  else for (keep = path; keep > host && from[keep - 1] != '/'; keep--) {}
  int bare = n && keep == host && to[0] != '/' && to[0] != '?';
  char *url = vex_alloc(keep + (size_t)bare + n + 1);
  memcpy(url, from, keep);
  if (bare) url[keep] = '/';
  memcpy(url + keep + bare, to, n);
  size_t length = keep + (size_t)bare + n;
  url[length] = 0;
  host = scheme + 2 + strcspn(url + scheme + 2, "/?");
  path = host + strcspn(url + host, "?");
  size_t left = host + vex_http_no_dots(url + host, path - host);
  memmove(url + left, url + path, length - path + 1);
  return url;
}

/* request.send(within =, max_body_size =). */
typedef struct {
  vex_Frame frame;
  Result_HttpResponse_Error result;
  vex_HttpRequest request;
  vex_Dial dial;
  vex_Wire wire;
  int is_head;
  const char *url;       /* what is asked: the request's own URL, then where it is redirected to */
  vex_Address to;        /* its address */
  int bare;              /* the request was turned into a GET, without its body */
  int64_t followed;      /* how many redirects were followed */
  int64_t limit, until;
  char *out;             /* the head of the request; its body is sent from its own block */
  size_t out_len, sent;
  vex_Answer answer;
  int status;
  vex_Map headers;
  vex_Body body;         /* its max is set from the start */
} vex_Fetch;
/* The request was sent: nothing of it is kept while waiting for the answer. */
static void vex_fetch_forget(vex_Fetch *F) {
  free(F->out);
  F->out = 0;
  if (F->request) vex_http_request_release(F->request);
  F->request = 0;
}
/* Where it is sent is left. */
static void vex_fetch_leave(vex_Fetch *F) {
  vex_wire_close(&F->wire);
  free(F->out);
  free(F->answer.in);
  F->out = 0;
  memset(&F->answer, 0, sizeof F->answer);
  if (F->url) vex_apart_release_text(F->url);
  if (F->to.host) vex_address_release(F->to);
  F->url = 0;
  F->to.host = 0;
}
static void vex_fetch_end(vex_Fetch *F) {
  vex_dial_drop(&F->dial);
  vex_fetch_leave(F);
  vex_fetch_forget(F);
  vex_text_map_release(F->headers);
  memset(&F->headers, 0, sizeof F->headers);
  vex_body_drop(&F->body);
}
__attribute__((cold)) static int vex_fetch_failed(vex_Fetch *F, VexError e) {
  F->result = (Result_HttpResponse_Error){ 0, 0, e };
  vex_fetch_end(F);
  return VEX_DONE;
}
__attribute__((cold)) static int vex_fetch_late(vex_Fetch *F) {
  return vex_fetch_failed(F, vex_timeout_error("No response came within", F->limit, "."));
}
/* After a while of reading, or writing, without a pause: the other tasks get a turn, and
   the limit counts, although something always came before it. */
static int vex_fetch_turn(vex_Fetch *F, short events) {
  if (vex_now() >= F->until) return vex_fetch_late(F);
  return vex_wait_fd_until(F->wire.fd, events, F->until);
}
static int vex_fetch_too_large(vex_Fetch *F) {
  char text[96];
  snprintf(text, sizeof text, "The server's answer has a body larger than %llu byte%s.", (unsigned long long)F->body.max, F->body.max == 1 ? "" : "s");
  return vex_fetch_failed(F, (VexError){ VEX_KIND_ResponseTooLargeError, 0, (void *)vex_concat(1, text) });
}
/* The head of the answer ends at end: its headers, then its body, which starts with what
   came after it. */
static int vex_fetch_head(vex_Fetch *F, size_t end, int code) {
  vex_Map headers;
  if (!vex_answer_headers(F->answer.in, end, &headers)) return VEX_BODY_BAD;
  F->headers = headers;
  F->status = vex_http_status_like(code);
  const char *te = vex_text_map_of(headers, "transfer-encoding"), *cl = vex_text_map_of(headers, "content-length");
  vex_Body *B = &F->body;
  if (F->is_head || code == 204 || code == 304) B->left = 0;
  else if (te && strcasecmp(te, "chunked") == 0) B->chunked = 1;
  else if (cl) {
    if (!*cl || cl[strspn(cl, "0123456789")]) return VEX_BODY_BAD;
    /* A size that does not fit is over any limit. */
    for (const char *k = cl; *k; k++) B->left = B->left > UINT64_C(1000000000000000000) ? UINT64_MAX : B->left * 10 + (uint64_t)(*k - '0');
    if (B->left > B->max) return VEX_BODY_LARGE;
  } else {
    /* Until the server closes the connection: one byte over the limit tells that it is. */
    B->to_end = 1;
    B->left = B->max + 1;
  }
  const char *from = F->answer.in + end;
  int took = vex_body_start(B, &from, F->answer.in + F->answer.len);
  free(F->answer.in);
  F->answer.in = 0;
  return took;
}
/* Sends what is left of the request, its head then its body: 1 once it is all sent, 0 when
   the server cannot take more for now. A server that hung up may have answered already, so
   that is not an error here: what it said, if anything, is read. */
static int vex_fetch_send(vex_Fetch *F) {
  vex_Bytes body = F->request->body;
  if (F->bare) body.length = 0;
  size_t all = F->out_len + (size_t)body.length;
  size_t at = F->sent < F->out_len ? 0 : F->sent - F->out_len;
  struct iovec from[2] = { { F->out + F->sent, F->out_len - F->sent }, { body.items + at, (size_t)body.length - at } };
  struct msghdr m;
  memset(&m, 0, sizeof m);
  m.msg_iov = F->sent < F->out_len ? from : from + 1;
  m.msg_iovlen = F->sent < F->out_len && body.length ? 2 : 1;
  /* TLS takes one part at a time. */
  ssize_t n = F->wire.link ? vex_wire_write(&F->wire, m.msg_iov->iov_base, m.msg_iov->iov_len) : sendmsg(F->wire.fd, &m, 0);
  if (n < 0 && vex_try_later()) return 0;
  if (n < 0 && F->wire.link) return -1;
  F->sent = n > 0 ? F->sent + (size_t)n : all;
  return F->sent == all;
}
/* Prepares asking F->url, which F->to is the address of, and starts connecting. */
static void vex_fetch_ask(vex_Fetch *F) {
  /* The request asks the server to close the connection once it answered. */
  struct vex_HttpReq *r = F->request;
  const char *method = vex_http_method_names[r->method];
  F->is_head = strcmp(method, "HEAD") == 0;
  if (F->bare) method = "GET";
  int64_t length = F->bare ? 0 : r->body.length;
  FILE *w = open_memstream(&F->out, &F->out_len);
  if (!w) vex_out_of_memory();
  fprintf(w, "%s %s HTTP/1.1\r\n", method, F->to.target);
  if (!vex_text_map_of(r->headers, "host")) fprintf(w, "host: %s\r\n", F->to.authority);
  for (int64_t i = 0; i < r->headers.length; i++) {
    const char *name = ((const char **)r->headers.keys)[i];
    /* Those that say what the body is. */
    if (!F->bare || strncmp(name, "content-", 8) != 0) fprintf(w, "%s: %s\r\n", name, ((const char **)r->headers.values)[i]);
  }
  if (length || (strcmp(method, "GET") != 0 && !F->is_head)) fprintf(w, "content-length: %lld\r\n", (long long)length);
  fprintf(w, "connection: close\r\n\r\n");
  if (fclose(w) != 0) vex_out_of_memory();
  F->sent = 0;
  vex_dial_start(&F->dial, F->to.host, F->to.port, F->until);
}
/* The answer, whose head ends at end, is a redirect to follow: where it leads is asked next, or
   why it is not is in *error. What the program wrote is never dropped nor sent where it was
   not meant to go: a redirect that would need it is an error, which says so. */
__attribute__((cold)) static int vex_fetch_redirect(vex_Fetch *F, size_t end, int code, VexError *error) {
  vex_HttpRequest r = F->request;
  const char *method = F->bare ? "GET" : vex_http_method_names[r->method], *why = 0, *url = 0, *where;
  char text[96];
  vex_Map h;
  vex_Address to = { 0 };
  if (!vex_answer_headers(F->answer.in, end, &h)) return *error = vex_error_of(VEX_KIND_InvalidResponseError), 0;
  where = vex_text_map_of(h, "location");
  if (F->followed == r->redirects) {
    snprintf(text, sizeof text, "The server redirects more than %lld time%s.", (long long)r->redirects, r->redirects == 1 ? "" : "s");
    why = vex_concat(1, text);
  } else if (!where) why = vex_concat(1, "The server redirects without saying where: its answer has no location header.");
  else if (url = vex_http_located(F->url, where), !vex_address_of(url, &to) || to.scheme > VEX_URL_HTTPS) why = vex_concat(1, "The server redirects to something that is not the URL of a web page.");
  else if ((code == 301 || code == 302) && strcmp(method, "GET") != 0 && !F->is_head) {
    snprintf(text, sizeof text, "%d", code);
    why = vex_concat(5, "The server redirects a ", method, " request with the status ", text, ", which does not say whether to send it again or to make it a GET.");
  } else if (F->to.secure && !to.secure) why = vex_concat(3, "The server redirects from https to http, which is not safe: to http://", to.authority, ".");
  else if (to.secure != F->to.secure || to.port != F->to.port || strcasecmp(to.host, F->to.host) != 0) {
    const char *own = vex_text_map_of(r->headers, "authorization") ? "authorization" : vex_text_map_of(r->headers, "cookie") ? "cookie" : 0;
    if (own) why = vex_concat(9, "The server redirects to ", to.secure ? "https://" : "http://", to.authority, ", and the header ", own, " of the request is only for ", F->to.secure ? "https://" : "http://", F->to.authority, ".");
  }
  vex_text_map_release(h);
  if (why) {
    if (to.host) vex_address_release(to);
    if (url) vex_apart_release_text(url);
    *error = (VexError){ VEX_KIND_RedirectError, 0, (void *)why };
    return 0;
  }
  if (code == 303 && !F->is_head) F->bare = 1;
  vex_fetch_leave(F);
  F->url = url;
  F->to = to;
  F->followed++;
  return 1;
}
static int vex_fetch_redirects(vex_Fetch *F, int code) {
  return F->request && (code == 301 || code == 302 || code == 303 || code == 307 || code == 308);
}
/* States: 1 connecting, 2 sending the request, 3 reading the head of the answer, 4 its body, 5
   making the connection safe. */
__attribute__((cold)) static int vex_fetch_step(vex_Frame *f) {
  vex_Fetch *F = (vex_Fetch *)f;
  int late = 0, kind = 0, code = 0, took = VEX_BODY_MORE;
  VexError error;
  switch (F->frame.state) {
  case 1: goto connecting;
  case 2: goto sending;
  case 3: goto reading_head;
  case 4: goto reading_body;
  case 5: goto securing;
  default: break;
  }
  /* One that a server received has no URL. */
  if (!F->request->url) return vex_fetch_failed(F, (VexError){ VEX_KIND_UrlSchemeError, 0, (void *)vex_concat(1, "An HttpRequest takes a URL that starts with http:// or https://, and this one was received by a server: it has none.") });
  F->url = vex_apart_share(F->request->url);
  vex_address_of(F->url, &F->to);
  if (F->to.scheme > VEX_URL_HTTPS) return vex_fetch_failed(F, vex_url_scheme_error("An HttpRequest takes a URL that starts with http:// or https://", F->to.scheme));
asking:
  vex_fetch_ask(F);
  F->frame.state = 1;
connecting:
  if (vex_dial_step(&F->dial, &F->wire.fd, &kind) == VEX_WAIT) return VEX_WAIT;
  if (kind == VEX_KIND_TimeoutError) return vex_fetch_late(F);
  if (kind) return vex_fetch_failed(F, vex_error_of(kind));
  if (F->to.secure) {
    F->frame.state = 5;
securing:
    if (vex_wire_secure(&F->wire, F->request->tls, F->to.host, F->limit, F->until, &error) == VEX_WAIT) return VEX_WAIT;
    if (error.kind) {
      /* The limit is the one of the whole request. */
      if (error.kind == VEX_KIND_TimeoutError) vex_apart_release_text(error.payload), error = vex_timeout_error("No response came within", F->limit, ".");
      return vex_fetch_failed(F, error);
    }
  }
  F->frame.state = 2;
sending:
  if (vex_took_too_long()) return vex_fetch_late(F);
  for (int writes = 0;; writes++) {
    if (writes == 16) return vex_fetch_turn(F, F->wire.to_write);
    size_t before = F->sent;
    int all = vex_fetch_send(F);
    if (all < 0) return vex_fetch_failed(F, vex_client_error(VEX_KIND_ConnectionLostError));
    if (all) break;
    if (F->sent == before) return vex_wait_fd_until(F->wire.fd, F->wire.to_write, F->until);
  }
  /* A redirect may ask for it again. */
  if (!F->request->redirects) vex_fetch_forget(F);
  F->frame.state = 3;
  return vex_wait_fd_until(F->wire.fd, POLLIN, F->until);
reading_head:
  late = vex_took_too_long();
  {
    size_t end = vex_answer_read(&F->answer, &F->wire, VEX_ANSWER_HEAD_MAX, 0, &code, &kind);
    if (kind) return vex_fetch_failed(F, vex_client_error(kind));
    if (!end && late) return vex_fetch_late(F);
    if (!end) return vex_wait_fd_until(F->wire.fd, F->wire.to_read, F->until);
    if (vex_fetch_redirects(F, code)) {
      if (!vex_fetch_redirect(F, end, code, &error)) return vex_fetch_failed(F, error);
      goto asking;
    }
    vex_fetch_forget(F);
    took = vex_fetch_head(F, end, code);
  }
  F->frame.state = 4;
  goto took_some;
reading_body:
  late = vex_took_too_long();
took_some:
  for (int reads = 0;; reads++) {
    if (took == VEX_BODY_WHOLE) break;
    if (took == VEX_BODY_LARGE) return vex_fetch_too_large(F);
    if (took == VEX_BODY_BAD || took == VEX_BODY_CUT) return vex_fetch_failed(F, vex_error_of(VEX_KIND_InvalidResponseError));
    if (took == VEX_BODY_LOST) return vex_fetch_failed(F, vex_client_error(VEX_KIND_ConnectionLostError));
    if (took == VEX_BODY_LATER) return late ? vex_fetch_late(F) : vex_wait_fd_until(F->wire.fd, F->wire.to_read, F->until);
    /* What TLS holds already would not wake the task: it is read first. */
    if (reads >= 16 && !(F->wire.link && SSL_pending(F->wire.link))) return vex_fetch_turn(F, POLLIN);
    char after[16384];
    const char *rest, *end;
    took = vex_body_more(&F->body, &F->wire, after, sizeof after, &rest, &end);
  }
  struct vex_HttpRes *response = vex_alloc(sizeof *response);
  *response = (struct vex_HttpRes){ F->status, 0, F->headers, vex_body_give(&F->body), 0 };
  memset(&F->headers, 0, sizeof F->headers);
  F->result = (Result_HttpResponse_Error){ 1, response, (VexError){ 0, 0, 0 } };
  vex_fetch_end(F);
  return VEX_DONE;
}
static void vex_fetch_http_cancel(vex_Frame *f) {
  vex_Fetch *F = (vex_Fetch *)f;
  vex_fetch_end(F);
  if (F->frame.state == -1) {
    if (F->result.ok) vex_http_response_release(F->result.value);
    else if (F->result.error.payload && vex_drop(F->result.error.payload)) vex_free(F->result.error.payload);
  }
}
/* The limit starts when the send is awaited. */
__attribute__((unused)) static vex_Frame *vex_HttpRequest_send(vex_HttpRequest r, vex_Duration limit, vex_FileSize max) {
  int64_t within = vex_Duration_total(limit);
  vex_Fetch *F = vex_frame_new(sizeof *F, vex_fetch_step, vex_fetch_http_cancel);
  F->request = vex_http_share(r);
  F->wire = vex_wire_of(-1);
  F->limit = within;
  F->until = vex_sleep_until(within);
  F->body.max = (uint64_t)vex_FileSize_total(max);
  return &F->frame;
}
