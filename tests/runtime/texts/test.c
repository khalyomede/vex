/* Numbers written as texts, texts written as JSON, and bytes read as UTF-8, each compared
   with a slower and simpler way to do the same. The runtime is the one vexc wrote for
   main.vex, in main.c. */
#define main vex_program_main
#include "main.c"
#undef main

static uint64_t state = 88172645463325252u;
static uint64_t next(void) {
  state ^= state << 13;
  state ^= state >> 7;
  return state ^= state << 17;
}

static int wrong_integers, integers;
static void integer(int64_t n) {
  char expected[32];
  snprintf(expected, sizeof expected, "%lld", (long long)n);
  const char *text = vex_integer_to_text(n);
  vex_JsonOut out = { 0 };
  vex_json_write_Integer(&out, n);
  integers++;
  if (strcmp(text, expected) || strcmp(out.s, expected)) {
    if (!wrong_integers++) printf("%s is written %s, and %s in JSON\n", expected, text, out.s);
  }
  vex_release_text(text);
  vex_free(out.s);
}

/* One letter at a time, as JSON asks. */
static void quoted(char *to, const char *s) {
  *to++ = '"';
  for (; *s; s++) {
    unsigned char c = (unsigned char)*s;
    const char *at = strchr("\"\\\b\f\n\r\t", c);
    if (at) { *to++ = '\\'; *to++ = "\"\\bfnrt"[at - "\"\\\b\f\n\r\t"]; }
    else if (c < 0x20) to += sprintf(to, "\\u%04x", c);
    else *to++ = (char)c;
  }
  *to++ = '"';
  *to = '\0';
}
static int wrong_quotes, quotes;
static void quote(const char *s) {
  char expected[1024];
  quoted(expected, s);
  vex_JsonOut out = { 0 };
  vex_out_quoted(&out, s);
  quotes++;
  if (strcmp(out.s, expected) && !wrong_quotes++) printf("written %s, not %s\n", out.s, expected);
  vex_free(out.s);
}

/* Whether the bytes are UTF-8 without a 0, from the length of each letter and its number. */
static int valid(const unsigned char *p, int64_t n) {
  for (int64_t i = 0; i < n;) {
    unsigned c = p[i];
    int more = c < 0x80 ? 0 : c >> 5 == 6 ? 1 : c >> 4 == 14 ? 2 : c >> 3 == 30 ? 3 : -1;
    if (c == 0 || more < 0 || i + more >= n) return 0;
    uint32_t letter = more ? c & (0x3fu >> more) : c;
    for (int k = 1; k <= more; k++) {
      if (p[i + k] >> 6 != 2) return 0;
      letter = letter << 6 | (p[i + k] & 0x3fu);
    }
    static const uint32_t first[] = { 0, 0x80, 0x800, 0x10000 };
    if (letter < first[more] || letter > 0x10ffff || (letter >= 0xd800 && letter < 0xe000)) return 0;
    i += more + 1;
  }
  return 1;
}
static int wrong_bytes, bytes_read, bytes_refused;
static void utf8(const unsigned char *p, int64_t n) {
  /* In a block of its exact size, so AddressSanitizer sees any byte read after the end. */
  unsigned char *exact = malloc((size_t)n + !n);
  memcpy(exact, p, (size_t)n);
  int expected = valid(exact, n);
  __auto_type r = vex_Bytes_to_string((vex_Bytes){ n, exact });
  bytes_read++;
  bytes_refused += !expected;
  if (r.ok != expected || (r.ok && (strlen(r.value) != (size_t)n || memcmp(r.value, exact, (size_t)n)))) {
    if (!wrong_bytes++) printf("%lld bytes starting with %02x: %s\n", (long long)n, n ? exact[0] : 0, r.ok ? "read" : "refused");
  }
  if (r.ok) vex_release_text(r.value);
  else vex_release_Error(r.error);
  free(exact);
}

int main(void) {
  vex_leaks_start();
  static const int64_t edges[] = { 0, 1, -1, 9, 10, -9, -10, 99, 100, INT32_MAX, INT32_MIN, INT64_MAX, INT64_MIN, INT64_MIN + 1 };
  for (size_t i = 0; i < sizeof edges / sizeof *edges; i++) integer(edges[i]);
  for (int64_t ten = 1; ten <= INT64_MAX / 10; ten *= 10) { integer(ten); integer(ten - 1); integer(-ten); integer(1 - ten); }
  /* Each draw is a statement of its own: C may call the functions of one in any order. */
  for (int i = 0; i < 20000; i++) {
    int64_t n = (int64_t)next();
    integer(n >> (next() % 64));
  }
  printf("%d numbers, %d wrong\n", integers, wrong_integers);

  /* Every letter, at each place of a text of up to 20. */
  for (int c = 1; c < 256; c++)
    for (int n = 1; n <= 20; n++)
      for (int at = 0; at < n; at++) {
        char s[32];
        memset(s, 'x', sizeof s);
        s[at] = (char)c;
        s[n] = '\0';
        quote(s);
      }
  quote("");
  for (int i = 0; i < 20000; i++) {
    char s[64];
    int n = (int)(next() % 60);
    for (int k = 0; k < n; k++) s[k] = (char)(next() % 4 ? 'a' + next() % 26 : 1 + next() % 126);
    s[n] = '\0';
    quote(s);
  }
  printf("%d texts in JSON, %d wrong\n", quotes, wrong_quotes);

  /* Every byte, then letters of 1 to 4 bytes whole, cut short and out of range, at each
     place around the eight bytes read at once. */
  static const char *const letters[] = {
    "a", "\x7f", "\xc2\x80", "\xdf\xbf", "\xe0\xa0\x80", "\xed\x9f\xbf", "\xee\x80\x80", "\xf0\x90\x80\x80", "\xf4\x8f\xbf\xbf",
    "\xc0\x80", "\xc1\xbf", "\xe0\x9f\xbf", "\xed\xa0\x80", "\xf0\x8f\xbf\xbf", "\xf4\x90\x80\x80", "\xf5\x80\x80\x80",
    "\xc2", "\xe2\x82", "\xf0\x9f\x98", "\x80", "\xe2\x28\xa1", "\xff"
  };
  unsigned char b[64];
  utf8(b, 0);
  for (int n = 1; n <= 34; n++)
    for (int at = 0; at < n; at++) {
      for (int c = 0; c < 256; c++) {
        memset(b, 'x', sizeof b);
        b[at] = (unsigned char)c;
        utf8(b, n);
      }
      for (size_t l = 0; l < sizeof letters / sizeof *letters; l++) {
        size_t size = strlen(letters[l]);
        memset(b, 'x', sizeof b);
        memcpy(b + at, letters[l], size);
        utf8(b, n);
        utf8(b, at + (int64_t)size);
      }
    }
  for (int i = 0; i < 50000; i++) {
    int64_t n = 0;
    while (n < 40) {
      size_t among = next() % 8 ? 9 : sizeof letters / sizeof *letters;
      const char *l = letters[next() % among];
      memcpy(b + n, l, strlen(l));
      n += (int64_t)strlen(l);
    }
    utf8(b, n);
  }
  printf("%d groups of bytes, %d refused, %d wrong\n", bytes_read, bytes_refused, wrong_bytes);
  return 0;
}
