/* WebSockets: a connection of the HTTP server that becomes one.
   Needs: websocket_handshake.c, websocket_frames.c, websocket_pump.c, http_server.c, memory.c. */
#include "websocket_rooms.c"


/* The server's side. */
static void vex_ws_open_release(struct vex_WsOpen *o) {
  if (!vex_drop(o)) return;
  if (o->origins.items && vex_drop(o->origins.items)) {
    for (int64_t i = 0; i < o->origins.length; i++) vex_apart_release_text(((vex_T_Url *)o->origins.items)[i].f_value);
    vex_free(o->origins.items);
  }
  vex_release_env(o->handler.env);
  vex_free(o);
}
/* An answer to a request that cannot become a WebSocket: the connection goes on. */
__attribute__((cold)) static void vex_ws_refuse(vex_Conn *c, int code, const char *text) {
  vex_Map h = vex_http_headers(VEX_HTTP_PLAIN);
  if (code == 426) {
    vex_text_map_add(&h, VEX_TEXT("upgrade"), VEX_TEXT("websocket"));
    vex_text_map_add(&h, VEX_TEXT("connection"), VEX_TEXT("upgrade"));
    vex_text_map_add(&h, VEX_TEXT("sec-websocket-version"), VEX_TEXT("13"));
  }
  vex_conn_write(c, vex_http_status_of(code), h, text, strlen(text));
  vex_text_map_release(h);
}
static const char *vex_ws_header(vex_Map h, const char *name) {
  const char *value = vex_text_map_of(h, name);
  return value ? value : "";
}
/* Whether a page of this origin may connect: one of the list has its scheme, its host and its
   port. A browser writes nothing after them, and "null" for a page with no site. */
static int vex_ws_origin_ok(vex_List_Url origins, const char *origin) {
  vex_UrlParts page, p;
  if (!vex_url_parts(origin, &page) || page.scheme > 2 || *page.path) return 0;
  size_t n = (size_t)(page.host_end - page.host);
  for (int64_t i = 0; i < origins.length; i++) {
    if (!vex_url_parts(((vex_T_Url *)origins.items)[i].f_value, &p)) continue;
    if (p.scheme == page.scheme && p.port == page.port && (size_t)(p.host_end - p.host) == n && strncasecmp(p.host, page.host, n) == 0) return 1;
  }
  return 0;
}
/* The handshake's answer, in c->out: a 101 and its socket, or why not. */
__attribute__((cold)) static void vex_ws_upgrade(vex_Conn *c, vex_HttpResponse response) {
  struct vex_WsOpen *o = response->open;
  vex_HttpRequest r = c->asked;
  if (!r || c->minor < 1 || strcmp(vex_http_method_names[r->method], "GET") != 0
      || !vex_http_has_token(vex_ws_header(r->headers, "upgrade"), "websocket") || !vex_http_has_token(vex_ws_header(r->headers, "connection"), "upgrade"))
    return vex_ws_refuse(c, 426, "Only a WebSocket answers here.");
  if (strcmp(vex_ws_header(r->headers, "sec-websocket-version"), "13") != 0) return vex_ws_refuse(c, 426, "Only version 13 of WebSocket is known.");
  const char *key = vex_ws_header(r->headers, "sec-websocket-key"), *origin = vex_ws_header(r->headers, "origin");
  if (!vex_ws_key_ok(key)) return vex_ws_refuse(c, 400, "The sec-websocket-key header must be 16 bytes in base64.");
  /* Only browsers send it, and any site can make them. */
  if (*origin && !vex_ws_origin_ok(o->origins, origin)) return vex_ws_refuse(c, 403, "This origin is not one of those the WebSocket allows.");
  char accept[29];
  vex_ws_accept(key, accept);
  c->out_len = 0;
  vex_conn_out_text(c, "HTTP/1.1 101 Switching Protocols\r\nupgrade: websocket\r\nconnection: Upgrade\r\nsec-websocket-accept: ");
  vex_conn_out_text(c, accept);
  vex_conn_out_text(c, "\r\n");
  vex_conn_out_headers(c, response->headers);
  vex_conn_out_text(c, "\r\n");
  c->closing = 0;
  c->ws = vex_ws_new(o->max, o->ping, o->handler);
}
/* The answer was written: the descriptor, and what was read after the request, are the socket's. */
static void vex_ws_take(vex_Conn *c) {
  c->ws->wire = vex_wire_of(c->fd);
  c->fd = -1;
  if (c->len) vex_ws_keep_rest(c->ws, c->in + c->at, c->len);
  free(c->in);
  free(c->out);
  c->in = c->out = 0;
  c->at = c->len = c->cap = c->out_len = c->out_cap = 0;
}
/* The server stops: 1001, and its handler has until stop_timeout to end. */
static void vex_ws_stopping(vex_WebSocket ws) {
  ws->going_away = 1;
  if (ws->started) vex_ws_shut(ws, "The server is stopping, so it", 1001, "");
}
/* The connection ends, or is cancelled, its handler with it: the socket's other users see
   it lost. */
__attribute__((cold)) static void vex_ws_end(vex_WebSocket ws) {
  ws->running = 0;
  ws->pump = 0;
  ws->parked = 0;
  if (ws->wire.fd >= 0) {
    vex_ws_lost(ws, "the server stopped");
    vex_ws_hang_up(ws, 0);
  }
  vex_ws_release(ws);
}
static vex_HttpResponse vex_http_response_websocket(vex_List_Url origins, vex_FileSize max, vex_Duration ping, vex_AsyncFn_WebSocket_to_WebSocketClose handler) {
  vex_ws_hooks.release = vex_ws_open_release;
  vex_ws_hooks.upgrade = vex_ws_upgrade;
  vex_ws_hooks.take = vex_ws_take;
  vex_ws_hooks.run = vex_ws_run;
  vex_ws_hooks.stopping = vex_ws_stopping;
  vex_ws_hooks.end = vex_ws_end;
  vex_ws_hooks.handled = vex_ws_handled;
  vex_HttpResponse r = vex_http_response_new(vex_http_status_of(426), 0, vex_bytes_of(0, ""));
  struct vex_WsOpen *o = vex_alloc(sizeof *o);
  o->origins = origins;
  o->max = vex_FileSize_total(max);
  o->ping = vex_Duration_total(ping);
  o->handler = handler;
  r->open = o;
  return r;
}
