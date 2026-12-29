/* Bytes, the numbers in them, and whether some are a text.
   Needs: texts.c, memory.c. */
#include "texts.c"


/* Bytes: raw data in a block of its own, counted even when empty. A function given Bytes
   only borrows them, and gives back values of its own, but append, which is given the first
   ones. When the block's room says that it holds more than the bytes, a 0 follows them: the
   JSON of a body is read where it is thanks to it (see vex_json_parse_body). */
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
/* Bytes nothing else uses grow in place, and any other are copied first. The block grows by
   half when it is full, like a list's (see vex_room), so adding many small parts copies each
   byte a few times at most. */
static vex_Bytes vex_Bytes_append(vex_Bytes a, vex_Bytes b) {
  if (b.length == 0) return a;
  int64_t length = a.length + b.length;
  if (!vex_only_user(a.items)) {
    unsigned char *items = vex_alloc((size_t)length + 1);
    memcpy(items, a.items, (size_t)a.length);
    if (vex_drop(a.items)) vex_free(a.items);
    a.items = items;
    if (length < UINT32_MAX) vex_head(items)->room = (uint32_t)length + 1;
  } else if (vex_head(a.items)->room <= length) {
    int64_t room = a.length + a.length / 2 + 4;
    if (room <= length || room > UINT32_MAX) room = length + 1;
    a.items = vex_resize(a.items, (size_t)room);
    vex_head(a.items)->room = room > UINT32_MAX ? 0 : (uint32_t)room;
  }
  memcpy(a.items + a.length, b.items, (size_t)b.length);
  a.items[length] = 0;
  return (vex_Bytes){ length, a.items };
}
/* The length bytes from start, or none when they are not all there. */
static vex_Maybe_Bytes vex_Bytes_slice(vex_Bytes a, int64_t start, int64_t length) {
  if (start < 0 || length < 0 || start > a.length - length) return (vex_Maybe_Bytes){ 0 };
  vex_Bytes *value = vex_alloc(sizeof *value);
  *value = vex_bytes_of(length, (const char *)a.items + start);
  return (vex_Maybe_Bytes){ value };
}
/* Where b is first in a, from start, counted from the first byte of a. After a partial match,
   no byte of a is read again (Knuth, Morris and Pratt), so the time follows the length
   whatever the bytes are: borders[k] is how many of the first k + 1 bytes of b, but not all,
   also end them. */
static vex_Maybe_Integer vex_Bytes_position_of(vex_Bytes a, vex_Bytes b, int64_t start) {
  int64_t at = -1, few[32], *borders = few;
  if (start < 0 || start > a.length - b.length) return (vex_Maybe_Integer){ 0 };
  if (b.length == 0) at = start;
  else {
    if (b.length > 32) borders = vex_alloc((size_t)b.length * sizeof *borders);
    borders[0] = 0;
    for (int64_t i = 1, k = 0; i < b.length; i++) {
      while (k && b.items[i] != b.items[k]) k = borders[k - 1];
      if (b.items[i] == b.items[k]) k++;
      borders[i] = k;
    }
    for (int64_t i = start, k = 0; at < 0 && i < a.length; i++) {
      if (k == 0) {
        const unsigned char *first = memchr(a.items + i, b.items[0], (size_t)(a.length - i));
        if (!first) break;
        i = first - a.items;
      }
      while (k && a.items[i] != b.items[k]) k = borders[k - 1];
      if (a.items[i] == b.items[k]) k++;
      if (k == b.length) at = i + 1 - k;
    }
    if (borders != few) vex_free(borders);
  }
  if (at < 0) return (vex_Maybe_Integer){ 0 };
  int64_t *value = vex_alloc(sizeof *value);
  *value = at;
  return (vex_Maybe_Integer){ value };
}
/* How many bytes each IntegerFormat takes, by its tag, and whether it can be negative: see
   integer_formats in vexc.ml. The tag of ByteOrder.BigEndian is 1. */
