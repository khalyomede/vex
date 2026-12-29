/* JSON, in programs that read or write some. A text is read once, from its start to its end,
   straight into the program's types: a table that vexc writes for each type says how, and a
   value that does not fit is an error saying where it is: $.books[2].title. vexc --run reads
   JSON into a tree first (json_parse_text), and gives the same values and the same messages.
   Needs: texts.c, numbers.c, conversions.c, number_texts.c, decimal_division.c, maps.c (keys
   given twice), memory.c, out_of_memory.c. */
#include "websocket_client.c"


/* A text being written, in the block it will keep, which grows as needed. */
typedef struct { char *s; size_t n, cap; } vex_JsonOut;

__attribute__((noinline)) static void vex_out_grow(vex_JsonOut *o, size_t least) {
  if (!o->cap) o->cap = 240;
  while (o->cap < least) o->cap *= 2;
  o->s = o->s ? vex_resize(o->s, o->cap) : vex_alloc(o->cap);
}
static void vex_out_add(vex_JsonOut *o, const char *p, size_t n) {
  if (o->n + n + 1 > o->cap) vex_out_grow(o, o->n + n + 1);
  memcpy(o->s + o->n, p, n);
  o->n += n;
  o->s[o->n] = '\0';
}
static void vex_out_str(vex_JsonOut *o, const char *s) { vex_out_add(o, s, strlen(s)); }
/* A text in quotes, with ", \ and the control characters escaped. What needs no escape is
   copied a run at a time. */
