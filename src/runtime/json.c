/* JSON, in programs that read or write some: a text is first read whole into a tree on the C
   heap (vex_Json), then into the program's type by a function vexc writes for that type,
   which says where a value does not fit: $.books[2].title. vexc --run reads JSON the same
   way, with the same messages (json_parse_text).
   Needs: texts.c, numbers.c, number_texts.c, decimal_division.c, maps.c (keys given twice),
   concat.c, memory.c, out_of_memory.c. */
#include "websocket_client.c"


enum { VEX_JSON_NULL, VEX_JSON_FALSE, VEX_JSON_TRUE, VEX_JSON_NUMBER, VEX_JSON_TEXT, VEX_JSON_LIST, VEX_JSON_OBJECT };
/* A value read from a JSON text: a number keeps its digits as written. */
typedef struct vex_Json {
  int kind;
  char *text;
  int64_t length;
  struct vex_Json *items;
  char **keys;
} vex_Json;
/* Where a value is: the key or the place in its list, then where that is. */
typedef struct vex_JsonPath { const struct vex_JsonPath *up; const char *key; int64_t index; } vex_JsonPath;
/* A text being written, on the C heap, growing as needed. */
typedef struct { char *s; size_t n, cap; } vex_JsonOut;

static void vex_out_add(vex_JsonOut *o, const char *p, size_t n) {
  if (o->n + n + 1 > o->cap) o->s = vex_grow(o->s, &o->cap, o->n + n + 1, 64, 1);
  memcpy(o->s + o->n, p, n);
  o->n += n;
  o->s[o->n] = '\0';
}
static void vex_out_str(vex_JsonOut *o, const char *s) { vex_out_add(o, s, strlen(s)); }
/* A text in quotes, with ", \ and the control characters escaped. What needs no escape is
   copied a run at a time. */
static void vex_out_quoted(vex_JsonOut *o, const char *s) {
  const unsigned char *c = (const unsigned char *)s, *run = c;
  vex_out_add(o, "\"", 1);
  for (;;) {
    while (*c >= 0x20 && *c != '"' && *c != '\\') c++;
    if (c > run) vex_out_add(o, (const char *)run, (size_t)(c - run));
    if (!*c) break;
    char e[8];
    switch (*c) {
      case '"': vex_out_add(o, "\\\"", 2); break;
      case '\\': vex_out_add(o, "\\\\", 2); break;
      case '\b': vex_out_add(o, "\\b", 2); break;
      case '\f': vex_out_add(o, "\\f", 2); break;
      case '\n': vex_out_add(o, "\\n", 2); break;
      case '\r': vex_out_add(o, "\\r", 2); break;
      case '\t': vex_out_add(o, "\\t", 2); break;
      default: snprintf(e, sizeof e, "\\u%04x", *c); vex_out_add(o, e, 6);
    }
    run = ++c;
  }
  vex_out_add(o, "\"", 1);
}
/* The text written, as a Vex text. */
static const char *vex_out_done(vex_JsonOut *o) {
  const char *t = vex_string_part(o->s ? o->s : "", o->n);
  free(o->s);
  return t;
}

static void vex_json_write_Integer(vex_JsonOut *o, int64_t a) {
  char digits[20], *end = digits + sizeof digits, *from = vex_digits(end, a);
  vex_out_add(o, from, (size_t)(end - from));
}
/* The fewest digits that read back as the same Float, and a dot: 2.0, 0.1, 1e+300. */
static void vex_json_write_Float(vex_JsonOut *o, double a) {
  char s[40];
  for (int digits = 15; digits <= 17; digits++) {
    snprintf(s, sizeof s, "%.*g", digits, a);
    if (strtod(s, 0) == a) break;
  }
  vex_float_dot(s);
  vex_out_str(o, s);
}
static void vex_json_write_Decimal(vex_JsonOut *o, vex_Decimal a) {
  const char *s = vex_Decimal_to_string(a);
  vex_out_str(o, s);
  vex_release_text(s);
}
static void vex_json_write_Boolean(vex_JsonOut *o, int a) { vex_out_str(o, a ? "true" : "false"); }
static void vex_json_write_String(vex_JsonOut *o, const char *a) { vex_out_quoted(o, a); }