static const int vex_integer_sizes[] = { 0, 2, 2, 4, 4, 8 }, vex_integer_signs[] = { 0, 0, 1, 0, 1, 1 };
static vex_Maybe_Integer vex_Bytes_integer_at(vex_Bytes a, int64_t index, vex_E_IntegerFormat format, vex_E_ByteOrder order) {
  int size = vex_integer_sizes[format.tag], unused = 64 - 8 * size;
  if (index < 0 || index > a.length - size) return (vex_Maybe_Integer){ 0 };
  uint64_t n = 0;
  for (int i = 0; i < size; i++) n = n << 8 | a.items[index + (order.tag == 1 ? i : size - 1 - i)];
  int64_t *value = vex_alloc(sizeof *value);
  /* Its first bit is the sign: moved to the top, then back with copies of it. */
  *value = vex_integer_signs[format.tag] ? (int64_t)(n << unused) >> unused : (int64_t)n;
  return (vex_Maybe_Integer){ value };
}
/* A number on 2, 4 or 8 bytes, or a ConversionError when it does not fit. */
static Result_Bytes_Error vex_Integer_to_bytes(int64_t a, vex_E_IntegerFormat format, vex_E_ByteOrder order) {
  int size = vex_integer_sizes[format.tag], unused = 64 - 8 * size;
  uint64_t n = (uint64_t)a;
  if (vex_integer_signs[format.tag] ? (int64_t)(n << unused) >> unused != a : n << unused >> unused != n)
    return (Result_Bytes_Error){ 0, { 0, 0 }, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
  unsigned char *items = vex_alloc((size_t)size);
  for (int i = 0; i < size; i++, n >>= 8) items[order.tag == 1 ? size - 1 - i : i] = (unsigned char)n;
  return (Result_Bytes_Error){ 1, { size, items }, (VexError){ 0, 0, 0 } };
}
/* Each byte with the one of b at the same place, or a DifferentLengthsError. */
static Result_Bytes_Error vex_Bytes_xor(vex_Bytes a, vex_Bytes b) {
  if (a.length != b.length) return (Result_Bytes_Error){ 0, { 0, 0 }, (VexError){ VEX_KIND_DifferentLengthsError, 0, 0 } };
  unsigned char *items = vex_alloc((size_t)a.length);
  for (int64_t i = 0; i < a.length; i++) items[i] = a.items[i] ^ b.items[i];
  return (Result_Bytes_Error){ 1, { a.length, items }, (VexError){ 0, 0, 0 } };
}
/* It reads them to the end, also when the first byte differs. memcmp stops there, and the time it
   takes then helps to guess a signature, byte after byte. */
static int vex_Bytes_equals(vex_Bytes a, vex_Bytes b) {
  uint64_t different = 0, x, y;
  int64_t i = 0;
  if (a.length != b.length) return 0;
  for (; i + 8 <= a.length; i += 8) {
    memcpy(&x, a.items + i, 8);
    memcpy(&y, b.items + i, 8);
    different |= x ^ y;
  }
  for (; i < a.length; i++) different |= a.items[i] ^ b.items[i];
  return different == 0;
}
/* The same for the texts that two secrets hold. */
static int vex_same_texts(const char *a, const char *b) {
  return vex_Bytes_equals((vex_Bytes){ (int64_t)strlen(a), (unsigned char *)a }, (vex_Bytes){ (int64_t)strlen(b), (unsigned char *)b });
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
/* The bytes that a text writes with two hexadecimal digits each, in lowercase or in capitals,
   or a ConversionError when it holds anything else. */
static Result_Bytes_Error vex_String_parse_hex(const char *a) {
  size_t digits = strlen(a);
  unsigned char *items = vex_alloc(digits / 2);
  int wrong = digits % 2;
  for (size_t i = 0; !wrong && i < digits; i += 2) {
    int high = vex_hex_digit((unsigned char)a[i]), low = vex_hex_digit((unsigned char)a[i + 1]);
    wrong = high < 0 || low < 0;
    if (!wrong) items[i / 2] = (unsigned char)(high << 4 | low);
  }
  if (!wrong) return (Result_Bytes_Error){ 1, { (int64_t)(digits / 2), items }, (VexError){ 0, 0, 0 } };
  vex_free(items);
  return (Result_Bytes_Error){ 0, { 0, 0 }, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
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
