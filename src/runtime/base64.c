/* Base64: bytes as a text, and back.
   Needs: memory.c. */
#include "sha256.c"


/* The 64 digits of each Base64Format, by its tag, as RFC 4648 gives them: see base64_formats in
   vexc.ml. Three bytes are four digits. The tag of Base64Format.Standard is 1, and its texts end
   with = to always have groups of four. */
static const char *const vex_base64_digits[] = {
  0,
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/",
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
};
/* Writes length bytes as a text, which takes 4 characters for each 3 of them at most, and a 0. */
static void vex_base64_write(const unsigned char *p, size_t length, int format, char *out) {
  const char *digits = vex_base64_digits[format];
  size_t rest = length % 3;
  for (const unsigned char *end = p + (length - rest); p < end; p += 3) {
    uint32_t v = (uint32_t)p[0] << 16 | (uint32_t)p[1] << 8 | p[2];
    *out++ = digits[v >> 18];
    *out++ = digits[v >> 12 & 63];
    *out++ = digits[v >> 6 & 63];
    *out++ = digits[v & 63];
  }
  if (rest) {
    uint32_t v = (uint32_t)p[0] << 16 | (rest == 2 ? (uint32_t)p[1] << 8 : 0);
    *out++ = digits[v >> 18];
    *out++ = digits[v >> 12 & 63];
    if (rest == 2) *out++ = digits[v >> 6 & 63];
    if (format == 1) for (; rest < 3; rest++) *out++ = '=';
  }
  *out = 0;
}
/* Reads the length characters of a text, and gives how many bytes it wrote in out, or -1 when no
   bytes are written this way. out has room for 3 bytes for each 4 characters, and 2 more. */
static int64_t vex_base64_read(const char *text, size_t length, int format, unsigned char *out) {
  /* What each character is worth, or 64 when it is no digit. */
  unsigned char worth[256];
  uint32_t seen = 0;
  const unsigned char *p = (const unsigned char *)text;
  memset(worth, 64, sizeof worth);
  for (int i = 0; i < 64; i++) worth[(unsigned char)vex_base64_digits[format][i]] = (unsigned char)i;
  if (format == 1) {
    if (length % 4) return -1;
    for (int i = 0; i < 2 && length && text[length - 1] == '='; i++) length--;
  }
  size_t rest = length % 4;
  if (rest == 1) return -1;
  for (const unsigned char *end = p + (length - rest); p < end; p += 4) {
    uint32_t a = worth[p[0]], b = worth[p[1]], c = worth[p[2]], d = worth[p[3]], v = a << 18 | b << 12 | c << 6 | d;
    seen |= a | b | c | d;
    *out++ = (unsigned char)(v >> 16);
    *out++ = (unsigned char)(v >> 8);
    *out++ = (unsigned char)v;
  }
  if (rest) {
    uint32_t a = worth[p[0]], b = worth[p[1]], c = rest == 3 ? worth[p[2]] : 0, v = a << 18 | b << 12 | c << 6;
    seen |= a | b | c;
    *out++ = (unsigned char)(v >> 16);
    if (rest == 3) *out++ = (unsigned char)(v >> 8);
    /* The last digit has bits that no byte takes: always 0, or two texts would give the same bytes. */
    if (v & (rest == 3 ? 0xFF : 0xFFFF)) return -1;
  }
  return seen & 64 ? -1 : (int64_t)(length / 4 * 3 + (rest ? rest - 1 : 0));
}
static const char *vex_Bytes_to_base64(vex_Bytes a, vex_E_Base64Format format) {
  char *s = vex_alloc(((size_t)a.length + 2) / 3 * 4 + 1);
  vex_base64_write(a.items, (size_t)a.length, format.tag, s);
  return s;
}
/* The bytes that a text writes in base64, or a ConversionError when it holds anything else. */
static Result_Bytes_Error vex_String_parse_base64(const char *a, vex_E_Base64Format format) {
  size_t length = strlen(a);
  unsigned char *items = vex_alloc(length / 4 * 3 + 2);
  int64_t count = vex_base64_read(a, length, format.tag, items);
  if (count >= 0) return (Result_Bytes_Error){ 1, { count, items }, (VexError){ 0, 0, 0 } };
  vex_free(items);
  return (Result_Bytes_Error){ 0, { 0, 0 }, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
}
