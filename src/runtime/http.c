/* HTTP, in programs that use it: what the server and the client share, which are requests,
   responses, headers and URLs, and the settings of a server. The names of the methods, the
   headers and the statuses are written before this file (see http_tables in vexc.ml).
   Needs: maps.c, bytes.c, texts.c, concat.c, waiting.c, memory.c, out_of_memory.c. */
#include "tls_tasks.c"


/* HTTP: a server and a client, on the event loop, only in programs that use them.
   A request (vex_HttpRequest), a response (vex_HttpResponse) and a Stop are counted blocks,
   shared and released like texts; an HttpServer is only its settings, by value.
   server.serve(until =, handler =) is a frame of the runtime (vex_Serve): it listens, then
   accepts each connection and spawns a task for it, owned by its frame, running another
   frame of the runtime (vex_Conn). That task reads a request, its head within
   header_timeout and its body within header_timeout again, then starts the handler's frame
   and awaits it, writes the response, and reads the next request on the same connection,
   until the client closes it or asks to. The server's frame frees it once it ended
   (vex_conn_ended), since no Vex code awaits it. Answers the server gives without the handler: 400 to a request it cannot
   read, 408 to one too slow, 413 to a body over max_body_size, 431 to a head over 16 KB, 501
   to a method or a transfer coding it does not know, 505 to another version than HTTP/1.x.
   With max_connections of them, the server is full: it closes the one that waited longest
   for its client to send a request, and accepts no other until there is room, so new ones
   wait in the system's queue, where they cost the program nothing (vex_serve_room).
   stop.now() wakes each server serving until it: it stops accepting, closes the
   connections waiting for a request, lets the others finish the one they are answering,
   then gives Result.Ok once the last one ended. Ctrl-C cancels its frame, and with it every
   connection's task, like any other.
   request.send(within =) is a frame too (vex_Fetch): it connects, writes the request, and
   reads the response until the server closes the connection, or until the body it said. */
#define vex_http_share(p) ({ __typeof__(p) vex_hp = (p); vex_apart_retain(vex_hp); vex_hp; })
typedef struct vex_Serve vex_Serve;
typedef struct vex_Conn vex_Conn;
/* tls and redirects are of use to one that is sent: which certificates it trusts, and how many
   redirects it follows at most. */
struct vex_HttpReq { int method; const char *url; const char *path; vex_Map query, headers; vex_Bytes body; vex_Tls tls; int64_t redirects; };
struct vex_WsOpen;
struct vex_WsCell;
/* broken: a content type that is not a header's value, answered with a 500. */
struct vex_HttpRes { int status; int broken; vex_Map headers; vex_Bytes body; struct vex_WsOpen *open; };
/* What a response taking the connection over for a WebSocket needs (see websocket.h), set by
   the first one made: programs without one have none of its code. */
static struct {
  void (*release)(struct vex_WsOpen *);
  void (*upgrade)(vex_Conn *, vex_HttpResponse);
  void (*take)(vex_Conn *);
  int (*run)(struct vex_WsCell *);
  void (*stopping)(struct vex_WsCell *);
  void (*end)(struct vex_WsCell *);
  void (*handled)(struct vex_WsCell *, vex_Task *);
} vex_ws_hooks;
/* A connection: its descriptor, and TLS on it for a client that asked for it (link). What TLS
   does is in vex_tls_hooks, set once it is asked for, so a program with only a server has
   none of it, and does not need OpenSSL. What reading and writing wait for is not always what
   they say: with TLS, reading may have something to send first. */
struct ssl_st;
typedef struct { int fd; short to_read, to_write; struct ssl_st *link; } vex_Wire;
static struct {
  ssize_t (*read)(vex_Wire *, void *, size_t);
  ssize_t (*write)(vex_Wire *, const void *, size_t);
  void (*shut)(struct ssl_st *);
  void (*end)(struct ssl_st *);
} vex_tls_hooks;
static vex_Wire vex_wire_of(int fd) { return (vex_Wire){ fd, POLLIN, POLLOUT, 0 }; }
/* What read(2) and send(2) give, their errno included. */
static ssize_t vex_wire_read(vex_Wire *w, void *into, size_t room) { return w->link ? vex_tls_hooks.read(w, into, room) : read(w->fd, into, room); }
static ssize_t vex_wire_write(vex_Wire *w, const void *from, size_t length) { return w->link ? vex_tls_hooks.write(w, from, length) : send(w->fd, from, length, 0); }
/* Nothing more is sent, and what comes is still read. */
static void vex_wire_shut(vex_Wire *w) {
  if (w->link) vex_tls_hooks.shut(w->link);
  shutdown(w->fd, SHUT_WR);
}
static void vex_wire_close(vex_Wire *w) {
  if (w->link) vex_tls_hooks.end(w->link);
  if (w->fd >= 0) close(w->fd);
  *w = vex_wire_of(-1);
}
struct vex_StopCell { int fired; int on_signal; vex_Serve *servers; };
/* The handler's frame, once it ended: its result is the response. */
typedef struct { vex_Frame frame; vex_HttpResponse result; } vex_http_A;
#define VEX_HTTP_HEAD_MAX 16384

