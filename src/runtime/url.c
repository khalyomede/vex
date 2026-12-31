/* Url, UrlPath, and what else reads a URL or its parts: HTTP, WebSockets and their origins. Their
   types are written by generate: records like those of a program, whose only field is their text.
   vexc.ml reads them in the same way (see url_parts), to check those written in the code.
   Needs: port.c, maps.c, bytes.c, texts.c, concat.c, memory.c. */
#include "port.c"

/* Maps of texts by name, in the order they came: a query, or headers. */
static vex_Map vex_text_map_new(int64_t n) { return vex_map_start(n, sizeof(char *), sizeof(char *)); }
/* Adds a value, unless its name is there already: the place of that one, or -1 once added,
   both texts being then the map's. */
static int64_t vex_text_map_add(vex_Map *m, const char *name, const char *value) {
  uint64_t slot;
  int64_t at = vex_map_look(*m, &name, sizeof name, vex_hash_String, vex_key_equals_String, &slot);
  if (at < 0) vex_map_add(m, &name, &value, sizeof name, sizeof value, vex_hash_String, slot);
  return at;
}
/* The value of a name, still the map's, or 0. */
static const char *vex_text_map_of(vex_Map m, const char *name) {
  int64_t at = vex_map_find(m, &name, sizeof name, vex_hash_String, vex_key_equals_String);
  return at < 0 ? 0 : ((const char **)m.values)[at];
}
static void vex_text_map_release(vex_Map m) {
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
static vex_Map vex_text_map_share(vex_Map m) {
  if (m.keys) vex_apart_retain(m.keys);
  return m;
}
/* The same map with name holding value, in its place when it was there: name and value
   are owned. */
static vex_Map vex_text_map_set(vex_Map m, const char *name, const char *value) {
  vex_Map r = vex_map_copy(m, sizeof(char *), sizeof(char *));
  const char **values = r.values;
  for (int64_t i = 0; i < r.length; i++) {
    vex_apart_retain(((const char **)r.keys)[i]);
    vex_apart_retain(values[i]);
  }
  int64_t at = vex_text_map_add(&r, name, value);
  if (at >= 0) {
    vex_apart_release_text(name);
    vex_apart_release_text(values[at]);
    values[at] = value;
  }
  return r;
}
/* A text of n bytes, when they are UTF-8 without a 0, as every Vex text is; or 0. */
static const char *vex_utf8_text(const char *s, size_t n) {
  Result_String_Error r = vex_Bytes_to_string((vex_Bytes){ (int64_t)n, (unsigned char *)s });
  return r.ok ? r.value : 0;
}
/* A part of a URL decoded: %XX, and + as a space in a query. It is to free, and 0 when it is
   not valid. */
static char *vex_url_bytes(const char *s, size_t n, int plus, size_t *length) {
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
  *length = k;
  return t;
}
/* The same as a text: 0 when it is not UTF-8 too. */
static const char *vex_url_decode(const char *s, size_t n, int plus) {
  size_t k;
  char *t = vex_url_bytes(s, n, plus, &k);
  if (!t) return 0;
  const char *r = vex_utf8_text(t, k);
  free(t);
  return r;
}
/* What the library needs to read a form: see FormBody in src/library. */
__attribute__((unused)) static vex_Maybe_Bytes vex_Bytes_from_url(vex_Bytes a) {
  size_t k;
  char *t = vex_url_bytes((const char *)a.items, (size_t)a.length, 1, &k);
  if (!t) return (vex_Maybe_Bytes){ 0 };
  vex_Bytes *value = vex_alloc(sizeof *value);
  *value = vex_bytes_of((int64_t)k, t);
  free(t);
  return (vex_Maybe_Bytes){ value };
}
__attribute__((unused)) static vex_Bytes vex_Bytes_to_lowercase(vex_Bytes a) {
  vex_Bytes r = vex_bytes_of(a.length, (const char *)a.items);
  for (int64_t i = 0; i < r.length; i++)
    if (r.items[i] >= 'A' && r.items[i] <= 'Z') r.items[i] += 'a' - 'A';
  return r;
}
/* The schemes, by the tag of their UrlScheme, and the port each one has without saying it. */
static const char *const vex_url_schemes[] = { 0, "http", "https", "ws", "wss", "tcp", "postgresql" };
/* 0: the port is always said. */
static const int vex_url_ports[] = { 0, 80, 443, 80, 443, 0, 5432 };
enum { VEX_URL_HTTPS = 2, VEX_URL_WS, VEX_URL_WSS, VEX_URL_TCP, VEX_URL_POSTGRESQL };
#define VEX_URL_SAFE(scheme) ((scheme) == VEX_URL_HTTPS || (scheme) == VEX_URL_WSS)
/* The parts of a URL, in its text. Its host is without the brackets of an IPv6 address, and
   authority is where it starts with them. Its path starts where its host and port end, its
   query at its "?" and its fragment at its "#": a part that is not there is empty. */
typedef struct { int scheme, port; const char *authority, *host, *host_end, *path, *query, *fragment; } vex_UrlParts;
/* The name of a computer: letters, digits, "-", "." and "_". */
static int vex_host_name(const char *s, const char *end) {
  if (s == end) return 0;
  for (; s < end; s++)
    if (!((*s >= 'a' && *s <= 'z') || (*s >= 'A' && *s <= 'Z') || (*s >= '0' && *s <= '9') || *s == '-' || *s == '.' || *s == '_')) return 0;
  return 1;
}
/* Four numbers from 0 to 255, with a dot between them. */
static int vex_ipv4(const char *s, const char *end) {
  for (int i = 0; i < 4; i++) {
    int n = 0;
    const char *from = s;
    while (s < end && s - from < 3 && *s >= '0' && *s <= '9') n = n * 10 + (*s++ - '0');
    if (s == from || n > 255) return 0;
    if (i < 3 && (s == end || *s++ != '.')) return 0;
  }
  return s == end;
}
/* An IPv6 address: eight groups of up to four hexadecimal digits, where "::" stands once for
   groups of zeros, and an IPv4 address may stand for the last two. */
static int vex_ipv6(const char *s, const char *end) {
  int groups = 0, zeros = 0;
  if (end - s >= 2 && s[0] == ':' && s[1] == ':') {
    zeros = 1;
    s += 2;
  }
  while (!(zeros && s == end)) {
    const char *from = s;
    while (s < end && vex_hex_digit((unsigned char)*s) >= 0) s++;
    if (s < end && *s == '.') {
      if (!vex_ipv4(from, end)) return 0;
      groups += 2;
      break;
    }
    if (s == from || s - from > 4) return 0;
    groups++;
    if (s == end) break;
    if (*s++ != ':') return 0;
    if (s < end && *s == ':') {
      if (zeros) return 0;
      zeros = 1;
      s++;
    } else if (s == end) return 0;
  }
  return zeros ? groups < 8 : groups == 8;
}
/* Finds the parts of a URL: 0 when it is not one. The %XX after its host are not read. */
static int vex_url_parts(const char *url, vex_UrlParts *p) {
  size_t n = strcspn(url, ":");
  p->scheme = 0;
  for (int i = 1; i <= VEX_URL_POSTGRESQL; i++)
    if (strlen(vex_url_schemes[i]) == n && strncasecmp(url, vex_url_schemes[i], n) == 0) p->scheme = i;
  if (!p->scheme || strncmp(url + n, "://", 3) != 0) return 0;
  for (const unsigned char *c = (const unsigned char *)url; *c; c++)
    if (*c <= 32 || *c >= 127) return 0;
  const char *a = url + n + 3, *end = a + strcspn(a, "/?#"), *colon;
  if (*a == '[') {
    p->host = a + 1;
    p->host_end = memchr(a, ']', (size_t)(end - a));
    if (!p->host_end || !vex_ipv6(p->host, p->host_end)) return 0;
    colon = p->host_end + 1;
  } else {
    p->host = a;
    colon = p->host_end = a + strcspn(a, ":/?#");
    if (!vex_host_name(p->host, p->host_end)) return 0;
  }
  p->port = vex_url_ports[p->scheme];
  if (colon < end) {
    if (*colon != ':') return 0;
    p->port = 0;
    for (const char *c = colon + 1; c < end; c++) {
      if (*c < '0' || *c > '9' || p->port > 65535) return 0;
      p->port = p->port * 10 + (*c - '0');
    }
  }
  if (p->port < 1 || p->port > 65535) return 0;
  p->authority = a;
  p->path = end;
  p->query = end + strcspn(end, "?#");
  p->fragment = p->query + strcspn(p->query, "#");
  return 1;
}
/* The values of a query, from its "?" to end: 0, and *query is left as it was, when a name
   comes twice, or one does not decode. */
static int vex_url_query(const char *from, const char *end, vex_Map *query) {
  vex_Map values = vex_text_map_new(0);
  while (from < end) {
    const char *part = from + 1, *next = memchr(part, '&', (size_t)(end - part));
    from = next ? next : end;
    if (part == from) continue;
    const char *equal = memchr(part, '=', (size_t)(from - part)), *name_end = equal ? equal : from, *value = equal ? equal + 1 : from;
    const char *k = vex_url_decode(part, (size_t)(name_end - part), 1);
    const char *v = k ? vex_url_decode(value, (size_t)(from - value), 1) : 0;
    if (!v || vex_text_map_add(&values, k, v) >= 0) {
      if (k) vex_apart_release_text(k);
      if (v) vex_apart_release_text(v);
      vex_text_map_release(values);
      return 0;
    }
  }
  *query = values;
  return 1;
}

/* A Url from a text, which it takes over. */
static Result_Url_Error vex_Url_of(const char *value) {
  vex_UrlParts p;
  const char *decoded = vex_url_parts(value, &p) ? vex_url_decode(p.path, strlen(p.path), 0) : 0;
  if (!decoded) {
    vex_apart_release_text(value);
    return (Result_Url_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_InvalidUrlError) };
  }
  vex_apart_release_text(decoded);
  return (Result_Url_Error){ .ok = 1, .value = { value } };
}
/* The same from a text known only while running: one that is written in the code is read while
   compiling. */
