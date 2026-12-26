/* Bytes, and whether some are a text.
   Needs: texts.c, memory.c. */
#include "texts.c"


/* Bytes: raw data in a block of its own, counted even when empty. A function given Bytes
   only borrows them, and gives back values of its own. */
static vex_Bytes vex_bytes_of(int64_t length, const char *from) {
  unsigned char *items = vex_alloc((size_t)length);
  memcpy(items, from, (size_t)length);
  return (vex_Bytes){ length, items };
}
static vex_Bytes vex_String_to_bytes(const char *a) { return vex_bytes_of((int64_t)strlen(a), a); }
static int64_t vex_Bytes_length(vex_Bytes a) { return a.length; }
static int vex_Bytes_is_empty(vex_Bytes a) { return a.length == 0; }
static vex_Maybe_Integer vex_Bytes_get(vex_Bytes a, int64_t index) {
  if (index < 0 || index >= a.length) return (vex_Maybe_Integer){ 0 };
  int64_t *value = vex_alloc(sizeof *value);
  *value = a.items[index];
  return (vex_Maybe_Integer){ value };
}
static vex_Bytes vex_Bytes_append(vex_Bytes a, vex_Bytes b) {
  unsigned char *items = vex_alloc((size_t)(a.length + b.length));
  memcpy(items, a.items, (size_t)a.length);
  memcpy(items + a.length, b.items, (size_t)b.length);
  return (vex_Bytes){ a.length + b.length, items };
}
static int vex_Bytes_equals(vex_Bytes a, vex_Bytes b) {
  return a.length == b.length && memcmp(a.items, b.items, (size_t)a.length) == 0;
}
static vex_List_Integer vex_Bytes_to_integers(vex_Bytes a) {
  int64_t *items = vex_alloc((size_t)a.length * sizeof *items);
  for (int64_t i = 0; i < a.length; i++) items[i] = a.items[i];
  return (vex_List_Integer){ a.length, items };
}
static const char *vex_Bytes_to_hex(vex_Bytes a) {
  char *s = vex_alloc((size_t)a.length * 2 + 1);
  for (int64_t i = 0; i < a.length; i++) {
    s[2 * i] = "0123456789abcdef"[a.items[i] >> 4];
    s[2 * i + 1] = "0123456789abcdef"[a.items[i] & 15];
  }
  s[a.length * 2] = '\0';
  return s;
}
/* Whether n bytes are UTF-8, strictly: no byte 0, which no text holds, no overlong form, no
   surrogate and nothing past U+10FFFF. The same rule as String.is_valid_utf_8 in vexc --run. */
static int vex_utf8(const unsigned char *p, int64_t n) {
  int64_t i = 0, slow = 0;
  while (i < n) {
    /* Eight plain letters at once: none is a 0, nor starts a longer one. Otherwise, the
       eight are read one by one. */
    while (i >= slow && n - i >= 8) {
      uint64_t eight;
      memcpy(&eight, p + i, 8);
      if (((eight - 0x0101010101010101ULL) | eight) & 0x8080808080808080ULL) slow = i + 8;
      else i += 8;
    }
    if (i == n) break;
    unsigned c = p[i], low = 0x80, high = 0xBF;
    int more;
    if (c == 0) return 0;
    if (c < 0x80) { i++; continue; }
    if (c >= 0xC2 && c <= 0xDF) more = 1;
    else if (c >= 0xE0 && c <= 0xEF) { more = 2; if (c == 0xE0) low = 0xA0; if (c == 0xED) high = 0x9F; }
    else if (c >= 0xF0 && c <= 0xF4) { more = 3; if (c == 0xF0) low = 0x90; if (c == 0xF4) high = 0x8F; }
    else return 0;
    if (i + more >= n) return 0;
    if (p[i + 1] < low || p[i + 1] > high) return 0;
    for (int k = 2; k <= more; k++)
      if (p[i + k] < 0x80 || p[i + k] > 0xBF) return 0;
    i += more + 1;
  }
  return 1;
}
/* Bytes as a text, or a ConversionError. */
static Result_String_Error vex_Bytes_to_string(vex_Bytes a) {
  if (!vex_utf8(a.items, a.length)) return (Result_String_Error){ 0, 0, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
  return (Result_String_Error){ 1, vex_string_part((const char *)a.items, (size_t)a.length), (VexError){ 0, 0, 0 } };
}
/* Bytes from numbers, each from 0 to 255, or a ConversionError. */
static Result_Bytes_Error vex_Bytes_from_integers(vex_List_Integer integers) {
  int64_t *c = integers.items;
  for (int64_t i = 0; i < integers.length; i++)
    if (c[i] < 0 || c[i] > 255)
      return (Result_Bytes_Error){ 0, { 0, 0 }, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
  unsigned char *items = vex_alloc((size_t)integers.length);
  for (int64_t i = 0; i < integers.length; i++) items[i] = (unsigned char)c[i];
  return (Result_Bytes_Error){ 1, { integers.length, items }, (VexError){ 0, 0, 0 } };
}
/* Bytes as Vex writes them: Bytes(value = [104, 105]). */
static const char *vex_bytes_text(vex_Bytes a) {
  char *s = vex_alloc((size_t)a.length * 5 + 24), *p = s;
  p += sprintf(p, "Bytes(value = [");
  for (int64_t i = 0; i < a.length; i++) p += sprintf(p, i ? ", %d" : "%d", a.items[i]);
  sprintf(p, "])");
  return s;
}
