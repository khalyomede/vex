/* HTTP: a client reading the head of an answer, then HttpRequest.send(within =).
   WebSocketRequest.open, in websocket_client.c, connects and reads that head the same way.
   Needs: connecting.c, http.c, http_bodies.c, http_server.c (the lines of a head), clock.c,
   memory.c, out_of_memory.c. */
#include "connecting.c"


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
static size_t vex_answer_read(vex_Answer *a, int fd, size_t max, int upgrade, int *code, int *kind) {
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
    ssize_t n = read(fd, a->in + a->len, a->cap - a->len);
    if (n > 0) {
      a->len += (size_t)n;
      continue;
    }
    if (n < 0 && vex_try_later()) return 0;
    if (a->len || a->skipped) break;
    *kind = VEX_KIND_ConnectionResetError;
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
  vex_http_map_release(*out);
  return 0;
}

/* request.send(within =, max_body_size =). */
typedef struct {
  vex_Frame frame;
  Result_HttpResponse_Error result;
  vex_HttpRequest request;
  vex_Dial dial;
  int fd, is_head;
  int64_t limit, until;
  char *out;             /* the head of the request; its body is sent from its own block */
  size_t out_len, sent;
  vex_Answer answer;
  int status;
  vex_Map headers;
  vex_Body body;         /* its max is set from the start */
} vex_Fetch;
static void vex_fetch_end(vex_Fetch *F) {
  vex_dial_drop(&F->dial);
  if (F->fd >= 0) close(F->fd);
  F->fd = -1;
  if (F->request) vex_http_request_release(F->request);
  F->request = 0;
  vex_http_map_release(F->headers);
  memset(&F->headers, 0, sizeof F->headers);
  vex_body_drop(&F->body);
  free(F->out);
  free(F->answer.in);
  F->out = F->answer.in = 0;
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
  return vex_wait_fd_until(F->fd, events, F->until);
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
  const char *te = vex_http_map_of(headers, "transfer-encoding"), *cl = vex_http_map_of(headers, "content-length");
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
  size_t all = F->out_len + (size_t)body.length;
  size_t at = F->sent < F->out_len ? 0 : F->sent - F->out_len;
  struct iovec from[2] = { { F->out + F->sent, F->out_len - F->sent }, { body.items + at, (size_t)body.length - at } };
  struct msghdr m;
  memset(&m, 0, sizeof m);
  m.msg_iov = F->sent < F->out_len ? from : from + 1;
  m.msg_iovlen = F->sent < F->out_len && body.length ? 2 : 1;
  ssize_t n = sendmsg(F->fd, &m, 0);
  if (n < 0 && vex_try_later()) return 0;
  F->sent = n > 0 ? F->sent + (size_t)n : all;
  return F->sent == all;
}
/* States: 1 connecting, 2 sending the request, 3 reading the head of the answer, 4 its body. */
__attribute__((cold)) static int vex_fetch_step(vex_Frame *f) {
  vex_Fetch *F = (vex_Fetch *)f;
  int late = 0, kind = 0, code = 0, took = VEX_BODY_MORE;
  switch (F->frame.state) {
  case 1: goto connecting;
  case 2: goto sending;
  case 3: goto reading_head;
  case 4: goto reading_body;
  default: break;
  }
  {
    const char *host, *authority, *target;
    int port;
    if (!vex_http_url(F->request->url, &host, &authority, &port, &target)) return vex_fetch_failed(F, vex_error_of(VEX_KIND_InvalidUrlError));
    /* The request asks the server to close the connection once it answered. */
    struct vex_HttpReq *r = F->request;
    F->is_head = strcmp(vex_http_method_names[r->method], "HEAD") == 0;
    FILE *w = open_memstream(&F->out, &F->out_len);
    if (!w) vex_out_of_memory();
    fprintf(w, "%s %s HTTP/1.1\r\n", vex_http_method_names[r->method], target);
    if (!vex_http_map_of(r->headers, "host")) fprintf(w, "host: %s\r\n", authority);
    for (int64_t i = 0; i < r->headers.length; i++) fprintf(w, "%s: %s\r\n", ((const char **)r->headers.keys)[i], ((const char **)r->headers.values)[i]);
    if (r->body.length || (strcmp(vex_http_method_names[r->method], "GET") != 0 && !F->is_head)) fprintf(w, "content-length: %lld\r\n", (long long)r->body.length);
    fprintf(w, "connection: close\r\n\r\n");
    if (fclose(w) != 0) vex_out_of_memory();
    vex_dial_start(&F->dial, host, port, F->until);
    vex_apart_release_text(host);
    vex_apart_release_text(authority);
    vex_apart_release_text(target);
  }
  F->frame.state = 1;
connecting:
  if (vex_dial_step(&F->dial, &F->fd, &kind) == VEX_WAIT) return VEX_WAIT;
  if (kind == VEX_KIND_TimeoutError) return vex_fetch_late(F);
  if (kind) return vex_fetch_failed(F, vex_error_of(kind));
  F->frame.state = 2;
sending:
  if (vex_took_too_long()) return vex_fetch_late(F);
  for (int writes = 0;; writes++) {
    if (writes == 16) return vex_fetch_turn(F, POLLOUT);
    size_t before = F->sent;
    if (vex_fetch_send(F)) break;
    if (F->sent == before) return vex_wait_fd_until(F->fd, POLLOUT, F->until);
  }
  /* Nothing of the request is kept while waiting for the answer. */
  free(F->out);
  F->out = 0;
  vex_http_request_release(F->request);
  F->request = 0;
  F->frame.state = 3;
  return vex_wait_fd_until(F->fd, POLLIN, F->until);
reading_head:
  late = vex_took_too_long();
  {
    size_t end = vex_answer_read(&F->answer, F->fd, VEX_ANSWER_HEAD_MAX, 0, &code, &kind);
    if (kind) return vex_fetch_failed(F, vex_error_of(kind));
    if (!end && late) return vex_fetch_late(F);
    if (!end) return vex_wait_fd_until(F->fd, POLLIN, F->until);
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
    if (took == VEX_BODY_LATER) return late ? vex_fetch_late(F) : vex_wait_fd_until(F->fd, POLLIN, F->until);
    if (reads == 16) return vex_fetch_turn(F, POLLIN);
    char after[16384];
    const char *rest, *end;
    took = vex_body_more(&F->body, F->fd, after, sizeof after, &rest, &end);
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
  F->fd = -1;
  F->limit = within;
  F->until = vex_sleep_until(within);
  F->body.max = (uint64_t)vex_FileSize_total(max);
  return &F->frame;
}