__attribute__((unused)) static Result_Url_Error vex_String_to_url(const char *text) { return vex_Url_of(vex_apart_share(text)); }
/* The parts of one that was checked. */
static vex_UrlParts vex_url_of(vex_T_Url url) {
  vex_UrlParts p = { 0 };
  vex_url_parts(url.f_value, &p);
  return p;
}
static vex_E_UrlScheme vex_Url_scheme(vex_T_Url url) { return (vex_E_UrlScheme){ vex_url_of(url).scheme }; }
static const char *vex_Url_host(vex_T_Url url) {
  vex_UrlParts p = vex_url_of(url);
  return vex_string_part(p.host, (size_t)(p.host_end - p.host));
}
static vex_T_Port vex_Url_port(vex_T_Url url) { return (vex_T_Port){ vex_url_of(url).port }; }
static Result_Map_String_String_Error vex_Url_query(vex_T_Url url) {
  vex_UrlParts p = vex_url_of(url);
  Result_Map_String_String_Error r = { .ok = 1 };
  if (!vex_url_query(p.query, p.fragment, &r.value)) r = (Result_Map_String_String_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_DuplicateKeyError) };
  return r;
}
static const char *vex_Url_to_string(vex_T_Url url) { return vex_apart_share(url.f_value); }

/* What is never written %XX, as in RFC 3986: every other character could mean something else. */
static inline int vex_url_kept(unsigned char c) {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '.' || c == '-' || c == '_' || c == '~';
}
/* Writes a text in a part of a URL: at p, or nowhere when p is 0. How long it is. */
static size_t vex_url_put(char *p, const char *text) {
  /* "." and "..", alone between two "/", would be the folder itself and the one above. */
  int dots = strcmp(text, ".") == 0 || strcmp(text, "..") == 0;
  size_t n = 0;
  for (const unsigned char *c = (const unsigned char *)text; *c; c++) {
    int kept = vex_url_kept(*c) && !dots;
    if (p && kept) p[n] = (char)*c;
    else if (p) {
      p[n] = '%';
      p[n + 1] = "0123456789ABCDEF"[*c >> 4];
      p[n + 2] = "0123456789ABCDEF"[*c & 15];
    }
    n += kept ? 1 : 3;
  }
  return n;
}
static size_t vex_url_put_path(char *p, vex_List_String segments) {
  size_t n = 0;
  for (int64_t i = 0; i < segments.length; i++) {
    if (p) p[n] = '/';
    n += 1 + vex_url_put(p ? p + n + 1 : 0, ((const char **)segments.items)[i]);
  }
  return n;
}
/* A UrlPath: the text of a path as a URL has it, always written by vex_url_put_path. It is "/" when
   there is no segment, or only an empty one. */
