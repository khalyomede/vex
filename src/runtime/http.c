/* HTTP, in programs that use it: what the server and the client share, which are requests,
   responses, headers and URLs, and the settings of a server. The names of the methods, the
   headers and the statuses are written before this file (see http_tables in vexc.ml).
   Needs: url.c, maps.c, bytes.c, texts.c, concat.c, waiting.c, memory.c, out_of_memory.c. */
#include "tls_tasks.c"


/* HTTP: a server and a client, on the event loop, only in programs that use them.
   A request (vex_HttpRequest), a response (vex_HttpResponse), a Stop and an HttpServer, which
   is only its settings, are counted blocks, shared and released like texts.
   server.serve(until =, handler =) is a frame of the runtime (vex_Serve): it listens, then
   accepts each connection and spawns a task for it, owned by its frame, running another
   frame of the runtime (vex_Conn). That task reads a request, its head within
   header_timeout and its body within header_timeout again, then starts the handler's frame
   and awaits it, writes the response, and reads the next request on the same connection,
   until the client closes it or asks to. The server's frame frees it once it ended
   (vex_conn_ended), since no Vex code awaits it. Answers the server gives without the handler: 400 to a request it cannot
   read, 403 to one from the page of a site that is not in origins (vex_from_elsewhere), 408 to
   one too slow, 413 to a body over max_body_size, 431 to a head over 16 KB, 501 to a method or
   a transfer coding it does not know, 505 to another version than HTTP/1.x.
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
/* Adds a header, its name and its value owned. One given again: its values are joined with
   ", ", as HTTP reads them. */
static void vex_http_header_add(vex_Map *m, const char *name, const char *value) {
  int64_t at = vex_text_map_add(m, name, value);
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
/* The path of a request's target, as a UrlPath has it, and its query: 0, and both are left as they
   were, when one does not decode, or a key of the query comes twice. */
static int vex_http_target(const char *t, size_t n, const char **path, vex_Map *query) {
  size_t q = 0;
  while (q < n && t[q] != '?' && t[q] != '#') q++;
  const char *read = vex_url_path_read(t, q);
  if (!read) return 0;
  size_t end = q;
  while (end < n && t[end] != '#') end++;
  if (!vex_url_query(t + q, t + end, query)) {
    vex_apart_release_text(read);
    return 0;
  }
  *path = read;
  return 1;
}
/* Where a URL leads: its scheme, whether it is safe, its host (without brackets), its host and
   port as written, its port and its target ("/" when it has none). Its texts are owned; 0
   when it is not one. */
typedef struct { int scheme, secure, port; const char *host, *authority, *target; } vex_Address;
static void vex_address_release(vex_Address a) {
  vex_apart_release_text(a.host);
  vex_apart_release_text(a.authority);
  vex_apart_release_text(a.target);
}
static int vex_address_of(const char *url, vex_Address *to) {
  vex_UrlParts p;
  if (!vex_url_parts(url, &p)) return 0;
  size_t n = (size_t)(p.fragment - p.path);
  char *target = vex_alloc(n + 2);
  /* What follows a "#" is not for servers. */
  int slash = p.path == p.query;
  target[0] = '/';
  memcpy(target + slash, p.path, n);
  target[slash + n] = '\0';
  *to = (vex_Address){ p.scheme, VEX_URL_SAFE(p.scheme), p.port, vex_string_part(p.host, (size_t)(p.host_end - p.host)), vex_string_part(p.authority, (size_t)(p.path - p.authority)), target };
  return 1;
}

/* Requests. */
__attribute__((noinline)) static void vex_http_request_release(vex_HttpRequest r) {
  if (!vex_drop(r)) return;
  if (r->url) vex_apart_release_text(r->url);
  vex_apart_release_text(r->path);
  vex_text_map_release(r->query);
  vex_text_map_release(r->headers);
  vex_http_bytes_release(r->body);
  if (r->tls.trust && vex_drop(r->tls.trust)) r->tls.trust->end(r->tls.trust);
  vex_free(r);
}
/* HttpRequest(method =, url =, body =, tls =): its path and query are those of its URL, and its
   query is empty when a name comes twice there. Whether it is a URL to send a request to is
   checked when it is sent. */
static vex_HttpRequest vex_http_request_new(vex_E_HttpMethod method, vex_T_Url url, vex_Bytes body, vex_Tls tls) {
  struct vex_HttpReq *r = vex_alloc(sizeof *r);
  vex_UrlParts p = vex_url_of(url);
  r->method = method.tag;
  r->url = url.f_value;
  r->body = body;
  r->headers = vex_text_map_new(0);
  r->tls = tls;
  r->redirects = 0;
  r->path = vex_Url_path(url).f_value;
  if (!vex_url_query(p.query, p.fragment, &r->query)) r->query = vex_text_map_new(0);
  return r;
}
__attribute__((unused)) static vex_E_HttpMethod vex_HttpRequest_method(vex_HttpRequest r) { return (vex_E_HttpMethod){ r->method }; }
__attribute__((unused)) static vex_T_UrlPath vex_HttpRequest_path(vex_HttpRequest r) { return (vex_T_UrlPath){ vex_apart_share(r->path) }; }
__attribute__((unused)) static vex_Map vex_HttpRequest_query(vex_HttpRequest r) { return vex_text_map_share(r->query); }
__attribute__((unused)) static vex_Map vex_HttpRequest_headers(vex_HttpRequest r) { return vex_text_map_share(r->headers); }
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
  const char *type = vex_text_map_of(headers, "content-type");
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
  vex_text_map_share(n->query);
  n->headers = headers;
  vex_apart_retain(n->body.items);
  if (n->tls.trust) vex_apart_retain(n->tls.trust);
  return n;
}
__attribute__((unused)) static Result_HttpRequest_Error vex_HttpRequest_with_header(vex_HttpRequest r, vex_E_HttpHeader name, const char *value) {
  const char *lower = vex_http_header_name(name, value);
  if (!lower) return (Result_HttpRequest_Error){ 0, 0, (VexError){ VEX_KIND_InvalidHeaderError, 0, 0 } };
  return (Result_HttpRequest_Error){ 1, vex_http_request_like(r, vex_text_map_set(r->headers, lower, vex_apart_share(value))), (VexError){ 0, 0, 0 } };
}
__attribute__((unused)) static vex_HttpRequest vex_HttpRequest_with_redirects(vex_HttpRequest r, int64_t maximum) {
  struct vex_HttpReq *n = vex_http_request_like(r, vex_text_map_share(r->headers));
  n->redirects = maximum;
  return n;
}