__attribute__((noinline)) static void vex_http_bytes_release(vex_Bytes b) {
  if (vex_drop(b.items)) vex_free(b.items);
}
/* Maps of texts by name, in the order they came: a query, or headers. */
static vex_Map vex_http_map_new(int64_t n) { return vex_map_start(n, sizeof(char *), sizeof(char *)); }
/* Adds a value, unless its name is there already: the place of that one, or -1 once added,
   both texts being then the map's. */
static int64_t vex_http_map_add(vex_Map *m, const char *name, const char *value) {
  uint64_t slot;
  int64_t at = vex_map_look(*m, &name, sizeof name, vex_hash_String, vex_key_equals_String, &slot);
  if (at < 0) vex_map_add(m, &name, &value, sizeof name, sizeof value, vex_hash_String, slot);
  return at;
}
/* The value of a name, still the map's, or 0. */
static const char *vex_http_map_of(vex_Map m, const char *name) {
  int64_t at = vex_map_find(m, &name, sizeof name, vex_hash_String, vex_key_equals_String);
  return at < 0 ? 0 : ((const char **)m.values)[at];
}
static void vex_http_map_release(vex_Map m) {
  if (m.keys && vex_drop(m.keys)) {
    for (int64_t i = 0; i < m.length; i++) {
      vex_apart_release_text(((const char **)m.keys)[i]);
      vex_apart_release_text(((const char **)m.values)[i]);
    }
    vex_free(m.keys);
    vex_free(m.values);
    vex_free(m.slots);
  }
}
static vex_Map vex_http_map_share(vex_Map m) {
  if (m.keys) vex_apart_retain(m.keys);
  return m;
}
/* Adds a header, its name and its value owned. One given again: its values are joined with
   ", ", as HTTP reads them. */
static void vex_http_header_add(vex_Map *m, const char *name, const char *value) {
  int64_t at = vex_http_map_add(m, name, value);
  if (at < 0) return;
  /* The first value's block grows by half when it is full, as many may come. */
  const char **joined = (const char **)m->values + at;
  size_t n = strlen(*joined), k = strlen(value), need = n + 2 + k + 1;
  vex_Head *h = vex_head(*joined);
  if (h->room < need) {
    h = vex_realloc(h, sizeof *h + need + need / 2);
    h->room = (uint32_t)(need + need / 2);
  }
  char *text = (char *)(h + 1);
  memcpy(text + n, ", ", 2);
  memcpy(text + n + 2, value, k + 1);
  *joined = text;
  vex_apart_release_text(value);
  vex_apart_release_text(name);
}
/* The same map with name holding value, in its place when it was there: name and value
   are owned. */