static vex_T_UrlPath vex_UrlPath_of(vex_List_String segments) {
  size_t n = vex_url_put_path(0, segments);
  if (n <= 1) return (vex_T_UrlPath){ VEX_TEXT("/") };
  char *path = vex_alloc(n + 1);
  vex_url_put_path(path, segments);
  path[n] = '\0';
  return (vex_T_UrlPath){ path };
}
/* The segments of a path that starts with "/" and has n characters: 0 when one does not decode. */
static int vex_url_segments(const char *s, size_t n, vex_List_String *segments) {
  const char *end = s + n;
  int64_t length = 0, i = 0;
  for (const char *c = s; c < end; c++) length += *c == '/';
  const char **items = vex_alloc((size_t)length * sizeof *items);
  while (s < end) {
    const char *from = s + 1, *next = memchr(from, '/', (size_t)(end - from));
    s = next ? next : end;
    if (!(items[i] = vex_url_decode(from, (size_t)(s - from), 0))) {
      while (i) vex_apart_release_text(items[--i]);
      vex_free(items);
      return 0;
    }
    i++;
  }
  *segments = (vex_List_String){ length, items };
  return 1;
}
static vex_List_String vex_UrlPath_segments(vex_T_UrlPath path) {
  vex_List_String segments = { 0, 0 };
  if (path.f_value[1]) vex_url_segments(path.f_value, strlen(path.f_value), &segments);
  return segments;
}
/* How a UrlPath writes the n characters of a path that a URL or a request has, which starts with
   "/" or is empty: 0 when it does not decode. Most of them are written that way already: letters,
   digits, "-", "_", "~", and "." but in the segments "." and "..". */
