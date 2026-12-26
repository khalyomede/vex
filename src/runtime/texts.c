/* String, without what counts symbols (see symbols.c), and to_string on simple values.
   Needs: memory.c, number_texts.c. */
#include "numbers.c"

static int vex_String_equals(const char *a, const char *b) { return strcmp(a, b) == 0; }
static int vex_String_is_empty(const char *a) { return a[0] == '\0'; }
static int vex_String_contains(const char *a, const char *b) { return strstr(a, b) != 0; }
static int vex_String_starts_with(const char *a, const char *b) { return strncmp(a, b, strlen(b)) == 0; }
static int vex_String_ends_with(const char *a, const char *b) {
  size_t la = strlen(a), lb = strlen(b);
  return lb <= la && strcmp(a + la - lb, b) == 0;
}
/* A text of its own, from length bytes of another, or of a buffer. */
static char *vex_string_part(const char *from, size_t length) {
  char *s = vex_alloc(length + 1);
  memcpy(s, from, length);
  s[length] = '\0';
  return s;
}
/* Writes a code point in UTF-8 at p, in up to 4 bytes: where it ends. */
static inline char *vex_utf8_put(char *p, uint32_t c) {
  if (c < 0x80) *p++ = (char)c;
  else if (c < 0x800) { *p++ = (char)(0xC0 | (c >> 6)); *p++ = (char)(0x80 | (c & 0x3F)); }
  else if (c < 0x10000) {
    *p++ = (char)(0xE0 | (c >> 12)); *p++ = (char)(0x80 | ((c >> 6) & 0x3F)); *p++ = (char)(0x80 | (c & 0x3F));
  } else {
    *p++ = (char)(0xF0 | (c >> 18)); *p++ = (char)(0x80 | ((c >> 12) & 0x3F));
    *p++ = (char)(0x80 | ((c >> 6) & 0x3F)); *p++ = (char)(0x80 | (c & 0x3F));
  }
  return p;
}
/* The value of a hexadecimal digit, or -1. */
static inline int vex_hex_digit(int c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}
static int vex_Boolean_equals(int a, int b) { return (!a) == (!b); }
static const char *vex_Integer_to_string(int64_t a) { return vex_integer_to_text(a); }
static const char *vex_Float_to_string(double a) { return vex_float_to_text(a); }
static const char *vex_Boolean_to_string(int a) { return a ? VEX_TEXT("true") : VEX_TEXT("false"); }
static const char *vex_String_to_string(const char *a) { return vex_share(a); }
static const char *vex_Symbol_to_string(const char *a) { return vex_share(a); }
