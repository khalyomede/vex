/* Thousands of unions of two sets, compared with a list searched from its start: the values,
   their order, the slots, no more than needed, and the first set given back when the other one
   adds nothing. The runtime is the one vexc wrote for main.vex, in main.c. */
#define main vex_program_main
#include "main.c"
#undef main

static uint64_t state = 88172645463325252u;
static uint64_t next(void) {
  state ^= state << 13;
  state ^= state >> 7;
  return state ^= state << 17;
}

/* A poor hash, so that most keys want the same slots, the last ones included. */
static uint64_t crowded(const void *key) { return *(const int64_t *)key % 3 ? ~UINT64_C(0) : 0; }

#define MOST 700
static vex_Map set_of(const int64_t *keys, int64_t n, vex_key_hash hash) {
  return vex_map_build(n, keys, keys, sizeof *keys, 0, hash, vex_key_equals_Integer);
}
static void drop(vex_Map m) {
  if (!vex_drop(m.keys)) return;
  vex_free(m.keys);
  if (vex_drop(m.values)) vex_free(m.values);
  vex_free(m.slots);
}
static int64_t least(int64_t length) {
  int64_t capacity = 1;
  while (capacity < 2 * length) capacity *= 2;
  return capacity;
}
/* Whether m has these keys, in this order, and nothing else in its slots. */
static int is(vex_Map m, const int64_t *keys, int64_t n, vex_key_hash hash) {
  int64_t used = 0;
  if (m.length != n || (n && memcmp(m.keys, keys, (size_t)n * sizeof *keys))) return 0;
  for (int64_t i = 0; i < m.capacity; i++) used += m.slots[i] != 0;
  for (int64_t i = 0; i < n; i++)
    if (vex_map_find(m, &keys[i], sizeof *keys, hash, vex_key_equals_Integer) != i) return 0;
  return used == n;
}

/* How the second set shares values with the first one. */
enum { ALL, NONE, FIRST_HALF, LAST_HALF, ANY, ONLY_ENDS, ALL_BUT_ENDS, ONE_IS_NEW, WAYS };
static int shares(int way, int64_t i, int64_t n) {
  switch (way) {
    case ALL: return 1;
    case NONE: return 0;
    case FIRST_HALF: return i < n / 2;
    case LAST_HALF: return i >= n / 2;
    case ONLY_ENDS: return i == 0 || i == n - 1;
    case ALL_BUT_ENDS: return i > 0 && i < n - 1;
    case ONE_IS_NEW: return i != n / 3 + 1;
    default: return next() % 2;
  }
}

int main(void) {
  static const vex_key_hash hashes[] = { vex_hash_Integer, vex_hash_Integer, vex_hash_Integer, crowded };
  static int64_t first[MOST], second[MOST], both[2 * MOST];
  int wrong = 0, large = 0, given_back = 0, other = 0, unions = 0;
  vex_leaks_start();
  for (int round = 0; round < 6000; round++) {
    vex_key_hash hash = hashes[round % 4];
    int64_t most = hash == crowded ? 40 : round % 5 ? 70 : MOST, n = (int64_t)(next() % (uint64_t)most), m = (int64_t)(next() % (uint64_t)most), length = n;
    int way = round / 4 % WAYS;
    /* The even numbers, in an order that depends on the round, then odd ones when new. */
    int64_t start = (int64_t)(next() % MOST), taken = 0;
    for (int64_t i = 0; i < n; i++) both[i] = first[i] = 2 * ((start + i * 3) % 1000);
    for (int64_t i = 0; i < m; i++)
      if (taken < n && shares(way, i, m)) second[i] = first[n - ++taken];
      else both[length++] = second[i] = 2 * i + 1;
    vex_Map a = set_of(first, n, hash), b = set_of(second, m, hash);
    int64_t before = vex_live;
    vex_Map r = vex_set_union(a, b, sizeof *first, hash, vex_key_equals_Integer);
    unions++;
    if (r.keys == a.keys) {
      vex_retain(r.keys);
      given_back++;
      wrong += length != n || vex_live != before;
    } else other += length == n;
    wrong += !is(r, both, length, hash) || !is(a, first, n, hash) || !is(b, second, m, hash);
    large += r.capacity != least(length);
    drop(a);
    drop(b);
    wrong += !is(r, both, length, hash);
    drop(r);
  }
  printf("%d unions: %d wrong, %d with more slots than needed\n", unions, wrong, large);
  printf("nothing new: the first set given back %d times, a new one %d times\n", given_back, other);
  return 0;
}