static vex_Map vex_http_map_set(vex_Map m, const char *name, const char *value) {
  vex_Map r = vex_map_copy(m, sizeof(char *), sizeof(char *));
  const char **values = r.values;
  for (int64_t i = 0; i < r.length; i++) {
    vex_apart_retain(((const char **)r.keys)[i]);
    vex_apart_retain(values[i]);
  }
  int64_t at = vex_http_map_add(&r, name, value);
  if (at >= 0) {
    vex_apart_release_text(name);
    vex_apart_release_text(values[at]);
    values[at] = value;
  }
  return r;
}
static int vex_http_token_char(unsigned char c) {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || (c && strchr("!#$%&'*+-.^_`|~", c));
}
static int vex_http_value_ok(const char *v, size_t n) {
  for (size_t i = 0; i < n; i++) {
    unsigned char c = (unsigned char)v[i];
    if (c != '\t' && (c < 32 || c == 127)) return 0;
  }
  return 1;
}
/* A content type: type/subtype in token characters, then parameters after a ";". */
static int vex_http_type_ok(const char *t) {
  size_t i = 0, a = 0, b = 0;
  while (vex_http_token_char((unsigned char)t[i])) i++, a++;
  if (t[i] != '/') return 0;
  i++;
  while (vex_http_token_char((unsigned char)t[i])) i++, b++;
  while (t[i] == ' ' || t[i] == '\t') i++;
  if (!a || !b || (t[i] && t[i] != ';')) return 0;
  return vex_http_value_ok(t + i, strlen(t + i));
}
static const char *vex_http_lower(const char *s, size_t n) {
  char *t = vex_alloc(n + 1);
  for (size_t i = 0; i < n; i++) t[i] = (s[i] >= 'A' && s[i] <= 'Z') ? (char)(s[i] + 32) : s[i];
  t[n] = '\0';
  return t;
}
/* with_header(name =, value =): the header's name, or 0 when the value cannot be sent. */
static const char *vex_http_header_name(vex_E_HttpHeader name, const char *value) {
  if (!vex_http_value_ok(value, strlen(value))) return 0;
  return vex_string_part(vex_http_header_names[name.tag], strlen(vex_http_header_names[name.tag]));
}
/* A text of n bytes, when they are UTF-8 without a 0, as every Vex text is; or 0. */
static const char *vex_http_utf8(const char *s, size_t n) {
  Result_String_Error r = vex_Bytes_to_string((vex_Bytes){ (int64_t)n, (unsigned char *)s });
  return r.ok ? r.value : 0;
}
/* A part of a URL decoded: %XX, and + as a space in a query; 0 when it is not valid, or
   not UTF-8. */
static const char *vex_http_decode(const char *s, size_t n, int plus) {
  char *t = vex_malloc(n + 1);
  size_t k = 0;
  for (size_t i = 0; i < n; i++) {
    if (s[i] == '%') {
      if (i + 2 >= n) { free(t); return 0; }
      int h = vex_hex_digit((unsigned char)s[i + 1]), l = vex_hex_digit((unsigned char)s[i + 2]);
      if (h < 0 || l < 0) { free(t); return 0; }
      t[k++] = (char)(h * 16 + l);
      i += 2;
    } else t[k++] = plus && s[i] == '+' ? ' ' : s[i];
  }
  const char *r = vex_http_utf8(t, k);
  free(t);
  return r;
}
/* The path and the query of a request's target: 0 when one does not decode, or a key of
   the query comes twice. */
static int vex_http_target(const char *t, size_t n, const char **path, vex_Map *query) {
  size_t q = 0;
  while (q < n && t[q] != '?' && t[q] != '#') q++;
  const char *p = vex_http_decode(t, q, 0);
  if (!p) return 0;
  vex_Map pairs = vex_http_map_new(0);
  size_t end = q;
  while (end < n && t[end] != '#') end++;
  size_t i = q < n && t[q] == '?' ? q + 1 : end;
  while (i < end) {
    size_t j = i;
    while (j < end && t[j] != '&') j++;
    if (j > i) {
      size_t eq = i;
      while (eq < j && t[eq] != '=') eq++;
      const char *k = vex_http_decode(t + i, eq - i, 1);
      const char *v = k ? vex_http_decode(t + eq + (eq < j), j - eq - (eq < j), 1) : 0;
      if (!k || !v || vex_http_map_add(&pairs, k, v) >= 0) {
        if (k) vex_apart_release_text(k);
        if (v) vex_apart_release_text(v);
        vex_http_map_release(pairs);
        vex_apart_release_text(p);
        return 0;
      }
    }
    i = j + 1;
  }
  *path = p;
  *query = pairs;
  return 1;
}
/* The address of a URL, http://host[:port][/target] or https://..., host being a name, an IPv4
   address or [an IPv6 one]: whether it is https, its host (without brackets), its host and
   port as written, its port and its target ("/" when it has none). Its texts are owned; 0
   when it is not one. */
