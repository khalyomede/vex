/* Symbols, one character as people see it: how a text is cut into them, and the functions
   that count or give them, only in programs that use one. The table of the characters,
   vex_grapheme_ranges, is written before this file, from the one vexc --run uses.
   Needs: texts.c, memory.c. */
#include "concat.c"

static int vex_grapheme_value(uint32_t c) {
  int lo = 0, hi = (int)(sizeof vex_grapheme_ranges / sizeof *vex_grapheme_ranges) - 1;
  while (lo <= hi) {
    int mid = (lo + hi) / 2;
    if (c < vex_grapheme_ranges[mid][0]) hi = mid - 1;
    else if (c > vex_grapheme_ranges[mid][1]) lo = mid + 1;
    else return (int)vex_grapheme_ranges[mid][2];
  }
  return 0;
}
/* The code point at s[*i], moving *i past it. A byte that does not start a valid UTF-8
   sequence counts as one code point. */
static uint32_t vex_utf8_decode(const char *text, size_t *i) {
  const unsigned char *s = (const unsigned char *)text + *i;
  uint32_t b = s[0];
#define VEX_CONT(k) ((s[k] & 0xC0) == 0x80)
  if (b < 0x80) { *i += 1; return b; }
  if ((b & 0xE0) == 0xC0 && VEX_CONT(1)) { *i += 2; return ((b & 0x1F) << 6) | (s[1] & 0x3F); }
  if ((b & 0xF0) == 0xE0 && VEX_CONT(1) && VEX_CONT(2)) {
    *i += 3;
    return ((b & 0x0F) << 12) | ((uint32_t)(s[1] & 0x3F) << 6) | (s[2] & 0x3F);
  }
  if ((b & 0xF8) == 0xF0 && VEX_CONT(1) && VEX_CONT(2) && VEX_CONT(3)) {
    *i += 4;
    return ((b & 0x07) << 18) | ((uint32_t)(s[1] & 0x3F) << 12) | ((uint32_t)(s[2] & 0x3F) << 6) | (s[3] & 0x3F);
  }
#undef VEX_CONT
  *i += 1;
  return 0xFFFD;
}
enum { VEX_GB_CR = 1, VEX_GB_LF, VEX_GB_CONTROL, VEX_GB_EXTEND, VEX_GB_ZWJ, VEX_GB_RI, VEX_GB_PREPEND,
       VEX_GB_SPACING, VEX_GB_L, VEX_GB_V, VEX_GB_T, VEX_GB_LV, VEX_GB_LVT };