static void vex_json_free(vex_Json *j) {
  for (int64_t i = 0; i < j->length; i++) {
    vex_json_free(&j->items[i]);
    if (j->keys) free(j->keys[i]);
  }
  free(j->items);
  free(j->keys);
  free(j->text);
}

/* Reading: where the text is, and the first problem met. */
typedef struct { const char *s; size_t at; const char *problem; size_t problem_at; } vex_JsonIn;
#define VEX_JSON_DEPTH 512
static int vex_json_fail(vex_JsonIn *in, size_t at, const char *problem) {
  in->problem = problem;
  in->problem_at = at;
  return 0;
}
static void vex_json_space(vex_JsonIn *in) {
  while (in->s[in->at] == ' ' || in->s[in->at] == '\t' || in->s[in->at] == '\n' || in->s[in->at] == '\r') in->at++;
}
static int vex_json_hex(const char *p, unsigned *v) {
  *v = 0;
  for (int i = 0; i < 4; i++) {
    int d = vex_hex_digit((unsigned char)p[i]);
    if (d < 0) return 0;
    *v = *v * 16 + (unsigned)d;
  }
  return 1;
}
/* A text in quotes, at its opening quote: its characters, unescaped, on the C heap. */
static int vex_json_text(vex_JsonIn *in, char **out) {
  const char *s = in->s;
  size_t i = in->at + 1, n = 0, end = i;
  /* Unescaped, a text is never longer than as written. */
  while (s[end] && s[end] != '"') end += s[end] == '\\' && s[end + 1] ? 2 : 1;
  char *t = vex_malloc(end - i + 1);
  for (;;) {
    unsigned char c = (unsigned char)s[i];
    if (c == '\0') { free(t); return vex_json_fail(in, i, "a text is not closed"); }
    if (c == '"') break;
    if (c < 0x20) { free(t); return vex_json_fail(in, i, "a control character in a text must be escaped"); }
    if (c != '\\') { t[n++] = (char)c; i++; continue; }
    size_t at = i;
    char e = s[i + 1];
    const char *simple = strchr("\"\\/bfnrt", e);
    if (e && simple) {
      t[n++] = "\"\\/\b\f\n\r\t"[simple - "\"\\/bfnrt"];
      i += 2;
      continue;
    }
    if (e != 'u') { free(t); return vex_json_fail(in, at, "this is not an escape: they are \\\", \\\\, \\/, \\b, \\f, \\n, \\r, \\t and \\u"); }
    unsigned u, low;
    if (!vex_json_hex(s + i + 2, &u)) { free(t); return vex_json_fail(in, at, "\\u needs four hexadecimal digits"); }
    i += 6;
    if (u == 0) { free(t); return vex_json_fail(in, at, "a text cannot hold \\u0000"); }
    if (u >= 0xDC00 && u <= 0xDFFF) { free(t); return vex_json_fail(in, at, "a low surrogate must follow a high one"); }
    if (u >= 0xD800 && u <= 0xDBFF) {
      if (s[i] != '\\' || s[i + 1] != 'u' || !vex_json_hex(s + i + 2, &low) || low < 0xDC00 || low > 0xDFFF) {
        free(t);
        return vex_json_fail(in, at, "a high surrogate must be followed by a low one");
      }
      u = 0x10000 + ((u - 0xD800) << 10) + (low - 0xDC00);
      i += 6;
    }
    n = (size_t)(vex_utf8_put(t + n, u) - t);
  }
  t[n] = '\0';
  in->at = i + 1;
  *out = t;
  return 1;
}
static int vex_json_digits(vex_JsonIn *in) {
  if (in->s[in->at] < '0' || in->s[in->at] > '9') return vex_json_fail(in, in->at, "expected a digit");
  while (in->s[in->at] >= '0' && in->s[in->at] <= '9') in->at++;
  return 1;
}
static int vex_json_value(vex_JsonIn *in, vex_Json *out, int depth) {
  const char *s = in->s;
  size_t start = in->at;
  char c = s[start];
  memset(out, 0, sizeof *out);
  if (c == '"') {
    out->kind = VEX_JSON_TEXT;
    return vex_json_text(in, &out->text);
  }
  if (c == '-' || (c >= '0' && c <= '9')) {
    if (c == '-') in->at++;
    if (s[in->at] == '0') in->at++;
    else if (!vex_json_digits(in)) return 0;
    if (s[in->at] == '.') { in->at++; if (!vex_json_digits(in)) return 0; }
    if (s[in->at] == 'e' || s[in->at] == 'E') {
      in->at++;
      if (s[in->at] == '+' || s[in->at] == '-') in->at++;
      if (!vex_json_digits(in)) return 0;
    }
    out->kind = VEX_JSON_NUMBER;
    out->text = vex_malloc(in->at - start + 1);
    memcpy(out->text, s + start, in->at - start);
    out->text[in->at - start] = '\0';
    return 1;
  }
  if (strncmp(s + start, "true", 4) == 0) { out->kind = VEX_JSON_TRUE; in->at += 4; return 1; }
  if (strncmp(s + start, "false", 5) == 0) { out->kind = VEX_JSON_FALSE; in->at += 5; return 1; }
  if (strncmp(s + start, "null", 4) == 0) { out->kind = VEX_JSON_NULL; in->at += 4; return 1; }
  if (c != '[' && c != '{') return vex_json_fail(in, start, "expected a value");
  if (depth >= VEX_JSON_DEPTH) return vex_json_fail(in, start, "the values are nested more than 512 deep");
  int object = c == '{';
  char close = object ? '}' : ']';
  out->kind = object ? VEX_JSON_OBJECT : VEX_JSON_LIST;
  in->at++;
  vex_json_space(in);
  if (s[in->at] == close) { in->at++; return 1; }
  int64_t room = 0;
  for (;;) {
    if (out->length == room) {
      room = room ? 2 * room : 4;
      out->items = vex_realloc(out->items, room * sizeof(vex_Json));
      if (object) out->keys = vex_realloc(out->keys, room * sizeof(char *));
    }
    /* Counted before it is read, so a value read in part is freed with the rest. */
    int64_t k = out->length++;
    memset(&out->items[k], 0, sizeof(vex_Json));
    if (object) {
      out->keys[k] = 0;
      if (s[in->at] != '"') return vex_json_fail(in, in->at, "expected a key in quotes");
      if (!vex_json_text(in, &out->keys[k])) return 0;
      vex_json_space(in);
      if (s[in->at] != ':') return vex_json_fail(in, in->at, "expected \":\"");
      in->at++;
      vex_json_space(in);
    }
    if (!vex_json_value(in, &out->items[k], depth + 1)) return 0;
    vex_json_space(in);
    if (s[in->at] == close) { in->at++; return 1; }
    if (s[in->at] != ',') return vex_json_fail(in, in->at, object ? "expected \",\" or \"}\"" : "expected \",\" or \"]\"");
    in->at++;
    vex_json_space(in);
  }
}
__attribute__((cold)) static VexError vex_json_error(int kind, const char *message) { return (VexError){ kind, 0, (void *)message }; }
/* The whole text, as one value: a JsonSyntaxError says where it stops being JSON. */
static int vex_json_parse(const char *text, vex_Json *out, VexError *err) {
  vex_JsonIn in = { text, 0, 0, 0 };
  vex_json_space(&in);
  int ok = vex_json_value(&in, out, 0);
  if (ok) {
    vex_json_space(&in);
    if (text[in.at]) ok = vex_json_fail(&in, in.at, "expected the end of the text");
  }
  if (ok) return 1;
  vex_json_free(out);
  int64_t line = 1, column = 1;
  for (size_t i = 0; i < in.problem_at; i++) {
    if (text[i] == '\n') { line++; column = 1; }
    else if (((unsigned char)text[i] & 0xC0) != 0x80) column++;
  }
  char where[64];
  snprintf(where, sizeof where, " at line %lld, column %lld.", (long long)line, (long long)column);
  *err = vex_json_error(VEX_KIND_JsonSyntaxError, vex_concat(3, "The text is not JSON: ", in.problem, where));
  return 0;
}