typedef struct { int secure, port; const char *host, *authority, *target; } vex_Address;
static void vex_address_release(vex_Address a) {
  vex_apart_release_text(a.host);
  vex_apart_release_text(a.authority);
  vex_apart_release_text(a.target);
}
static int vex_http_url(const char *url, vex_Address *to) {
  int secure = strncasecmp(url, "https://", 8) == 0;
  if (!secure && strncasecmp(url, "http://", 7) != 0) return 0;
  const char *a = url + 7 + secure, *e = a;
  for (const char *c = url; *c; c++)
    if ((unsigned char)*c <= 32 || (unsigned char)*c >= 127) return 0;
  while (*e && *e != '/' && *e != '?' && *e != '#') e++;
  if (e == a || memchr(a, '@', (size_t)(e - a))) return 0;
  const char *h = a, *he, *colon;
  if (*a == '[') {
    he = memchr(a, ']', (size_t)(e - a));
    if (!he) return 0;
    h = a + 1;
    colon = he + 1 < e ? he + 1 : 0;
    if (colon && *colon != ':') return 0;
  } else {
    colon = memchr(a, ':', (size_t)(e - a));
    he = colon ? colon : e;
  }
  if (he == h) return 0;
  long p = secure ? 443 : 80;
  if (colon) {
    if (colon + 1 == e) return 0;
    p = 0;
    for (const char *c = colon + 1; c < e; c++) {
      if (*c < '0' || *c > '9' || p > 65535) return 0;
      p = p * 10 + (*c - '0');
    }
    if (p < 1 || p > 65535) return 0;
  }
  const char *t = e;
  size_t tn = strlen(t);
  const char *hash = strchr(t, '#');
  if (hash) tn = (size_t)(hash - t);
  *to = (vex_Address){ secure, (int)p, vex_string_part(h, (size_t)(he - h)), vex_string_part(a, (size_t)(e - a)), 0 };
  if (tn == 0) to->target = VEX_TEXT("/");
  else if (*t == '?') {
    const char *rest = vex_string_part(t, tn);
    to->target = vex_concat(2, "/", rest);
    vex_apart_release_text(rest);
  } else to->target = vex_string_part(t, tn);
  return 1;
}

/* Requests. */
__attribute__((noinline)) static void vex_http_request_release(vex_HttpRequest r) {
  if (!vex_drop(r)) return;
  if (r->url) vex_apart_release_text(r->url);
  vex_apart_release_text(r->path);
  vex_http_map_release(r->query);
  vex_http_map_release(r->headers);
  vex_http_bytes_release(r->body);
  if (r->tls.trust && vex_drop(r->tls.trust)) r->tls.trust->end(r->tls.trust);
  vex_free(r);
}
/* HttpRequest(method =, url =, body =, tls =): its path and query read from its URL when it is
   one; its URL is checked when it is sent. */
static vex_HttpRequest vex_http_request_new(vex_E_HttpMethod method, const char *url, vex_Bytes body, vex_Tls tls) {
  struct vex_HttpReq *r = vex_alloc(sizeof *r);
  r->method = method.tag;
  r->url = url;
  r->body = body;
  r->headers = vex_http_map_new(0);
  r->tls = tls;
  r->redirects = 0;
  vex_Address to;
  if (vex_http_url(url, &to)) {
    if (!vex_http_target(to.target, strlen(to.target), &r->path, &r->query)) {
      r->path = VEX_TEXT("");
      r->query = vex_http_map_new(0);
    }
    vex_address_release(to);
  } else {
    r->path = VEX_TEXT("");
    r->query = vex_http_map_new(0);
  }
  return r;
}
__attribute__((unused)) static vex_E_HttpMethod vex_HttpRequest_method(vex_HttpRequest r) { return (vex_E_HttpMethod){ r->method }; }
__attribute__((unused)) static const char *vex_HttpRequest_path(vex_HttpRequest r) { return vex_apart_share(r->path); }
__attribute__((unused)) static vex_Map vex_HttpRequest_query(vex_HttpRequest r) { return vex_http_map_share(r->query); }
__attribute__((unused)) static vex_Map vex_HttpRequest_headers(vex_HttpRequest r) { return vex_http_map_share(r->headers); }
__attribute__((unused)) static vex_Bytes vex_HttpRequest_body(vex_HttpRequest r) {
  vex_apart_retain(r->body.items);
  return r->body;
}
static Result_String_Error vex_http_body_text(vex_Bytes b) {
  Result_String_Error r = vex_Bytes_to_string(b);
  if (!r.ok) r.error = (VexError){ VEX_KIND_NotUtf8TextError, 0, 0 };
  return r;
}
/* Whether a content type says JSON: application/json, text/json or .../...+json. */
static int vex_http_json_type(const char *t) {
  size_t n = strcspn(t, ";");
  while (n && (t[n - 1] == ' ' || t[n - 1] == '\t')) n--;
  while (n && (*t == ' ' || *t == '\t')) t++, n--;
  const char *main = vex_http_lower(t, n);
  int json = vex_http_type_ok(main) && (strcmp(main, "application/json") == 0 || strcmp(main, "text/json") == 0 || (n > 5 && strcmp(main + n - 5, "+json") == 0 && main[n - 6] != '/'));
  vex_apart_release_text(main);
  return json;
}
/* Whether bytes are UTF-8, where a 0 is a character like another: looked at a part at a time,
   in a copy where each 0 is a 1. A part ends before the start of a character, which is at most
   three bytes back in UTF-8. */
