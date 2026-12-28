/* WebSockets: opening one, WebSocketRequest.open.
   Needs: websocket_handshake.c, websocket_frames.c, websocket_pump.c, websocket_server.c (a
   socket's end), http_client.c, connecting.c, random.c (the key), clock.c, memory.c. */
#include "websocket_server.c"


/* The client's side: request.open(within =, handler =). It connects, asks for a WebSocket,
   then is itself the socket's pump, inside the task awaiting it, with the handler in a task
   it owns. The handler ends with a value of any type: it goes in a block (result), taken
   from the handler's frame at an offset, like a value received from a channel. */
typedef struct {
  vex_Frame frame;
  void *result;
  VexError error;
  void (*drop)(void *);
  const char *url;
  vex_Tls tls;
  vex_Address to;
  int64_t max, ping, limit, until;
  vex_Frame *(*handler)(void *, vex_WebSocket);
  void *env;
  size_t at, size;     /* where the handler's frame holds its value */
  vex_Dial dial;
  vex_Wire wire;
  char accept[29];
  char *out;
  size_t out_len, out_at;
  vex_Answer answer;
  vex_WebSocket ws;
} vex_F_ws_open;
/* Gives back all but the result. */
static void vex_ws_open_drop(vex_F_ws_open *F) {
  if (F->ws) vex_ws_end(F->ws);
  F->ws = 0;
  vex_dial_drop(&F->dial);
  vex_wire_close(&F->wire);
  if (F->url) vex_apart_release_text(F->url);
  F->url = 0;
  if (F->to.host) vex_address_release(F->to);
  F->to.host = 0;
  if (F->tls.trust && vex_drop(F->tls.trust)) F->tls.trust->end(F->tls.trust);
  F->tls.trust = 0;
  vex_release_env(F->env);
  F->env = 0;
  free(F->out);
  free(F->answer.in);
  F->out = F->answer.in = 0;
}
__attribute__((cold)) static int vex_ws_open_failed(vex_F_ws_open *F, VexError e) {
  F->error = e;
  vex_ws_open_drop(F);
  return VEX_DONE;
}
__attribute__((cold)) static int vex_ws_open_late(vex_F_ws_open *F) {
  return vex_ws_open_failed(F, vex_timeout_error("The WebSocket was not open within", F->limit, "."));
}
/* The handler ended: its value, then a normal close, unless the socket is closed already. */
static void vex_ws_open_handled(vex_Frame *f, vex_Task *t) {
  vex_F_ws_open *F = (vex_F_ws_open *)f;
  F->result = vex_alloc(F->size);
  memcpy(F->result, (char *)t->frame + F->at, F->size);
  vex_free(t->frame);
  vex_task_free(t);
  F->ws->running = 0;
  vex_ws_shut(F->ws, "The program", 1000, "");
  vex_ws_poke(F->ws);
}
/* The server's answer, up to its empty line at head: 1 when it opens the socket asked for. */
static int vex_ws_open_answer(vex_F_ws_open *F, size_t head, int code) {
  if (code != 101) {
    char text[80];
    snprintf(text, sizeof text, "The server did not open a WebSocket: it answered with the status %d.", code);
    return vex_ws_open_failed(F, (VexError){ VEX_KIND_WebSocketRefusedError, 0, (void *)vex_concat(1, text) }), 0;
  }
  vex_Map h;
  int ok = vex_answer_headers(F->answer.in, head, &h);
  if (ok) {
    const char *upgrade = vex_http_map_of(h, "upgrade"), *connection = vex_http_map_of(h, "connection"), *accept = vex_http_map_of(h, "sec-websocket-accept");
    /* Nothing was asked for that an extension or a subprotocol could answer. */
    ok = upgrade && strcasecmp(upgrade, "websocket") == 0 && connection && vex_http_has_token(connection, "upgrade") && accept && strcmp(accept, F->accept) == 0
      && !vex_http_map_of(h, "sec-websocket-extensions") && !vex_http_map_of(h, "sec-websocket-protocol");
    vex_http_map_release(h);
  }
  if (!ok) vex_ws_open_failed(F, (VexError){ VEX_KIND_WebSocketRefusedError, 0, (void *)vex_concat(1, "The server did not open a WebSocket: its answer does not fit what was asked.") });
  return ok;
}
/* States: 1 connecting, 5 making the connection safe, 2 sending the request, 3 reading the
   answer, 4 the socket's pump. */