/* $.books[2].title: a key like a name after a dot, any other in brackets and quotes. */
static void vex_json_where_add(vex_JsonOut *o, const vex_JsonPath *p) {
  if (!p->up) { vex_out_add(o, "$", 1); return; }
  vex_json_where_add(o, p->up);
  if (!p->key) {
    char s[32];
    snprintf(s, sizeof s, "[%lld]", (long long)p->index);
    vex_out_str(o, s);
    return;
  }
  const char *k = p->key;
  int plain = (*k >= 'a' && *k <= 'z') || (*k >= 'A' && *k <= 'Z') || *k == '_';
  for (const char *c = k; *c && plain; c++)
    plain = (*c >= 'a' && *c <= 'z') || (*c >= 'A' && *c <= 'Z') || (*c >= '0' && *c <= '9') || *c == '_';
  if (plain) { vex_out_add(o, ".", 1); vex_out_str(o, k); }
  else { vex_out_add(o, "[", 1); vex_out_quoted(o, k); vex_out_add(o, "]", 1); }
}
/* An error whose message is made of parts, with where in the text after "at ". */
static VexError vex_json_fault(int kind, const vex_JsonPath *p, const char *before, const char *quoted, const char *middle, const char *after) {
  vex_JsonOut o = { 0, 0, 0 };
  vex_out_str(&o, before);
  if (quoted) vex_out_quoted(&o, quoted);
  vex_out_str(&o, middle);
  vex_json_where_add(&o, p);
  vex_out_str(&o, after);
  return vex_json_error(kind, vex_out_done(&o));
}
static const char *vex_json_found(const vex_Json *j) {
  switch (j->kind) {
    case VEX_JSON_NULL: return ", found null.";
    case VEX_JSON_FALSE: case VEX_JSON_TRUE: return ", found a boolean.";
    case VEX_JSON_NUMBER: return ", found a number.";
    case VEX_JSON_TEXT: return ", found a text.";
    case VEX_JSON_LIST: return ", found a list.";
    default: return ", found an object.";
  }
}
static int vex_json_wrong(const vex_Json *j, const vex_JsonPath *p, const char *expected, VexError *err) {
  const char *before = vex_concat(3, "Expected ", expected, " at ");
  *err = vex_json_fault(VEX_KIND_JsonTypeError, p, before, 0, "", vex_json_found(j));
  vex_release_text(before);
  return 0;
}
static int vex_json_number_error(const vex_Json *j, const vex_JsonPath *p, const char *why, VexError *err) {
  const char *before = vex_concat(3, "The number ", j->text, " at ");
  *err = vex_json_fault(VEX_KIND_JsonNumberError, p, before, 0, "", why);
  vex_release_text(before);
  return 0;
}
static int vex_json_missing(const vex_JsonPath *p, const char *key, VexError *err) {
  *err = vex_json_fault(VEX_KIND_JsonMissingFieldError, p, "The field ", key, " is missing at ", ".");
  return 0;
}
static int vex_json_not_variant(const vex_Json *j, const vex_JsonPath *p, const char *variants, VexError *err) {
  *err = vex_json_fault(VEX_KIND_JsonVariantError, p, "The text ", j->text, " at ", variants);
  return 0;
}
/* The first key of an object that comes again, or 0. */
static const char *vex_json_repeated(const vex_Json *j) {
  if (j->length < 2) return 0;
  vex_Map m = vex_map_build(j->length, j->keys, j->keys, sizeof(char *), 0, vex_hash_String, vex_key_equals_String);
  const char *repeated = 0;
  for (int64_t i = 0; i < j->length && !repeated; i++) {
    int64_t at = vex_map_find(m, &j->keys[i], sizeof(char *), vex_hash_String, vex_key_equals_String);
    if (((char **)m.keys)[at] != j->keys[i]) repeated = j->keys[i];
  }
  vex_free(m.keys);
  vex_free(m.values);
  vex_free(m.slots);
  return repeated;
}
/* An object, with each key once. */
static int vex_json_object(const vex_Json *j, const vex_JsonPath *p, VexError *err) {
  if (j->kind != VEX_JSON_OBJECT) return vex_json_wrong(j, p, "an object", err);
  const char *repeated = vex_json_repeated(j);
  if (repeated) {
    *err = vex_json_fault(VEX_KIND_JsonDuplicateKeyError, p, "The key ", repeated, " is there twice at ", ".");
    return 0;
  }
  return 1;
}