__attribute__((noinline)) static int vex_http_utf8_and_zeros(vex_Bytes b) {
  unsigned char part[4096];
  int64_t n;
  for (const unsigned char *p = b.items, *end = p + b.length; p < end; p += n) {
    n = end - p;
    if (n > (int64_t)sizeof part) {
      n = sizeof part;
      for (int back = 0; back < 3 && (p[n] & 0xC0) == 0x80; back++) n--;
    }
    for (int64_t i = 0; i < n; i++) part[i] = p[i] ? p[i] : 1;
    if (!vex_utf8(part, n)) return 0;
  }
  return 1;
}
/* Whether the body of request.json<Book>() can be read as JSON, with vex_json_parse_body: it
   is said to be, and it is UTF-8. A byte 0 is left for the syntax error, which says where. */
__attribute__((unused)) static int vex_http_json_ok(vex_Map headers, vex_Bytes body, VexError *err) {
  const char *type = vex_http_map_of(headers, "content-type");
  if (!type || !vex_http_json_type(type)) {
    const char *why = type ? vex_concat(4, vex_json_type_wrong, "\"", type, "\".") : vex_concat(1, vex_json_type_missing);
    *err = (VexError){ VEX_KIND_JsonContentTypeError, 0, (void *)why };
    return 0;
  }
  if (vex_utf8(body.items, body.length) || vex_http_utf8_and_zeros(body)) return 1;
  *err = (VexError){ VEX_KIND_JsonNotUtf8Error, 0, 0 };
  return 0;
}
__attribute__((unused)) static Result_String_Error vex_HttpRequest_text(vex_HttpRequest r) { return vex_http_body_text(r->body); }
/* The same request with other headers, which it takes over. */
static struct vex_HttpReq *vex_http_request_like(vex_HttpRequest r, vex_Map headers) {
  struct vex_HttpReq *n = vex_alloc(sizeof *n);
  *n = *r;
  if (n->url) vex_apart_retain(n->url);
  vex_apart_retain(n->path);
  vex_http_map_share(n->query);
  n->headers = headers;
  vex_apart_retain(n->body.items);
  if (n->tls.trust) vex_apart_retain(n->tls.trust);
  return n;
}
__attribute__((unused)) static Result_HttpRequest_Error vex_HttpRequest_with_header(vex_HttpRequest r, vex_E_HttpHeader name, const char *value) {
  const char *lower = vex_http_header_name(name, value);
  if (!lower) return (Result_HttpRequest_Error){ 0, 0, (VexError){ VEX_KIND_InvalidHeaderError, 0, 0 } };
  return (Result_HttpRequest_Error){ 1, vex_http_request_like(r, vex_http_map_set(r->headers, lower, vex_apart_share(value))), (VexError){ 0, 0, 0 } };
}
__attribute__((unused)) static vex_HttpRequest vex_HttpRequest_with_redirects(vex_HttpRequest r, int64_t maximum) {
  struct vex_HttpReq *n = vex_http_request_like(r, vex_http_map_share(r->headers));
  n->redirects = maximum;
  return n;
}