VEX_CLANG_APART static void vex_out_quoted(vex_JsonOut *o, const char *s) {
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
/* The text written, as a Vex text, without the room left: a long one is cut where it is, and a
   short one goes to a new block, which is faster. */
static const char *vex_out_done(vex_JsonOut *o) {
  if (o->n > 1024) return vex_resize(o->s, o->n + 1);
  const char *t = vex_string_part(o->s ? o->s : "", o->n);
  if (o->s) vex_free(o->s);
  return t;
}

VEX_CLANG_APART static void vex_json_write_Integer(vex_JsonOut *o, int64_t a) {
  char digits[20], *end = digits + sizeof digits, *from = vex_digits(end, a);
  vex_out_add(o, from, (size_t)(end - from));
}
/* The fewest digits that read back as the same Float, from 15, and a dot: 2.0, 0.1, 1e+300. */
VEX_CLANG_APART static void vex_json_write_Float(vex_JsonOut *o, double a) {
  char s[40];
  double size = fabs(a), read;
  int places = vex_float_places(size, 1e-4);
  if (places >= 0) {
    /* When its 15 digits, a whole number, divided by the same power of ten are a again, they
       are what snprintf would write: no other number of 15 digits reads back as a. */
    uint64_t digits = (uint64_t)(size * vex_tens[places] + 0.5);
    int back = (double)digits / vex_tens[places] == size;
    /* If not, 16 digits may do, and 17 always do. */
    while (!back) back = vex_float_rounded(size, ++places, &digits);
    char *end = s + sizeof s, *from = vex_float_digits(end, digits, places, signbit(a));
    vex_out_add(o, from, (size_t)(end - from));
    return;
  }
  /* 17 digits always read back as the same Float. */
  for (int digits = 15;; digits++) {
    snprintf(s, sizeof s, "%.*g", digits, a);
    if (digits == 17 || (vex_float_read(s, &read) && read == a)) break;
  }
  vex_float_dot(s);
  vex_out_str(o, s);
}
VEX_CLANG_APART static void vex_json_write_Decimal(vex_JsonOut *o, vex_Decimal a) {
  char digits[21], *end = digits + sizeof digits, *from = vex_decimal_digits(end, a);
  vex_out_add(o, from, (size_t)(end - from));
}
static void vex_json_write_Boolean(vex_JsonOut *o, int a) { vex_out_str(o, a ? "true" : "false"); }
static void vex_json_write_String(vex_JsonOut *o, const char *a) { vex_out_quoted(o, a); }
/* Dates and times are their ISO texts, in quotes. */
static void vex_out_iso(vex_JsonOut *o, char *s, char *end) {
  s[0] = '"';
  *end = '"';
  vex_out_add(o, s, (size_t)(end + 1 - s));
}
static void vex_json_write_Port(vex_JsonOut *o, vex_T_Port a) { vex_json_write_Integer(o, a.f_value); }
static void vex_json_write_Url(vex_JsonOut *o, vex_T_Url a) { vex_out_quoted(o, a.f_value); }
static void vex_json_write_Date(vex_JsonOut *o, vex_T_Date a) { char s[VEX_ISO_LENGTH + 2]; vex_out_iso(o, s, vex_put_date(s + 1, a)); }
static void vex_json_write_Time(vex_JsonOut *o, vex_T_Time a) { char s[VEX_ISO_LENGTH + 2]; vex_out_iso(o, s, vex_put_time(s + 1, a)); }
static void vex_json_write_DateTime(vex_JsonOut *o, vex_T_DateTime a) { char s[VEX_ISO_LENGTH + 2]; vex_out_iso(o, s, vex_put_date_time(s + 1, a)); }
static void vex_json_write_Instant(vex_JsonOut *o, int64_t a) { char s[VEX_ISO_LENGTH + 2]; vex_out_iso(o, s, vex_put_instant(s + 1, a)); }

/* Reading. A type is read by the function its table names, which goes past the value and gives
   1, or 0 when it could not, holding nothing then. */
typedef struct vex_JsonIn vex_JsonIn;
typedef struct vex_JsonType vex_JsonType;
typedef struct { const char *key; size_t length, place; const vex_JsonType *type; } vex_JsonField;
struct vex_JsonType {
  int (*read)(vex_JsonIn *in, void *out, const vex_JsonType *t);
  void (*release)(void *value, const vex_JsonType *t); /* 0 when it holds nothing on the heap */
  size_t size;                  /* of a value, in bytes */
  const vex_JsonType *of;       /* the value of a Maybe or of a Map, the items of a list */
  int64_t count;                /* how many fields or variants it has */
  const vex_JsonField *fields;  /* in the order they are declared */
  const char *const *variants;  /* the same: a variant's tag is its place, from 1 */
  const char *name;             /* of an enumerable, or what an ISO text must be */
};
/* Where a value is in the list or the object that holds it: its place, or its key, right
   after the quote that opens it in the text. */
typedef struct { const char *key; int64_t index; } vex_JsonStep;
/* A text being read. Two things can go wrong. The text can stop being JSON: this is the error,
   whatever else was found, and nothing is read any more. Or a value does not fit its type:
   the rest is then only checked, and what holds the value adds where it is, from the inside
   out. An object with a key twice comes before anything wrong inside it, so it replaces
   what was found there. */
struct vex_JsonIn {
  const char *at, *end;         /* where reading is, and the 0 after the text: a body may hold others */
  const char *problem, *problem_at;
  int depth;                    /* how many lists and objects are open */
  int kind;                     /* the error of a value that does not fit, or 0 */
  int64_t steps_length;
  vex_JsonStep *steps;          /* where it is, from the inside: VEX_JSON_DEPTH at most */
  vex_JsonOut message;          /* what to say before where it is */
  const char *after;            /* and after */
  const vex_JsonType *type;     /* what a text is not: a variant of an enumerable, or a date */
  const char **others;          /* the keys that are no field's, in the objects being read */
  size_t others_length, others_room;
  char *plain;                  /* the last key or variant that was written with escapes, without */
  size_t plain_room;
};
#define VEX_JSON_DEPTH 512
/* Only the first problem counts. Reading goes to the end, where nothing more is found. */
__attribute__((cold, noinline)) static int vex_json_fail(vex_JsonIn *in, const char *at, const char *problem) {
  if (!in->problem) {
    in->problem = problem;
    in->problem_at = at;
  }
  in->at = in->end;
  return 0;
}
static inline void vex_json_space(vex_JsonIn *in) {
  const char *p = in->at;
  while ((unsigned char)*p <= ' ' && (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r')) p++;
  in->at = p;
}
static int vex_json_hex(const char *p, uint32_t *v) {
  *v = 0;
  for (int i = 0; i < 4; i++) {
    int d = vex_hex_digit((unsigned char)p[i]);
    if (d < 0) return 0;
    *v = *v * 16 + (uint32_t)d;
  }
  return 1;
}
/* The code point of the escape at p, which goes past it: 0, or why it is not one. */
static const char *vex_json_escape(const char **p, uint32_t *point) {
  const char *s = *p;
  uint32_t low;
  *p += 2;
  switch (s[1]) {
    case '"': case '\\': case '/': *point = (unsigned char)s[1]; return 0;
    case 'b': *point = '\b'; return 0;
    case 'f': *point = '\f'; return 0;
    case 'n': *point = '\n'; return 0;
    case 'r': *point = '\r'; return 0;
    case 't': *point = '\t'; return 0;
    case 'u': break;
    default: return "this is not an escape: they are \\\", \\\\, \\/, \\b, \\f, \\n, \\r, \\t and \\u";
  }
  if (!vex_json_hex(s + 2, point)) return "\\u needs four hexadecimal digits";
  if (*point == 0) return "a text cannot hold \\u0000";
  if (*point >= 0xDC00 && *point <= 0xDFFF) return "a low surrogate must follow a high one";
  *p += 4;
  if (*point < 0xD800 || *point > 0xDBFF) return 0;
  if (s[6] != '\\' || s[7] != 'u' || !vex_json_hex(s + 8, &low) || low < 0xDC00 || low > 0xDFFF)
    return "a high surrogate must be followed by a low one";
  *point = 0x10000 + ((*point - 0xD800) << 10) + (low - 0xDC00);
  *p += 6;
  return 0;
}
/* A text in quotes: its characters as written, and how many bytes they take without escapes,
   always fewer when there are some. */
typedef struct { const char *from; size_t written, length; } vex_JsonText;
/* Goes past a text, at the quote that opens it. */
static int vex_json_text(vex_JsonIn *in, vex_JsonText *t) {
  const uint64_t ones = 0x0101010101010101ULL;
  const char *p = in->at + 1;
  size_t less = 0;
  t->from = p;
  for (;;) {
    /* Eight characters at once, as long as none of them is a quote, a backslash or a control
       character, then one by one. */
    while (in->end - p >= 8) {
      uint64_t eight;
      memcpy(&eight, p, 8);
      uint64_t quote = eight ^ ones * '"', backslash = eight ^ ones * '\\';
      if ((((eight - ones * 0x20) & ~eight) | ((quote - ones) & ~quote) | ((backslash - ones) & ~backslash)) & ones * 0x80) break;
      p += 8;
    }
    while ((unsigned char)*p >= 0x20 && *p != '"' && *p != '\\') p++;
    if (*p == '"') break;
    if (p == in->end) return vex_json_fail(in, p, "a text is not closed");
    if (*p != '\\') return vex_json_fail(in, p, "a control character in a text must be escaped");
    const char *escape = p;
    uint32_t c;
    const char *problem = vex_json_escape(&p, &c);
    if (problem) return vex_json_fail(in, escape, problem);
    less += (size_t)(p - escape) - (c < 0x80 ? 1 : c < 0x800 ? 2 : c < 0x10000 ? 3 : 4);
  }
  t->written = (size_t)(p - t->from);
  t->length = t->written - less;
  in->at = p + 1;
  return 1;
}
/* Writes the characters of a text without its escapes, then a 0. */
static void vex_json_unescape(vex_JsonText t, char *to) {
  const char *p = t.from, *end = p + t.written;
  while (t.written != t.length && p < end) {
    const char *escape = memchr(p, '\\', (size_t)(end - p));
    if (!escape) break;
    memcpy(to, p, (size_t)(escape - p));
    to += escape - p;
    p = escape;
    uint32_t c;
    vex_json_escape(&p, &c);
    to = vex_utf8_put(to, c);
  }
  memcpy(to, p, (size_t)(end - p));
  to[end - p] = '\0';
}
static const char *vex_json_string(vex_JsonText t) {
  char *s = vex_alloc(t.length + 1);
  vex_json_unescape(t, s);
  return s;
}
/* The characters of a key or of a variant, only until the next one: from the text itself when
   nothing is escaped there. */
static const char *vex_json_plain(vex_JsonIn *in, vex_JsonText t) {
  if (t.written == t.length) return t.from;
  in->plain = vex_grow(in->plain, &in->plain_room, t.length + 1, 64, 1);
  vex_json_unescape(t, in->plain);
  return in->plain;
}
/* Where the digits at p end: at least one is expected. */
static const char *vex_json_digits(vex_JsonIn *in, const char *p) {
  if (*p < '0' || *p > '9') {
    vex_json_fail(in, p, "expected a digit");
    return in->end;
  }
  while (*p >= '0' && *p <= '9') p++;
  return p;
}
/* Goes past a number, at its sign or its first digit: whether it is only that, digits. */
static int vex_json_number(vex_JsonIn *in, int *whole) {
  const char *p = in->at;
  *whole = 1;
  if (*p == '-') p++;
  p = *p == '0' ? p + 1 : vex_json_digits(in, p);
  if (*p == '.') {
    *whole = 0;
    p = vex_json_digits(in, p + 1);
  }
  if (*p == 'e' || *p == 'E') {
    *whole = 0;
    p++;
    p = vex_json_digits(in, *p == '+' || *p == '-' ? p + 1 : p);
  }
  in->at = p;
  return !in->problem;
}
/* Goes in a list or an object, at what opens it: whether it holds something. */
__attribute__((noinline)) static int vex_json_open(vex_JsonIn *in, char close) {
  if (in->depth == VEX_JSON_DEPTH) return vex_json_fail(in, in->at, "the values are nested more than 512 deep");
  in->at++;
  vex_json_space(in);
  if (*in->at == close) {
    in->at++;
    return 0;
  }
  in->depth++;
  return 1;
}
/* After something it holds: whether another one comes. If not, reading is past its end. */
static inline int vex_json_next(vex_JsonIn *in, char close) {
  vex_json_space(in);
  if (*in->at == ',') {
    in->at++;
    vex_json_space(in);
    return 1;
  }
  if (*in->at != close) return vex_json_fail(in, in->at, close == '}' ? "expected \",\" or \"}\"" : "expected \",\" or \"]\"");
  in->at++;
  in->depth--;
  return 0;
}
/* Goes past a key and its colon. */
static int vex_json_key(vex_JsonIn *in, vex_JsonText *key) {
  if (*in->at != '"') return vex_json_fail(in, in->at, "expected a key in quotes");
  if (!vex_json_text(in, key)) return 0;
  vex_json_space(in);
  if (*in->at != ':') return vex_json_fail(in, in->at, "expected \":\"");
  in->at++;
  vex_json_space(in);
  return 1;
}
/* Goes past any value, which is only checked. */
static int vex_json_skip(vex_JsonIn *in) {
  static const char *const words[] = { "true", "false", "null" };
  vex_JsonText text;
  int whole;
  char c = *in->at;
  if (c == '"') return vex_json_text(in, &text);
  if (c == '-' || (c >= '0' && c <= '9')) return vex_json_number(in, &whole);
  if (c == '[' || c == '{') {
    char close = c == '[' ? ']' : '}';
    for (int more = vex_json_open(in, close); more; more = vex_json_next(in, close))
      if (c == '[' || vex_json_key(in, &text)) vex_json_skip(in);
    return !in->problem;
  }
  for (int i = 0; i < 3; i++) {
    size_t n = strlen(words[i]);
    if (strncmp(in->at, words[i], n) == 0) {
      in->at += n;
      return 1;
    }
  }
  return vex_json_fail(in, in->at, "expected a value");
}

/* A value does not fit its type: the message starts with before. */
__attribute__((cold)) static void vex_json_fault(vex_JsonIn *in, int kind, const char *before, const char *after) {
  in->kind = kind;
  in->type = 0;
  in->steps_length = 0;
  in->message.n = 0;
  in->after = after;
  vex_out_str(&in->message, before);
}
/* It is in a list or an object, there. */
__attribute__((cold)) static void vex_json_inside(vex_JsonIn *in, const char *key, int64_t index) {
  if (in->problem) return;
  if (!in->steps) in->steps = vex_malloc(VEX_JSON_DEPTH * sizeof *in->steps);
  in->steps[in->steps_length++] = (vex_JsonStep){ key, index };
}
/* Another value than the one expected, at its start: goes past it. */
__attribute__((cold, noinline)) static int vex_json_wrong(vex_JsonIn *in, const char *expected) {
  const char *found = ", found a number.";
  switch (*in->at) {
    case 'n': found = ", found null."; break;
    case 't': case 'f': found = ", found a boolean."; break;
    case '"': found = ", found a text."; break;
    case '[': found = ", found a list."; break;
    case '{': found = ", found an object."; break;
  }
  if (!vex_json_skip(in)) return 0;
  vex_json_fault(in, VEX_KIND_JsonTypeError, "Expected ", found);
  vex_out_str(&in->message, expected);
  vex_out_str(&in->message, " at ");
  return 0;
}
/* The number from there to where reading is does not fit. */
__attribute__((cold)) static int vex_json_number_error(vex_JsonIn *in, const char *from, const char *why) {
  vex_json_fault(in, VEX_KIND_JsonNumberError, "The number ", why);
  vex_out_add(&in->message, from, (size_t)(in->at - from));
  vex_out_str(&in->message, " at ");
  return 0;
}
__attribute__((cold)) static void vex_json_twice(vex_JsonIn *in, const char *key) {
  vex_json_fault(in, VEX_KIND_JsonDuplicateKeyError, "The key ", ".");
  vex_out_quoted(&in->message, key);
  vex_out_str(&in->message, " is there twice at ");
}
/* A key of the text, from right after the quote that opens it. */
__attribute__((cold)) static const char *vex_json_key_text(const vex_JsonIn *in, const char *from) {
  vex_JsonIn again = { .at = from - 1, .end = in->end };
  vex_JsonText t;
  vex_json_text(&again, &t);
  return vex_json_string(t);
}

static int vex_json_read_String(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  (void)t;
  vex_JsonText text;
  if (*in->at != '"') return vex_json_wrong(in, "a text");
  if (!vex_json_text(in, &text)) return 0;
  *(const char **)out = vex_json_string(text);
  return 1;
}
static void vex_json_release_String(void *value, const vex_JsonType *t) {
  (void)t;
  vex_release_text(*(const char **)value);
}
static int vex_json_read_Boolean(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  (void)t;
  char c = *in->at;
  if (c != 't' && c != 'f') return vex_json_wrong(in, "a boolean");
  *(int *)out = c == 't';
  return vex_json_skip(in);
}
static inline int vex_json_at_number(const vex_JsonIn *in) { return *in->at == '-' || (*in->at >= '0' && *in->at <= '9'); }
/* Only digits, as written: 2 is an Integer, 2.0 and 2e3 are not. */
static int vex_json_read_Integer(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  (void)t;
  const char *from = in->at, *first = from + (*from == '-'), *p = first;
  int whole, large = 0;
  if (!vex_json_at_number(in)) return vex_json_wrong(in, "a number");
  /* Counted below 0, where there is room for one more. */
  int64_t n = 0;
  for (; *p >= '0' && *p <= '9'; p++) {
    large |= __builtin_mul_overflow(n, 10, &n);
    large |= __builtin_sub_overflow(n, *p - '0', &n);
  }
  in->at = p;
  /* No digit, digits after a first 0, or more than digits. */
  if (p == first || (*first == '0' && p > first + 1) || *p == '.' || *p == 'e' || *p == 'E') {
    in->at = from;
    if (!vex_json_number(in, &whole)) return 0;
    if (!whole) return vex_json_number_error(in, from, " is not an Integer: it has a fraction or an exponent.");
    n = large = 0;
  }
  if (*from != '-') large |= __builtin_sub_overflow(0, n, &n);
  if (large) return vex_json_number_error(in, from, " does not fit in an Integer (from -9223372036854775808 to 9223372036854775807).");
  *(int64_t *)out = n;
  return 1;
}
static int vex_json_read_Port(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  const char *from = in->at;
  int64_t n;
  if (!vex_json_read_Integer(in, &n, t)) return 0;
  if (n < 1 || n > 65535) return vex_json_number_error(in, from, " is not a port: a port is from 1 to 65535.");
  *(vex_T_Port *)out = (vex_T_Port){ n };
  return 1;
}
static int vex_json_read_Float(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  (void)t;
  const char *from = in->at, *first = from + (*from == '-'), *end;
  double x = 0;
  int whole;
  if (!vex_json_at_number(in)) return vex_json_wrong(in, "a number");
  end = vex_float_read(from, &x);
  /* Digits are missing, or follow a first 0: this is not JSON, and stops where it is wrong. */
  if (!end || (*first == '0' && first[1] >= '0' && first[1] <= '9')) {
    if (!vex_json_number(in, &whole)) return 0;
  } else in->at = end;
  Result_Float_Error f = vex_float_result(x);
  if (!f.ok) return vex_json_number_error(in, from, " is too large for a Float.");
  *(double *)out = f.value;
  return 1;
}
/* The digits as written, so no rounding: 2.50 is 250 with a scale of 2, 1.5e2 is 150. */
static int vex_json_read_Decimal(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  (void)t;
  const char *from = in->at, *first = from + (*from == '-'), *c;
  int negative = first > from, whole, fits = 1;
  uint64_t limit = (uint64_t)INT64_MAX + (uint64_t)negative, m = 0;
  int64_t scale = 0;
  if (!vex_json_at_number(in)) return vex_json_wrong(in, "a number");
  c = vex_digits_read(first, &m, &scale, &fits);
  /* An exponent, or what is not JSON: digits are missing, or follow a first 0. Those are no
     part of the number, which is 0, and what is read after it refuses them. */
  if (!c || *c == 'e' || *c == 'E' || (*first == '0' && first[1] >= '0' && first[1] <= '9')) {
    if (!vex_json_number(in, &whole)) return 0;
    if (whole) m = 0, scale = 0, fits = 1, c = in->at;
  } else in->at = c;
  int big = !fits || m > limit;
  if (c < in->at) {
    c++;
    int down = *c == '-';
    if (*c == '+' || *c == '-') c++;
    int64_t e = 0;
    for (; c < in->at; c++) if (e < 100000) e = e * 10 + (*c - '0');
    scale += down ? e : -e;
  }
  for (; scale < 0 && !big && m; scale++) {
    if (m > limit / 10) big = 1;
    else m *= 10;
  }
  if (scale < 0) scale = 0;
  if (big || scale > 18) return vex_json_number_error(in, from, " does not fit in a Decimal (at most 18 digits after the dot).");
  *(vex_Decimal *)out = (vex_Decimal){ negative ? (int64_t)(0 - m) : (int64_t)m, (int)scale };
  return 1;
}
static const vex_JsonType vex_json_of_String = { .read = vex_json_read_String, .release = vex_json_release_String, .size = sizeof(const char *) };
static const vex_JsonType vex_json_of_Boolean = { .read = vex_json_read_Boolean, .size = sizeof(int) };
static const vex_JsonType vex_json_of_Integer = { .read = vex_json_read_Integer, .size = sizeof(int64_t) };
static const vex_JsonType vex_json_of_Port = { .read = vex_json_read_Port, .size = sizeof(vex_T_Port) };
static const vex_JsonType vex_json_of_Float = { .read = vex_json_read_Float, .size = sizeof(double) };
static const vex_JsonType vex_json_of_Decimal = { .read = vex_json_read_Decimal, .size = sizeof(vex_Decimal) };

/* The types below have their own C type in each program, of the same layout: they are read and
   written there with memcpy, which any type allows. */
static int vex_json_read_variant(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  vex_JsonText text;
  if (*in->at != '"') return vex_json_wrong(in, "a text");
  if (!vex_json_text(in, &text)) return 0;
  const char *name = vex_json_plain(in, text);
  for (int tag = 1; tag <= t->count; tag++) {
    const char *variant = t->variants[tag - 1];
    if (strncmp(variant, name, text.length) != 0 || variant[text.length]) continue;
    memcpy(out, &tag, sizeof tag);
    return 1;
  }
  const char *written = vex_json_string(text);
  vex_json_fault(in, VEX_KIND_JsonVariantError, "The text ", " is not a variant of ");
  vex_out_quoted(&in->message, written);
  vex_out_str(&in->message, " at ");
  in->type = t;
  vex_release_text(written);
  return 0;
}
/* A text that must have a form: an ISO one, into out by get, for a date, a time, both or an
   instant, or the one of a URL. The name of the table says which. */
static int vex_json_iso(vex_JsonIn *in, const vex_JsonType *t, vex_JsonText *text) {
  if (*in->at != '"') return vex_json_wrong(in, t->name);
  return vex_json_text(in, text);
}
__attribute__((cold)) static int vex_json_not_iso(vex_JsonIn *in, const vex_JsonType *t, vex_JsonText text) {
  const char *written = vex_json_string(text);
  vex_json_fault(in, VEX_KIND_JsonTypeError, "The text ", " is not ");
  vex_out_quoted(&in->message, written);
  vex_out_str(&in->message, " at ");
  in->type = t;
  vex_release_text(written);
  return 0;
}
/* The table's name is given whole, and first, as only_used asks. */
#define VEX_JSON_ISO(table, read_name, Type, get, form) \
  static int read_name(vex_JsonIn *in, void *out, const vex_JsonType *t) { \
    vex_JsonText text; \
    Type a; \
    if (!vex_json_iso(in, t, &text)) return 0; \
    if (!get(vex_json_plain(in, text), text.length, &a)) return vex_json_not_iso(in, t, text); \
    memcpy(out, &a, sizeof a); \
    return 1; \
  } \
  static const vex_JsonType table = { .read = read_name, .size = sizeof(Type), .name = form };
VEX_JSON_ISO(vex_json_of_Date, vex_json_read_Date, vex_T_Date, vex_get_date, "a date like 2026-12-28")
VEX_JSON_ISO(vex_json_of_Time, vex_json_read_Time, vex_T_Time, vex_get_time, "a time like 09:30:00")
VEX_JSON_ISO(vex_json_of_DateTime, vex_json_read_DateTime, vex_T_DateTime, vex_get_date_time, "a date and a time like 2026-12-28T09:30:00")
VEX_JSON_ISO(vex_json_of_Instant, vex_json_read_Instant, int64_t, vex_get_instant, "an instant like 2026-12-28T09:30:00Z")
static int vex_json_read_Url(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  vex_JsonText text;
  if (!vex_json_iso(in, t, &text)) return 0;
  Result_Url_Error url = vex_Url_of(vex_json_string(text));
  if (!url.ok) return vex_json_not_iso(in, t, text);
  *(vex_T_Url *)out = url.value;
  return 1;
}
/* A Url is released as its text, which is all it holds. */
static const vex_JsonType vex_json_of_Url = { .read = vex_json_read_Url, .release = vex_json_release_String, .size = sizeof(vex_T_Url), .name = "a URL like https://example.com/books" };
static int vex_json_read_maybe(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  void *value = 0;
  if (*in->at == 'n') {
    if (!vex_json_skip(in)) return 0;
  } else {
    value = vex_alloc(t->of->size);
    if (!t->of->read(in, value, t->of)) {
      vex_free(value);
      return 0;
    }
  }
  memcpy(out, &value, sizeof value);
  return 1;
}
static void vex_json_release_maybe(void *maybe, const vex_JsonType *t) {
  void *value;
  memcpy(&value, maybe, sizeof value);
  if (!value) return;
  if (t->of->release) t->of->release(value, t->of);
  vex_free(value);
}
typedef struct { int64_t length; void *items; } vex_JsonList;
static void vex_json_release_items(char *items, int64_t length, const vex_JsonType *of) {
  for (int64_t i = 0; of->release && i < length; i++) of->release(items + (size_t)i * of->size, of);
}
static void vex_json_release_list(void *list, const vex_JsonType *t) {
  vex_JsonList l;
  memcpy(&l, list, sizeof l);
  vex_json_release_items(l.items, l.length, t->of);
  vex_free(l.items);
}
/* How many items there are is only known at the end: a few are read on the stack, then copied
   to a block made for them; more go to a block that doubles, and is cut at the end. */
#define VEX_JSON_FEW 256
static int vex_json_read_list(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  if (*in->at != '[') return vex_json_wrong(in, "a list");
  const vex_JsonType *of = t->of;
  __attribute__((aligned(16))) char few[VEX_JSON_FEW];
  char *items = few;
  int64_t length = 0, room = (int64_t)(sizeof few / of->size);
  int ok = 1;
  for (int more = vex_json_open(in, ']'); more; more = vex_json_next(in, ']')) {
    if (!ok) {
      vex_json_skip(in);
      continue;
    }
    if (length == room) {
      room = length ? 2 * length : 1;
      if (items != few) items = vex_resize(items, (size_t)room * of->size);
      else {
        items = vex_alloc((size_t)room * of->size);
        memcpy(items, few, (size_t)length * of->size);
      }
    }
    ok = of->read(in, items + (size_t)length * of->size, of);
    if (ok) length++;
    else vex_json_inside(in, 0, length);
  }
  if (!ok || in->problem) {
    vex_json_release_items(items, length, of);
    if (items != few) vex_free(items);
    return 0;
  }
  vex_JsonList l = { length, items };
  size_t size = (size_t)length * of->size;
  if (items == few) {
    l.items = vex_alloc(size);
    memcpy(l.items, few, size);
  } else if (length < room) l.items = vex_resize(items, size);
  memcpy(out, &l, sizeof l);
  return 1;
}

/* Gives n keys their slots in a map, up to the first one that comes again: its place, or -1. */
static int64_t vex_json_index(vex_Map *m, int64_t n, vex_key_hash hash, vex_key_equals equals) {
  if (n >= UINT32_MAX) vex_out_of_memory();
  int64_t capacity = 1;
  uint64_t slot;
  while (capacity < 2 * n) capacity *= 2;
  vex_map_slots(m, capacity);
  for (m->length = 0; m->length < n; m->length++) {
    if (vex_map_look(*m, (const char **)m->keys + m->length, sizeof(char *), hash, equals, &slot) >= 0) return m->length;
    m->slots[slot] = (uint32_t)(m->length + 1);
  }
  return -1;
}
static void vex_json_release_map(void *map, const vex_JsonType *t) {
  vex_Map m = *(vex_Map *)map;
  vex_json_release_items(m.keys, m.length, &vex_json_of_String);
  vex_json_release_items(m.values, m.length, t->of);
  vex_free(m.keys);
  vex_free(m.values);
  vex_free(m.slots);
}
/* The keys are given their slots at the end, all at once: after a value that does not fit, the
   others are still read, since one of them twice is what is wrong first. */
static int vex_json_read_map(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  if (*in->at != '{') return vex_json_wrong(in, "an object");
  const vex_JsonType *of = t->of;
  const char **keys = vex_alloc(0);
  char *values = vex_alloc(0);
  int64_t length = 0, read = 0, again;
  int ok = 1;
  for (int more = vex_json_open(in, '}'); more; more = vex_json_next(in, '}')) {
    vex_JsonText key;
    if (!vex_json_key(in, &key)) break;
    keys = vex_room(keys, length, sizeof *keys);
    keys[length++] = vex_json_string(key);
    if (!ok) {
      vex_json_skip(in);
      continue;
    }
    values = vex_room(values, read, of->size);
    ok = of->read(in, values + (size_t)read * of->size, of);
    if (ok) read++;
    else vex_json_inside(in, key.from, 0);
  }
  vex_Map m = { 0, keys, values, 0, 0 };
  if (in->problem) ok = 0;
  else if ((again = vex_json_index(&m, length, vex_hash_String, vex_key_equals_String)) >= 0) {
    vex_json_twice(in, keys[again]);
    ok = 0;
  }
  if (!ok) {
    vex_json_release_items((char *)keys, length, &vex_json_of_String);
    vex_json_release_items(values, read, of);
    vex_free(keys);
    vex_free(values);
    if (m.slots) vex_free(m.slots);
    return 0;
  }
  m.keys = vex_resize(keys, (size_t)length * sizeof *keys);
  m.values = vex_resize(values, (size_t)length * of->size);
  vex_head(m.keys)->room = vex_head(m.values)->room = 0;
  *(vex_Map *)out = m;
  return 1;
}

/* The keys of an object that are no field's are left where they are in the text, but none may
   come twice. They are hashed and compared by their characters, so "a" and "\u0061" are the
   same: a key ends at its first quote, since the others are escaped. */
static uint64_t vex_json_key_hash(const void *key) {
  vex_Sip s = vex_sip;
  uint64_t word = 0;
  int bits = 0;
  for (const char *p = *(const char *const *)key; *p != '"';) {
    char bytes[4], *end = bytes;
    uint32_t c;
    if (*p != '\\') *end++ = *p++;
    else {
      vex_json_escape(&p, &c);
      end = vex_utf8_put(end, c);
    }
    for (const char *b = bytes; b < end; b++) {
      word |= (uint64_t)(unsigned char)*b << bits;
      bits += 8;
      if (bits < 64) continue;
      vex_sip_add(&s, word);
      word = 0;
      bits = 0;
    }
  }
  vex_sip_add(&s, word);
  return vex_sip_end(&s);
}
/* The next character of a key, escaped or not. */
static uint32_t vex_json_point(const char **p) {
  unsigned char c = (unsigned char)**p;
  uint32_t point;
  if (c == '\\') {
    vex_json_escape(p, &point);
    return point;
  }
  int more = c < 0x80 ? 0 : c < 0xE0 ? 1 : c < 0xF0 ? 2 : 3;
  point = more ? c & (0x3Fu >> more) : c;
  for ((*p)++; more; more--) point = point << 6 | ((unsigned char)*(*p)++ & 0x3F);
  return point;
}
static int vex_json_key_equals(const void *a, const void *b) {
  const char *p = *(const char *const *)a, *q = *(const char *const *)b;
  for (;;) {
    if (*p != '\\' && *q != '\\') {
      if (*p != *q) return 0;
      if (*p == '"') return 1;
      p++;
      q++;
    } else if (*p == '"' || *q == '"' || vex_json_point(&p) != vex_json_point(&q)) return 0;
  }
}
/* The first of an object's other keys that comes again, or 0: a few are compared with one
   another. Forgets them. */
static const char *vex_json_other_twice(vex_JsonIn *in, size_t from) {
  const char **keys = in->others + from;
  int64_t n = (int64_t)(in->others_length - from), again = -1;
  in->others_length = from;
  if (n > 8) {
    vex_Map m = { 0, keys, 0, 0, 0 };
    again = vex_json_index(&m, n, vex_json_key_hash, vex_json_key_equals);
    vex_free(m.slots);
  } else {
    for (int64_t i = 1; i < n && again < 0; i++)
      for (int64_t k = 0; k < i; k++)
        if (vex_json_key_equals(&keys[i], &keys[k])) again = i;
  }
  return again < 0 ? 0 : keys[again];
}
static void vex_json_release_object(void *value, const vex_JsonType *t) {
  for (int64_t i = 0; i < t->count; i++) {
    const vex_JsonField *f = &t->fields[i];
    if (f->type->release) f->type->release((char *)value + f->place, f->type);
  }
}
/* An object, into a declared type. */
static int vex_json_read_object(vex_JsonIn *in, void *out, const vex_JsonType *t) {
  if (*in->at != '{') return vex_json_wrong(in, "an object");
  enum { MISSING, SEEN, READ };
  char state[t->count + 1];
  const char *again = 0, *other;
  size_t others = in->others_length;
  int64_t next = 0;
  int ok = 1;
  memset(state, MISSING, sizeof state);
  memset(out, 0, t->size);
  for (int more = vex_json_open(in, '}'); more; more = vex_json_next(in, '}')) {
    vex_JsonText key;
    if (!vex_json_key(in, &key)) break;
    const char *name = vex_json_plain(in, key);
    const vex_JsonField *f = 0;
    /* Keys often come in the order of the fields: the one after the last is looked at first. */
    for (int64_t left = t->count; left && !f; left--) {
      if (t->fields[next].length == key.length && memcmp(t->fields[next].key, name, key.length) == 0) f = &t->fields[next];
      if (++next == t->count) next = 0;
    }
    if (!f) {
      in->others = vex_grow(in->others, &in->others_room, in->others_length + 1, 16, sizeof *in->others);
      in->others[in->others_length++] = key.from;
    } else if (state[f - t->fields]) {
      if (!again) again = key.from;
      ok = 0;
    } else {
      state[f - t->fields] = SEEN;
      if (ok) {
        ok = f->type->read(in, (char *)out + f->place, f->type);
        if (ok) state[f - t->fields] = READ;
        else vex_json_inside(in, key.from, 0);
        continue;
      }
    }
    vex_json_skip(in);
  }
  if (in->others_length > others && (other = vex_json_other_twice(in, others)) && (!again || other < again)) again = other;
  if (in->problem) ok = 0;
  else if (again) {
    const char *key = vex_json_key_text(in, again);
    vex_json_twice(in, key);
    vex_release_text(key);
    ok = 0;
  }
  for (int64_t i = 0; i < t->count && ok; i++) {
    if (state[i] || t->fields[i].type->read == vex_json_read_maybe) continue;
    vex_json_fault(in, VEX_KIND_JsonMissingFieldError, "The field ", ".");
    vex_out_quoted(&in->message, t->fields[i].key);
    vex_out_str(&in->message, " is missing at ");
    ok = 0;
  }
  if (ok) return 1;
  for (int64_t i = 0; i < t->count; i++) {
    const vex_JsonField *f = &t->fields[i];
    if (state[i] == READ && f->type->release) f->type->release((char *)out + f->place, f->type);
  }
  return 0;
}

/* $.books[2].title: a key like a name after a dot, any other in brackets and quotes. */
__attribute__((cold)) static void vex_json_where(vex_JsonIn *in) {
  vex_JsonOut *o = &in->message;
  vex_out_add(o, "$", 1);
  while (in->steps_length) {
    vex_JsonStep step = in->steps[--in->steps_length];
    if (!step.key) {
      vex_out_add(o, "[", 1);
      vex_json_write_Integer(o, step.index);
      vex_out_add(o, "]", 1);
      continue;
    }
    const char *k = vex_json_key_text(in, step.key);
    int plain = (*k >= 'a' && *k <= 'z') || (*k >= 'A' && *k <= 'Z') || *k == '_';
    for (const char *c = k; *c && plain; c++)
      plain = (*c >= 'a' && *c <= 'z') || (*c >= 'A' && *c <= 'Z') || (*c >= '0' && *c <= '9') || *c == '_';
    if (plain) { vex_out_add(o, ".", 1); vex_out_str(o, k); }
    else { vex_out_add(o, "[", 1); vex_out_quoted(o, k); vex_out_add(o, "]", 1); }
    vex_release_text(k);
  }
}
/* The error: where the text stops being JSON, or which value does not fit. */
__attribute__((cold, noinline)) static VexError vex_json_error(vex_JsonIn *in, const char *text) {
  vex_JsonOut *o = &in->message;
  if (in->problem) {
    int64_t line = 1, column = 1;
    for (const char *c = text; c < in->problem_at; c++) {
      if (*c == '\n') { line++; column = 1; }
      else if (((unsigned char)*c & 0xC0) != 0x80) column++;
    }
    o->n = 0;
    vex_out_str(o, "The text is not JSON: ");
    vex_out_str(o, in->problem);
    vex_out_str(o, " at line ");
    vex_json_write_Integer(o, line);
    vex_out_str(o, ", column ");
    vex_json_write_Integer(o, column);
    vex_out_str(o, ".");
    return (VexError){ VEX_KIND_JsonSyntaxError, 0, (void *)vex_out_done(o) };
  }
  vex_json_where(in);
  vex_out_str(o, in->after);
  if (in->type) {
    vex_out_str(o, in->type->name);
    for (int64_t i = 0; i < in->type->count; i++) {
      vex_out_str(o, i ? ", " : ": ");
      vex_out_str(o, in->type->variants[i]);
    }
    vex_out_str(o, ".");
  }
  return (VexError){ in->kind, 0, (void *)vex_out_done(o) };
}
/* Reads a whole text, which a 0 follows, into out, a value of type t: 1, or 0 with the error. */
static int vex_json_whole(const char *text, size_t length, void *out, const vex_JsonType *t, VexError *err) {
  vex_JsonIn in = { .at = text, .end = text + length };
  vex_json_space(&in);
  int ok = t->read(&in, out, t);
  vex_json_space(&in);
  if (in.at != in.end) vex_json_fail(&in, in.at, "expected the end of the text");
  if (ok && in.problem) {
    if (t->release) t->release(out, t);
    ok = 0;
  }
  if (!ok) *err = vex_json_error(&in, text);
  free(in.steps);
  free(in.others);
  free(in.plain);
  return ok;
}
/* text.parse_json<Book>() */
__attribute__((unused)) static int vex_json_parse(const char *text, void *out, const vex_JsonType *t, VexError *err) {
  return vex_json_whole(text, strlen(text), out, t, err);
}
/* request.json<Book>(), once vex_http_json_ok said that the body is UTF-8; alone is whether
   nothing else uses the request. A body that came from the network is read where it is, since
   a 0 follows it (see vex_body_give), and so is one that append made. The others have none:
   their block grows by one byte when nothing else uses it either, and they are read in a copy
   otherwise. */
__attribute__((unused)) static int vex_json_parse_body(vex_Bytes *body, int alone, void *out, const vex_JsonType *t, VexError *err) {
  size_t length = (size_t)body->length;
  const char *copy = 0;
  if (vex_head(body->items)->room <= length) {
    if (alone && vex_only_user(body->items)) {
      body->items = vex_resize(body->items, length + 1);
      body->items[length] = 0;
    } else copy = vex_string_part((const char *)body->items, length);
  }
  int ok = vex_json_whole(copy ? copy : (const char *)body->items, length, out, t, err);
  if (copy) vex_release_text(copy);
  return ok;
}