static int vex_json_read_String(const vex_Json *j, const vex_JsonPath *p, const char **out, VexError *err) {
  if (j->kind != VEX_JSON_TEXT) return vex_json_wrong(j, p, "a text", err);
  *out = vex_string_part(j->text, strlen(j->text));
  return 1;
}
static int vex_json_read_Boolean(const vex_Json *j, const vex_JsonPath *p, int *out, VexError *err) {
  if (j->kind != VEX_JSON_TRUE && j->kind != VEX_JSON_FALSE) return vex_json_wrong(j, p, "a boolean", err);
  *out = j->kind == VEX_JSON_TRUE;
  return 1;
}
/* Only digits, as written: 2 is an Integer, 2.0 and 2e3 are not. */
static int vex_json_read_Integer(const vex_Json *j, const vex_JsonPath *p, int64_t *out, VexError *err) {
  if (j->kind != VEX_JSON_NUMBER) return vex_json_wrong(j, p, "a number", err);
  if (strpbrk(j->text, ".eE")) return vex_json_number_error(j, p, " is not an Integer: it has a fraction or an exponent.", err);
  errno = 0;
  long long n = strtoll(j->text, 0, 10);
  if (errno == ERANGE)
    return vex_json_number_error(j, p, " does not fit in an Integer (from -9223372036854775808 to 9223372036854775807).", err);
  *out = n;
  return 1;
}
static int vex_json_read_Float(const vex_Json *j, const vex_JsonPath *p, double *out, VexError *err) {
  if (j->kind != VEX_JSON_NUMBER) return vex_json_wrong(j, p, "a number", err);
  Result_Float_Error f = vex_float_result(strtod(j->text, 0));
  if (!f.ok) return vex_json_number_error(j, p, " is too large for a Float.", err);
  *out = f.value;
  return 1;
}
/* The digits as written, so no rounding: 2.50 is 250 with a scale of 2, 1.5e2 is 150. */
static int vex_json_read_Decimal(const vex_Json *j, const vex_JsonPath *p, vex_Decimal *out, VexError *err) {
  if (j->kind != VEX_JSON_NUMBER) return vex_json_wrong(j, p, "a number", err);
  const char *c = j->text;
  int negative = *c == '-';
  if (negative) c++;
  uint64_t limit = negative ? (uint64_t)INT64_MAX + 1 : (uint64_t)INT64_MAX, m = 0;
  int64_t scale = 0, fraction = 0;
  int big = 0;
  for (; *c && *c != 'e' && *c != 'E'; c++) {
    if (*c == '.') { fraction = 1; continue; }
    if (m > (limit - (uint64_t)(*c - '0')) / 10) big = 1;
    else m = m * 10 + (uint64_t)(*c - '0');
    if (fraction) scale++;
  }
  if (*c) {
    c++;
    int down = *c == '-';
    if (*c == '+' || *c == '-') c++;
    int64_t e = 0;
    for (; *c; c++) if (e < 100000) e = e * 10 + (*c - '0');
    scale += down ? e : -e;
  }
  for (; scale < 0 && !big && m; scale++) {
    if (m > limit / 10) big = 1;
    else m *= 10;
  }
  if (scale < 0) scale = 0;
  if (big || scale > 18) return vex_json_number_error(j, p, " does not fit in a Decimal (at most 18 digits after the dot).", err);
  out->digits = negative ? (int64_t)(0 - m) : (int64_t)m;
  out->scale = (int)scale;
  return 1;
}