__attribute__((cold)) static int vex_ws_open_step(vex_Frame *f) {
  vex_F_ws_open *F = (vex_F_ws_open *)f;
  VexError error;
  int kind = 0;
  switch (F->frame.state) {
  case 0: {
    int ok = 0;
    if (strncasecmp(F->url, "ws://", 5) == 0 || strncasecmp(F->url, "wss://", 6) == 0) {
      /* ws is to http what wss is to https. */
      const char *url = vex_concat(2, "http", F->url + 2);
      ok = vex_http_url(url, &F->to);
      vex_apart_release_text(url);
    }
    if (!ok) return vex_ws_open_failed(F, vex_error_of(VEX_KIND_InvalidWebSocketUrlError));
    unsigned char random[16];
    char key[29];
    vex_random_fill(random, 16);
    vex_base64_write(random, 16, 1, key);
    vex_ws_accept(key, F->accept);
    const char *out = vex_concat(7, "GET ", F->to.target, " HTTP/1.1\r\nhost: ", F->to.authority, "\r\nupgrade: websocket\r\nconnection: Upgrade\r\nsec-websocket-version: 13\r\nsec-websocket-key: ", key, "\r\n\r\n");
    F->out_len = strlen(out);
    F->out = vex_malloc(F->out_len);
    memcpy(F->out, out, F->out_len);
    vex_apart_release_text(out);
    vex_dial_start(&F->dial, F->to.host, F->to.port, F->until);
    F->frame.state = 1;
  }
  /* fallthrough */
  case 1:
    if (vex_dial_step(&F->dial, &F->wire.fd, &kind) == VEX_WAIT) return VEX_WAIT;
    if (kind == VEX_KIND_TimeoutError) return vex_ws_open_late(F);
    if (kind) return vex_ws_open_failed(F, vex_error_of(kind));
    F->frame.state = 5;
  /* fallthrough */
  case 5:
    if (F->to.secure) {
      if (vex_wire_secure(&F->wire, F->tls, F->to.host, F->limit, F->until, &error) == VEX_WAIT) return VEX_WAIT;
      /* The limit is the one of the whole opening. */
      if (error.kind == VEX_KIND_TimeoutError) return vex_apart_release_text(error.payload), vex_ws_open_late(F);
      if (error.kind) return vex_ws_open_failed(F, error);
    }
    F->frame.state = 2;
  /* fallthrough */
  case 2:
    if (vex_took_too_long()) return vex_ws_open_late(F);
    while (F->out_at < F->out_len) {
      ssize_t n = vex_wire_write(&F->wire, F->out + F->out_at, F->out_len - F->out_at);
      if (n > 0) F->out_at += (size_t)n;
      else if (n < 0 && vex_try_later()) return vex_wait_fd_until(F->wire.fd, F->wire.to_write, F->until);
      else if (n < 0 && F->wire.link) return vex_ws_open_failed(F, vex_client_error(VEX_KIND_ConnectionLostError));
      else break;
    }
    F->frame.state = 3;
  /* fallthrough */
  case 3: {
    int late = vex_took_too_long(), code;
    /* As much as a server reads of a request's headers. */
    size_t head = vex_answer_read(&F->answer, &F->wire, VEX_HTTP_HEAD_MAX, 1, &code, &kind);
    if (kind) return vex_ws_open_failed(F, vex_client_error(kind));
    if (!head && late) return vex_ws_open_late(F);
    if (!head) return vex_wait_fd_until(F->wire.fd, F->wire.to_read, F->until);
    if (!vex_ws_open_answer(F, head, code)) return VEX_DONE;
    vex_AsyncFn_WebSocket_to_WebSocketClose none;
    memset(&none, 0, sizeof none);
    F->ws = vex_ws_new(F->max, F->ping, none);
    F->ws->client = 1;
    F->ws->wire = F->wire;
    F->wire = vex_wire_of(-1);
    vex_ws_keep_rest(F->ws, F->answer.in + head, F->answer.len - head);
    free(F->out);
    free(F->answer.in);
    F->out = F->answer.in = 0;
    vex_ws_start(F->ws, F->handler(F->env, F->ws));
    F->frame.state = 4;
  }
  /* fallthrough */
  case 4: {
    int step = vex_ws_run(F->ws);
    if (step == VEX_DONE) vex_ws_open_drop(F);
    return step;
  }
  }
  return VEX_DONE;
}
static void vex_ws_open_cancel(vex_Frame *f) {
  vex_F_ws_open *F = (vex_F_ws_open *)f;
  vex_ws_open_drop(F);
  if (F->result) F->drop(F->result);
  if (F->error.payload && vex_drop(F->error.payload)) vex_free(F->error.payload);
}
static const vex_FrameKind vex_ws_open_kind = { vex_ws_open_step, vex_ws_open_cancel, vex_ws_open_handled };
/* Borrows the URL, the certificates and the handler. The limit covers connecting and the
   handshakes. */
__attribute__((unused)) static vex_Frame *vex_ws_open(const char *url, vex_Tls tls, int64_t max, int64_t ping, int64_t within, vex_Frame *(*handler)(void *, vex_WebSocket), void *env, size_t at, size_t size, void (*drop)(void *)) {
  vex_F_ws_open *F = vex_frame_of(sizeof *F, &vex_ws_open_kind);
  F->url = vex_apart_share(url);
  if (tls.trust) vex_apart_retain(tls.trust);
  F->tls = tls;
  F->max = max;
  F->ping = ping;
  F->limit = within;
  F->until = vex_sleep_until(within);
  F->handler = handler;
  F->env = vex_share_env(env);
  F->at = at;
  F->size = size;
  F->drop = drop;
  F->wire = vex_wire_of(-1);
  return &F->frame;
}
/* The awaiting frame takes the handler's value, or 0 and why no socket was open. */
__attribute__((unused)) static void *vex_ws_opened(vex_Frame *f, VexError *error) {
  vex_F_ws_open *F = (vex_F_ws_open *)f;
  void *b = F->result;
  *error = F->error;
  vex_free(F);
  return b;
}
