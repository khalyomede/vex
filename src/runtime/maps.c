/* Map and Set, and how their keys are hashed and compared.
   Needs: decimal_sums.c (comparing keys), random.c (the key of the hash), memory.c. */
#include "decimal_sums.c"


/* Maps: keys and values in the order they were added, and slots, a table that finds
   the place of a key from its hash. A slot holds that place plus one, or 0 when empty: a
   map holds 4 billion keys at most, so a slot is half as large as a pointer. There are
   always at least twice as many slots as keys, so a search ends quickly.
   Keys often come from outside, like in the JSON a client sends: chosen so that they all
   want the same slots, each search would go through all of them. So their hash is
   SipHash-1-3, with a key drawn when the program makes its first map: without it, nobody
   can tell which slot a key goes to. The order of a map never depends on it. A hash starts
   from vex_sip, four words made of the key once. */
typedef uint64_t (*vex_key_hash)(const void *);
typedef int (*vex_key_equals)(const void *, const void *);
typedef struct { uint64_t a, b, c, d; } vex_Sip;
static vex_Sip vex_sip;
static void vex_sip_key(const uint64_t key[2]) {
  vex_sip = (vex_Sip){ key[0] ^ 0x736f6d6570736575ULL, key[1] ^ 0x646f72616e646f6dULL,
                       key[0] ^ 0x6c7967656e657261ULL, key[1] ^ 0x7465646279746573ULL };
}
#define VEX_SIP static inline __attribute__((always_inline))
VEX_SIP void vex_sip_round(vex_Sip *s) {
#define VEX_ROL(x, k) ((x) << (k) | (x) >> (64 - (k)))
  s->a += s->b; s->b = VEX_ROL(s->b, 13) ^ s->a; s->a = VEX_ROL(s->a, 32);
  s->c += s->d; s->d = VEX_ROL(s->d, 16) ^ s->c;
  s->a += s->d; s->d = VEX_ROL(s->d, 21) ^ s->a;
  s->c += s->b; s->b = VEX_ROL(s->b, 17) ^ s->c; s->c = VEX_ROL(s->c, 32);
#undef VEX_ROL
}
VEX_SIP void vex_sip_add(vex_Sip *s, uint64_t word) {
  s->d ^= word;
  vex_sip_round(s);
  s->a ^= word;
}
VEX_SIP uint64_t vex_sip_end(vex_Sip *s) {
  s->c ^= 0xff;
  vex_sip_round(s);
  vex_sip_round(s);
  vex_sip_round(s);
  return s->a ^ s->b ^ s->c ^ s->d;
}
/* The length of a number is always the same, so it is not hashed with it. */
static uint64_t vex_hash_Integer(const void *p) {
  vex_Sip s = vex_sip;
  vex_sip_add(&s, (uint64_t)*(const int64_t *)p);
  return vex_sip_end(&s);
}
static int vex_key_equals_Integer(const void *a, const void *b) { return *(const int64_t *)a == *(const int64_t *)b; }
static int vex_key_equals_Boolean(const void *a, const void *b) { return !*(const int *)a == !*(const int *)b; }
/* Eight bytes at a time, then those left with the length above them. */
static uint64_t vex_hash_String(const void *p) {
  const char *t = *(const char *const *)p;
  size_t n = strlen(t), left = n;
  uint64_t word, last = (uint64_t)n << 56;
  uint32_t four;
  uint16_t two;
  vex_Sip s = vex_sip;
  for (; left >= 8; left -= 8, t += 8) {
    memcpy(&word, t, 8);
    vex_sip_add(&s, word);
  }
  int at = 0;
  if (left & 4) { memcpy(&four, t, 4); last |= four; t += 4; at = 32; }
  if (left & 2) { memcpy(&two, t, 2); last |= (uint64_t)two << at; t += 2; at += 16; }
  if (left & 1) last |= (uint64_t)(unsigned char)*t << at;
  vex_sip_add(&s, last);
  return vex_sip_end(&s);
}
static int vex_key_equals_String(const void *a, const void *b) {
  return strcmp(*(const char *const *)a, *(const char *const *)b) == 0;
}
/* 2.5 and 2.50 are the same key: the zeros at the end are dropped before hashing. */
static uint64_t vex_hash_Decimal(const void *p) {
  vex_Decimal d = *(const vex_Decimal *)p;
  while (d.scale > 0 && d.digits % 10 == 0) { d.digits /= 10; d.scale--; }
  vex_Sip s = vex_sip;
  vex_sip_add(&s, (uint64_t)d.digits);
  vex_sip_add(&s, (uint64_t)d.scale);
  return vex_sip_end(&s);
}
static int vex_key_equals_Decimal(const void *a, const void *b) {
  return vex_decimal_compare(*(const vex_Decimal *)a, *(const vex_Decimal *)b) == 0;
}
/* An enumerable is known by its tag alone, and a Boolean by whether it is 0: as few keys as
   the program has variants, so nobody can choose many wanting the same slot. */
static uint64_t vex_hash_tag(const void *p) { return (uint64_t)*(const int *)p; }
static int vex_key_equals_tag(const void *a, const void *b) { return *(const int *)a == *(const int *)b; }
static uint64_t vex_hash_Boolean(const void *p) { return !*(const int *)p; }