static const char *vex_url_path_read(const char *s, size_t n) {
  size_t from = 1, i = 1;
  if (n <= 1) return VEX_TEXT("/");
  for (;; i++) {
    if (i == n || s[i] == '/') {
      if (i - from <= 2 && i > from && s[from] == '.' && s[i - 1] == '.') break;
      if (i == n) return vex_string_part(s, n);
      from = i + 1;
    } else if (!vex_url_kept((unsigned char)s[i])) break;
  }
  vex_List_String segments;
  if (!vex_url_segments(s, n, &segments)) return 0;
  const char *path = vex_UrlPath_of(segments).f_value;
  for (int64_t k = 0; k < segments.length; k++) vex_apart_release_text(((const char **)segments.items)[k]);
  vex_free(segments.items);
  return path;
}
static vex_T_UrlPath vex_Url_path(vex_T_Url url) {
  vex_UrlParts p = vex_url_of(url);
  return (vex_T_UrlPath){ vex_url_path_read(p.path, (size_t)(p.query - p.path)) };
}
/* Whether the segments of a path start with those of value: every path starts with "/", which has
   none. */
static int vex_UrlPath_starts_with(vex_T_UrlPath path, vex_T_UrlPath value) {
  size_t n = strlen(value.f_value);
  return n == 1 || (strncmp(path.f_value, value.f_value, n) == 0 && (path.f_value[n] == '\0' || path.f_value[n] == '/'));
}
static const char *vex_UrlPath_to_string(vex_T_UrlPath path) { return vex_apart_share(path.f_value); }
/* As it is written in a program, for Assert.equal. */
__attribute__((cold)) static const char *vex_UrlPath_shown(vex_T_UrlPath path) {
  const char *s = path.f_value, *shown = VEX_TEXT("UrlPath(segments = [");
  if (!s[1]) return VEX_TEXT("UrlPath.root()");
  while (*s) {
    size_t n = strcspn(++s, "/");
    const char *segment = vex_url_decode(s, n, 0), *before = shown;
    s += n;
    shown = vex_concat(4, before, "\"", segment, *s ? "\", " : "\"])");
    vex_apart_release_text(before);
    vex_apart_release_text(segment);
  }
  return shown;
}
static size_t vex_url_put_query(char *p, vex_Map values) {
  size_t n = 0;
  for (int64_t i = 0; i < values.length; i++) {
    if (p) p[n] = i ? '&' : '?';
    n += 1 + vex_url_put(p ? p + n + 1 : 0, ((const char **)values.keys)[i]);
    if (p) p[n] = '=';
    n += 1 + vex_url_put(p ? p + n + 1 : 0, ((const char **)values.values)[i]);
  }
  return n;
}
/* A URL starting with the n first characters of start, then with this query, and ending with rest. */
static vex_T_Url vex_url_made(const char *start, size_t n, vex_Map query, const char *rest) {
  size_t in_query = vex_url_put_query(0, query), last = strlen(rest);
  char *url = vex_alloc(n + in_query + last + 1);
  memcpy(url, start, n);
  vex_url_put_query(url + n, query);
  memcpy(url + n + in_query, rest, last + 1);
  return (vex_T_Url){ url };
}
/* The path "/" writes nothing. */
static vex_T_Url vex_Url_with_path(vex_T_Url url, vex_T_UrlPath path) {
  vex_UrlParts p = vex_url_of(url);
  size_t before = (size_t)(p.path - url.f_value), n = path.f_value[1] ? strlen(path.f_value) : 0;
  char *made = vex_alloc(before + n + strlen(p.query) + 1);
  memcpy(made, url.f_value, before);
  memcpy(made + before, path.f_value, n);
  strcpy(made + before + n, p.query);
  return (vex_T_Url){ made };
}
static vex_T_Url vex_Url_with_query(vex_T_Url url, vex_Map values) {
  vex_UrlParts p = vex_url_of(url);
  return vex_url_made(url.f_value, (size_t)(p.query - url.f_value), values, p.fragment);
}
static vex_T_Url vex_Url_with_port(vex_T_Url url, vex_T_Port port) {
  vex_UrlParts p = vex_url_of(url);
  char number[16];
  int n = snprintf(number, sizeof number, ":%d", (int)port.f_value);
  size_t before = (size_t)(p.host_end + (*p.host_end == ']') - url.f_value);
  char *made = vex_alloc(before + (size_t)n + strlen(p.path) + 1);
  memcpy(made, url.f_value, before);
  memcpy(made + before, number, (size_t)n);
  strcpy(made + before + n, p.path);
  return (vex_T_Url){ made };
}
/* Url(...), when a part is known only while running: url_from_parts in vexc.ml makes the others.
   vex_domains has the domains that the program can give, by the tag of their Domain. */