/* Regional indicators so far, and the sequences rules GB11 and GB9c look for. */
typedef struct { int ri, pictographic, after_zwj, consonant, linker; } vex_symbol_state;
static void vex_symbol_update(vex_symbol_state *st, int v) {
  int gb = v & 15, incb = v & 96;
  st->ri = gb == VEX_GB_RI ? st->ri + 1 : 0;
  if (v & 16) { st->pictographic = 1; st->after_zwj = 0; }
  else if (st->pictographic && gb == VEX_GB_EXTEND) {}
  else if (st->pictographic && gb == VEX_GB_ZWJ) { st->pictographic = 0; st->after_zwj = 1; }
  else { st->pictographic = 0; st->after_zwj = 0; }
  if (incb == 64) { st->consonant = 1; st->linker = 0; }
  else if (st->consonant && incb == 32) st->linker = 1;
  else if (st->consonant && incb == 96) {}
  else { st->consonant = 0; st->linker = 0; }
}
static int vex_symbol_breaks(const vex_symbol_state *st, int p, int v) {
  int a = p & 15, b = v & 15;
  if (a == VEX_GB_CR && b == VEX_GB_LF) return 0;
  if (a == VEX_GB_CONTROL || a == VEX_GB_CR || a == VEX_GB_LF) return 1;
  if (b == VEX_GB_CONTROL || b == VEX_GB_CR || b == VEX_GB_LF) return 1;
  if (a == VEX_GB_L && (b == VEX_GB_L || b == VEX_GB_V || b == VEX_GB_LV || b == VEX_GB_LVT)) return 0;
  if ((a == VEX_GB_LV || a == VEX_GB_V) && (b == VEX_GB_V || b == VEX_GB_T)) return 0;
  if ((a == VEX_GB_LVT || a == VEX_GB_T) && b == VEX_GB_T) return 0;
  if (b == VEX_GB_EXTEND || b == VEX_GB_ZWJ || b == VEX_GB_SPACING || a == VEX_GB_PREPEND) return 0;
  if ((v & 96) == 64 && st->consonant && st->linker) return 0;
  if (a == VEX_GB_ZWJ && st->after_zwj && (v & 16)) return 0;
  if (a == VEX_GB_RI && b == VEX_GB_RI && st->ri % 2 == 1) return 0;
  return 1;
}
/* Where the symbol starting at s[i] ends: what came before never changes it. */
static size_t vex_symbol_end(const char *s, size_t i) {
  vex_symbol_state st = { 0, 0, 0, 0, 0 };
  int prev = vex_grapheme_value(vex_utf8_decode(s, &i));
  vex_symbol_update(&st, prev);
  while (s[i]) {
    size_t j = i;
    int v = vex_grapheme_value(vex_utf8_decode(s, &j));
    if (vex_symbol_breaks(&st, prev, v)) break;
    vex_symbol_update(&st, v);
    prev = v;
    i = j;
  }
  return i;
}
/* Symbols, not bytes: "été🇫🇷" has a length of 4. */
static int64_t vex_String_length(const char *a) {
  int64_t n = 0;
  for (size_t i = 0; a[i]; i = vex_symbol_end(a, i)) n++;
  return n;
}
static vex_List_String vex_String_split(const char *a, const char *separator) {
  size_t ls = strlen(separator), count = 1;
  if (ls == 0) count = (size_t)vex_String_length(a);
  else for (const char *p = strstr(a, separator); p; p = strstr(p + ls, separator)) count++;
  const char **items = vex_alloc(count * sizeof *items);
  size_t i = 0;
  if (ls == 0) {
    for (size_t p = 0; a[p];) {
      size_t q = vex_symbol_end(a, p);
      items[i++] = vex_string_part(a + p, q - p);
      p = q;
    }
  } else {
    const char *start = a;
    for (const char *p = strstr(a, separator); p; p = strstr(start, separator)) {
      items[i++] = vex_string_part(start, p - start);
      start = p + ls;
    }
    items[i++] = vex_string_part(start, strlen(start));
  }
  return (vex_List_String){ (int64_t)count, items };
}
static vex_List_Symbol vex_String_to_symbols(const char *a) {
  vex_List_String parts = vex_String_split(a, "");
  return (vex_List_Symbol){ parts.length, parts.items };
}
static vex_List_Integer vex_Symbol_codes(const char *a) {
  size_t count = 0;
  for (size_t i = 0; a[i]; count++) vex_utf8_decode(a, &i);
  int64_t *items = vex_alloc(count * sizeof *items);
  size_t k = 0;
  for (size_t i = 0; a[i];) items[k++] = vex_utf8_decode(a, &i);
  return (vex_List_Integer){ (int64_t)count, items };
}
/* The symbol made of these code points: each is a character, never 0, and together they
   make exactly one symbol. */
static Result_Symbol_Error vex_Symbol_from_codes(vex_List_Integer codes) {
  Result_Symbol_Error failed = { 0, 0, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
  int64_t *c = codes.items;
  if (codes.length == 0) return failed;
  char *s = vex_alloc((size_t)codes.length * 4 + 1), *p = s;
  for (int64_t k = 0; k < codes.length; k++) {
    int64_t x = c[k];
    if (x <= 0 || x > 0x10FFFF || (x >= 0xD800 && x <= 0xDFFF)) { vex_free(s); return failed; }
    p = vex_utf8_put(p, (uint32_t)x);
  }
  *p = '\0';
  if (vex_symbol_end(s, 0) != (size_t)(p - s)) { vex_free(s); return failed; }
  return (Result_Symbol_Error){ 1, s, { 0, 0, 0 } };
}