/* New slots for a map, all empty. Where a key goes depends on its hash once there are two of
   them: the key of the hashes is drawn before. */
static void vex_map_slots(vex_Map *m, int64_t capacity) {
  static int drawn = 0;
  if (!drawn && capacity > 1) {
    uint64_t key[2];
    vex_random_fill(key, sizeof key);
    vex_sip_key(key);
    drawn = 1;
  }
  m->capacity = capacity;
  m->slots = vex_alloc((size_t)capacity * sizeof *m->slots);
  memset(m->slots, 0, (size_t)capacity * sizeof *m->slots);
}
/* An empty map, with room for n keys and their values. */
static vex_Map vex_map_start(int64_t n, size_t ks, size_t vs) {
  if (n >= UINT32_MAX) vex_out_of_memory();
  vex_Map m = { 0, vex_alloc((size_t)n * ks), vex_alloc((size_t)n * vs), 0, 0 };
  vex_head(m.keys)->room = vex_head(m.values)->room = (uint32_t)n;
  int64_t capacity = 1;
  while (capacity < 2 * n) capacity *= 2;
  vex_map_slots(&m, capacity);
  return m;
}
/* Gives each key of a map its place in the slots, all empty before: its first free one. */
static inline void vex_map_place(vex_Map m, size_t ks, vex_key_hash hash) {
  uint32_t *slots = m.slots;
  uint64_t last = (uint64_t)(m.capacity - 1);
  for (int64_t i = 0; i < m.length; i++) {
    uint64_t s = hash((const char *)m.keys + i * ks) & last;
    while (slots[s]) s = (s + 1) & last;
    slots[s] = (uint32_t)(i + 1);
  }
}
/* New slots for the keys of a map. */
static uint32_t *vex_map_index(vex_Map m, int64_t capacity, size_t ks, vex_key_hash hash) {
  vex_map_slots(&m, capacity);
  vex_map_place(m, ks, hash);
  return m.slots;
}
/* The place of key, whose hash is known, in the map, or -1, with the slot it would take in *slot. */
static int64_t vex_map_seek(vex_Map m, const void *key, size_t ks, uint64_t hash, vex_key_equals equals, uint64_t *slot) {
  for (uint64_t i = hash & (uint64_t)(m.capacity - 1);; i = (i + 1) & (uint64_t)(m.capacity - 1)) {
    int64_t s = m.slots[i];
    if (s == 0) {
      *slot = i;
      return -1;
    }
    if (equals((const char *)m.keys + (s - 1) * ks, key)) return s - 1;
  }
}
static int64_t vex_map_look(vex_Map m, const void *key, size_t ks, vex_key_hash hash, vex_key_equals equals, uint64_t *slot) {
  return vex_map_seek(m, key, ks, hash(key), equals, slot);
}
/* The place of key in the map, or -1. */
static int64_t vex_map_find(vex_Map m, const void *key, size_t ks, vex_key_hash hash, vex_key_equals equals) {
  uint64_t slot;
  return m.length ? vex_map_look(m, key, ks, hash, equals, &slot) : -1;
}
/* A map of n keys and values, in order. A key given again keeps its first place, with the
   last value given for it. */
static vex_Map vex_map_build(int64_t n, const void *keys, const void *values, size_t ks, size_t vs,
                             vex_key_hash hash, vex_key_equals equals) {
  vex_Map m = vex_map_start(n, ks, vs);
  uint64_t slot;
  for (int64_t i = 0; i < n; i++) {
    const char *key = (const char *)keys + i * ks, *value = (const char *)values + i * vs;
    int64_t j = vex_map_look(m, key, ks, hash, equals, &slot);
    if (j >= 0) { memcpy((char *)m.values + j * vs, value, vs); continue; }
    memcpy((char *)m.keys + m.length * ks, key, ks);
    memcpy((char *)m.values + m.length * vs, value, vs);
    m.slots[slot] = (uint32_t)++m.length;
  }
  return m;
}
/* A map with the same keys and values, in blocks of its own with room for one more. */
__attribute__((unused)) static vex_Map vex_map_copy(vex_Map m, size_t ks, size_t vs) {
  vex_Map r = m;
  r.keys = vex_copy(m.keys, m.length, ks);
  r.values = vex_copy(m.values, m.length, vs);
  r.slots = vex_alloc((size_t)m.capacity * sizeof *m.slots);
  memcpy(r.slots, m.slots, (size_t)m.capacity * sizeof *m.slots);
  return r;
}
/* Adds a key that is not in the map, at the end, with its value, in the slot vex_map_look
   gave for it. The map is changed in place: nothing else uses it. */