static Result_Url_Error vex_Url_from_parts(vex_E_UrlScheme scheme, const char *base, vex_Maybe_Domain domain, vex_Maybe_Port port, vex_T_UrlPath path, vex_Map query) {
  const char *end = base + strlen(base);
  int ipv6 = vex_ipv6(base, end), valid = ipv6 || vex_host_name(base, end);
  char number[16] = "";
  if (!valid || (domain.value && (ipv6 || vex_ipv4(base, end))) || (!port.value && !vex_url_ports[scheme.tag])) return (Result_Url_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_InvalidUrlError) };
  if (port.value) snprintf(number, sizeof number, ":%d", (int)((vex_T_Port *)port.value)->f_value);
  const char *start = vex_concat(9, vex_url_schemes[scheme.tag], "://", ipv6 ? "[" : "", base, ipv6 ? "]" : "", domain.value ? "." : "",
                                 domain.value ? vex_domains[((vex_E_Domain *)domain.value)->tag] : "", number, path.f_value[1] ? path.f_value : "");
  Result_Url_Error made = { .ok = 1, .value = vex_url_made(start, strlen(start), query, "") };
  vex_apart_release_text(start);
  return made;
}
/* The UrlSchemeError of a request, named with what it takes, whose URL starts otherwise. */
__attribute__((cold)) static VexError vex_url_scheme_error(const char *takes, int scheme) {
  return (VexError){ VEX_KIND_UrlSchemeError, 0, (void *)vex_concat(4, takes, ", and this one starts with ", vex_url_schemes[scheme], "://.") };
}