/* Responses. */
__attribute__((noinline)) static void vex_http_response_release(vex_HttpResponse r) {
  if (!vex_drop(r)) return;
  vex_http_map_release(r->headers);
  vex_http_bytes_release(r->body);
  if (r->open) vex_ws_hooks.release(r->open);
  vex_free(r);
}
/* The headers of an answer: its content type, or none when it is 0. */
static vex_Map vex_http_headers(const char *type) {
  vex_Map headers = vex_http_map_new(type != 0);
  if (type) vex_http_map_add(&headers, VEX_TEXT("content-type"), type);
  return headers;
}
#define VEX_HTTP_PLAIN VEX_TEXT("text/plain; charset=utf-8")
static vex_HttpResponse vex_http_response_new(int status, const char *type, vex_Bytes body) {
  struct vex_HttpRes *r = vex_alloc(sizeof *r);
  r->status = status;
  r->broken = 0;
  r->open = 0;
  r->headers = vex_http_headers(type);
  r->body = body;
  return r;
}
/* One whose body is a text, which it takes over. */
static vex_HttpResponse vex_http_response_of(vex_E_HttpStatus status, const char *type, const char *body) {
  vex_HttpResponse r = vex_http_response_new(status.tag, type, vex_String_to_bytes(body));
  vex_apart_release_text(body);
  return r;
}
static vex_HttpResponse vex_http_response_text(vex_E_HttpStatus status, const char *text) {
  return vex_http_response_of(status, VEX_HTTP_PLAIN, text);
}
__attribute__((unused)) static vex_HttpResponse vex_http_response_html(vex_E_HttpStatus status, const char *html) {
  return vex_http_response_of(status, VEX_TEXT("text/html; charset=utf-8"), html);
}
__attribute__((unused)) static vex_HttpResponse vex_http_response_json(vex_E_HttpStatus status, const char *json) {
  return vex_http_response_of(status, VEX_TEXT("application/json"), json);
}
__attribute__((unused)) static vex_HttpResponse vex_http_response_bytes(vex_E_HttpStatus status, vex_Bytes bytes, const char *type) {
  int broken = !vex_http_type_ok(type);
  vex_HttpResponse r = vex_http_response_new(status.tag, type, bytes);
  r->broken = broken;
  return r;
}
__attribute__((unused)) static vex_E_HttpStatus vex_HttpResponse_status(vex_HttpResponse r) { return (vex_E_HttpStatus){ r->status }; }
__attribute__((unused)) static vex_Map vex_HttpResponse_headers(vex_HttpResponse r) { return vex_http_map_share(r->headers); }
__attribute__((unused)) static vex_Bytes vex_HttpResponse_body(vex_HttpResponse r) {
  vex_apart_retain(r->body.items);
  return r->body;
}
__attribute__((unused)) static Result_String_Error vex_HttpResponse_text(vex_HttpResponse r) { return vex_http_body_text(r->body); }
__attribute__((unused)) static Result_HttpResponse_Error vex_HttpResponse_with_header(vex_HttpResponse r, vex_E_HttpHeader name, const char *value) {
  const char *lower = vex_http_header_name(name, value);
  if (!lower) return (Result_HttpResponse_Error){ 0, 0, (VexError){ VEX_KIND_InvalidHeaderError, 0, 0 } };
  struct vex_HttpRes *n = vex_alloc(sizeof *n);
  n->status = r->status;
  n->broken = r->broken && strcmp(lower, "content-type") != 0;
  n->open = r->open;
  if (n->open) vex_apart_retain(n->open);
  n->headers = vex_http_map_set(r->headers, lower, vex_apart_share(value));
  vex_apart_retain(r->body.items);
  n->body = r->body;
  return (Result_HttpResponse_Error){ 1, n, (VexError){ 0, 0, 0 } };
}
__attribute__((unused)) static int64_t vex_HttpStatus_code(vex_E_HttpStatus s) { return vex_http_codes[s.tag]; }
__attribute__((noinline)) static int vex_http_status_of(int code) {
  for (int i = 1; i < (int)(sizeof vex_http_codes / sizeof *vex_http_codes); i++)
    if (vex_http_codes[i] == code) return i;
  return 0;
}
/* The status of an answer whose code is from 200 to 599: a code HttpStatus does not have is
   like the first of its class, as RFC 9110 says (15). */
static int vex_http_status_like(int code) {
  int status = vex_http_status_of(code);
  return status ? status : vex_http_status_of(code / 100 * 100);
}

/* Settings and stops. */
__attribute__((unused)) static vex_HttpServer vex_http_server(vex_T_Port port, int64_t connections, vex_FileSize max_body, vex_Duration header, vex_Duration stop) {
  return (vex_HttpServer){ port.f_value, connections, vex_FileSize_total(max_body), vex_Duration_total(header), vex_Duration_total(stop) };
}
__attribute__((unused)) static vex_Stop vex_http_stop_new(int on_signal) {
  struct vex_StopCell *s = vex_alloc(sizeof *s);
  s->fired = 0;
  s->on_signal = on_signal;
  s->servers = 0;
  return s;
}
static void vex_http_stop_release(vex_Stop s) {
  if (vex_drop(s)) vex_free(s);
}
/* A task waiting on a descriptor or a time goes on now, as if it came. */
static void vex_wait_cut(vex_Task *t) {
  if (t->timer_at) vex_go_on(t);
}