__attribute__((unused)) static void vex_map_add(vex_Map *m, const void *key, const void *value, size_t ks, size_t vs, vex_key_hash hash, uint64_t slot) {
  if (m->length + 1 >= UINT32_MAX) vex_out_of_memory();
  m->keys = vex_room(m->keys, m->length, ks);
  m->values = vex_room(m->values, m->length, vs);
  memcpy((char *)m->keys + m->length * ks, key, ks);
  memcpy((char *)m->values + m->length * vs, value, vs);
  m->length++;
  if (m->capacity >= 2 * m->length) {
    m->slots[slot] = (uint32_t)m->length;
    return;
  }
  /* Twice as many slots, where each key is given its place again. */
  vex_free(m->slots);
  m->capacity *= 2;
  m->slots = vex_map_index(*m, m->capacity, ks, hash);
}
/* Sets are maps whose values take no room: one block of them does for many sets. Both sets'
   values, in order, without duplicates: those of a, then those that it does not have. When
   there are none, a itself, that the caller then shares. The slots are never more than the
   values need: how many are new is guessed from a few of them, spread over b, and the slots
   are made again after a wrong guess. Never inlined: small sets are measurably faster so. */
__attribute__((noinline)) static vex_Map vex_set_union(vex_Map a, vex_Map b, size_t ks, vex_key_hash hash, vex_key_equals equals) {
  const char *keys = b.keys;
  uint64_t slot, hashes[32];
  int64_t places[33], looked = 2, step = b.length - 1, added = 0, i = 0, n = 0;
  if (b.length < 2) looked = b.length;
  else if (b.length >= 32) {
    looked = b.length < 512 ? b.length / 16 : 32;
    step /= looked - 1;
  }
  for (; n < looked; n++) {
    places[n] = n * step;
    const char *key = keys + places[n] * ks;
    hashes[n] = hash(key);
    added += vex_map_seek(a, key, ks, hashes[n], equals, &slot) < 0;
  }
  places[n] = b.length;
  n = 0;
  if (!added) {
    for (; i < b.length; i++)
      if (i == places[n]) n++;
      else if (vex_map_look(a, keys + i * ks, ks, hash, equals, &slot) < 0) break;
    if (i == b.length) return a;
  }
  int64_t most = a.length + b.length - i, likely = a.length + (added == looked ? b.length : b.length * added / looked), capacity = a.capacity;
  if (most >= UINT32_MAX) vex_out_of_memory();
  while (capacity < 2 * likely) capacity *= 2;
  vex_Map r = { a.length, vex_alloc((size_t)most * ks), a.values, 0, capacity };
  vex_retain(r.values);
  vex_head(r.keys)->room = (uint32_t)most;
  memcpy(r.keys, a.keys, (size_t)a.length * ks);
  if (capacity > a.capacity) r.slots = vex_map_index(r, capacity, ks, hash);
  else {
    r.slots = vex_alloc((size_t)capacity * sizeof *r.slots);
    memcpy(r.slots, a.slots, (size_t)capacity * sizeof *r.slots);
  }
  for (; i < b.length; i++) {
    const char *key = keys + i * ks;
    if (vex_map_seek(r, key, ks, i == places[n] ? hashes[n++] : hash(key), equals, &slot) >= 0) continue;
    memcpy((char *)r.keys + r.length * ks, key, ks);
    r.length++;
    if (r.capacity >= 2 * r.length) r.slots[slot] = (uint32_t)r.length;
    else {
      vex_free(r.slots);
      r.capacity *= 2;
      r.slots = vex_map_index(r, r.capacity, ks, hash);
    }
  }
  for (capacity = a.capacity; capacity < 2 * r.length;) capacity *= 2;
  if (capacity < r.capacity) {
    vex_free(r.slots);
    r.capacity = capacity;
    r.slots = vex_map_index(r, capacity, ks, hash);
  }
  r.keys = vex_fit(r.keys, r.length, most, ks);
  return r;
}
/* The values of a that b has too (present = 1), or that b does not have (present = 0). */
static vex_Map vex_set_keep(vex_Map a, vex_Map b, int present, size_t ks, vex_key_hash hash, vex_key_equals equals) {
  char *keys = vex_alloc(a.length * ks);
  int64_t n = 0;
  for (int64_t i = 0; i < a.length; i++) {
    const char *key = (const char *)a.keys + i * ks;
    if ((vex_map_find(b, key, ks, hash, equals) >= 0) == present) memcpy(keys + n++ * ks, key, ks);
  }
  vex_Map r = vex_map_build(n, keys, keys, ks, 0, hash, equals);
  vex_free(keys);
  return r;
}
/* A new map: the same, without key. Always new, even without the key: its blocks are its own. */
static vex_Map vex_map_without(vex_Map m, const void *key, size_t ks, size_t vs, vex_key_hash hash, vex_key_equals equals) {
  int64_t j = vex_map_find(m, key, ks, hash, equals);
  if (j < 0) return vex_map_copy(m, ks, vs);
  int64_t n = m.length - 1;
  vex_Map r = vex_map_start(n, ks, vs);
  r.length = n;
  memcpy(r.keys, m.keys, j * ks);
  memcpy(r.values, m.values, j * vs);
  memcpy((char *)r.keys + j * ks, (const char *)m.keys + (j + 1) * ks, (n - j) * ks);
  memcpy((char *)r.values + j * vs, (const char *)m.values + (j + 1) * vs, (n - j) * vs);
  vex_map_place(r, ks, hash);
  return r;
}