/* Responses. */
__attribute__((noinline)) static void vex_http_response_release(vex_HttpResponse r) {
  if (!vex_drop(r)) return;
  vex_text_map_release(r->headers);
  vex_http_bytes_release(r->body);
  if (r->open) vex_ws_hooks.release(r->open);
  vex_free(r);
}
/* The headers of an answer: its content type, or none when it is 0. */
static vex_Map vex_http_headers(const char *type) {
  vex_Map headers = vex_text_map_new(type != 0);
  if (type) vex_text_map_add(&headers, VEX_TEXT("content-type"), type);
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
__attribute__((unused)) static vex_Map vex_HttpResponse_headers(vex_HttpResponse r) { return vex_text_map_share(r->headers); }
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
  n->headers = vex_text_map_set(r->headers, lower, vex_apart_share(value));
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
/* origins are the sites whose pages can send something to the server, and open the paths that
   every site can use. */
struct vex_HttpSettings { int64_t port, connections, max_body, header_limit, stop_limit; vex_List_Url origins; vex_List_UrlPath open; };
__attribute__((unused)) static vex_HttpServer vex_http_server(vex_T_Port port, vex_List_Url origins, vex_List_UrlPath open, int64_t connections, vex_FileSize max_body, vex_Duration header, vex_Duration stop) {
  struct vex_HttpSettings *s = vex_alloc(sizeof *s);
  *s = (struct vex_HttpSettings){ port.f_value, connections, vex_FileSize_total(max_body), vex_Duration_total(header), vex_Duration_total(stop), origins, open };
  return s;
}
__attribute__((unused)) static void vex_http_server_release(vex_HttpServer s) {
  if (!vex_drop(s)) return;
  if (s->origins.items && vex_drop(s->origins.items)) {
    for (int64_t i = 0; i < s->origins.length; i++) vex_apart_release_text(((vex_T_Url *)s->origins.items)[i].f_value);
    vex_free(s->origins.items);
  }
  if (s->open.items && vex_drop(s->open.items)) {
    for (int64_t i = 0; i < s->open.length; i++) vex_apart_release_text(((vex_T_UrlPath *)s->open.items)[i].f_value);
    vex_free(s->open.items);
  }
  vex_free(s);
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
