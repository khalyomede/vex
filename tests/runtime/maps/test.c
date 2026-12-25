/* Maps changed in place and copied, compared with a list of pairs searched from its start.
   The runtime is the one vexc wrote for main.vex, in main.c. */
#define main vex_program_main
#include "main.c"
#undef main
#include <sys/wait.h>

static uint64_t state = 88172645463325252u;
static uint64_t next(void) {
  state ^= state << 13;
  state ^= state >> 7;
  return state ^= state << 17;
}

/* A poor hash, so that most keys want the same slots, the last ones included. */
static uint64_t crowded(const void *key) { return *(const int64_t *)key % 3 ? ~UINT64_C(0) : 0; }

#define MOST 400
typedef struct { int64_t length, keys[MOST], values[MOST]; } Pairs;
static int64_t place(const Pairs *p, int64_t key) {
  for (int64_t i = 0; i < p->length; i++) if (p->keys[i] == key) return i;
  return -1;
}
static int wrong, checks;
static void check(vex_Map m, const Pairs *p, vex_key_hash hash) {
  int same = m.length == p->length && m.capacity >= 2 * m.length && !(m.capacity & (m.capacity - 1));
  int64_t used = 0;
  for (int64_t i = 0; i < m.capacity; i++) used += m.slots[i] != 0;
  if (used != m.length) same = 0;
  for (int64_t i = 0; same && i < m.length; i++)
    same = ((int64_t *)m.keys)[i] == p->keys[i] && ((int64_t *)m.values)[i] == p->values[i];
  for (int64_t key = -2; same && key < MOST + 2; key++)
    same = vex_map_find(m, &key, sizeof key, hash, vex_key_equals_Integer) == place(p, key);
  checks++;
  wrong += !same;
}
static void drop(vex_Map m) {
  vex_free(m.keys);
  vex_free(m.values);
  vex_free(m.slots);
}

/* The hash is SipHash-1-3: with a key of zeros, what another implementation of it gives. */
static void known_hashes(void) {
  static const struct { const char *text; uint64_t hash; } known[] = {
    { "", 0xd1fba762150c532c },
    { "a", 0x407448d2b89b1813 },
    { "id", 0xd560c7e4a29451c2 },
    { "name", 0xa8ff84c12d48cfa6 },
    { "content-type", 0x478b25eb91cddb6b },
    { "sixteen bytes ok", 0x990122690d52edb7 },
    { "a text that is longer than two words", 0xaba0794a0c38ff07 },
  };
  int right = 0;
  vex_sip_key((const uint64_t[2]){ 0, 0 });
  for (size_t i = 0; i < sizeof known / sizeof *known; i++) right += vex_hash_String(&known[i].text) == known[i].hash;
  printf("texts hashed as SipHash-1-3 does: %d\n", right);
}
/* Keys chosen by who knows all of the hash but its key, here thought to be 0: they all want
   the same slot, unless the key is another one, which each process draws. */
#define CHOSEN 1024
static int64_t compared;
static int count_equals(const void *a, const void *b) {
  compared++;
  return *(const int64_t *)a == *(const int64_t *)b;
}
static void chosen_keys(void) {
  static int64_t keys[CHOSEN];
  int64_t n = 0;
  vex_sip_key((const uint64_t[2]){ 0, 0 });
  for (int64_t key = 0; n < CHOSEN; key++)
    if (vex_hash_Integer(&key) % (2 * CHOSEN) == 0) keys[n++] = key;
  int ends[2];
  if (pipe(ends) != 0) exit(1);
  pid_t child = fork();
  drop(vex_map_build(CHOSEN, keys, keys, sizeof *keys, sizeof *keys, vex_hash_Integer, count_equals));
  if (child == 0) _exit(write(ends[1], &vex_sip, sizeof vex_sip) != sizeof vex_sip);
  vex_Sip other;
  int differ = read(ends[0], &other, sizeof other) == sizeof other && memcmp(&other, &vex_sip, sizeof other) != 0;
  waitpid(child, 0, 0);
  close(ends[0]);
  close(ends[1]);
  printf("keys chosen for one slot: %s compared, another process hashes %s\n", compared < 8 * CHOSEN ? "few" : "too many", differ ? "otherwise" : "the same way");
}

int main(void) {
  vex_leaks_start();
  known_hashes();
  chosen_keys();
  static const vex_key_hash hashes[] = { vex_hash_Integer, crowded };
  const size_t size = sizeof(int64_t);
  for (int h = 0; h < 2; h++) {
    vex_key_hash hash = hashes[h];
    static Pairs now, before;
    now.length = 0;
    vex_Map m = vex_map_build(0, 0, 0, size, size, hash, vex_key_equals_Integer);
    check(m, &now, hash);
    for (int round = 0; round < 3000; round++) {
      int64_t key = (int64_t)(next() % MOST), value = (int64_t)next(), at = place(&now, key);
      before = now;
      if (next() % 3 == 0) {
        vex_Map without = vex_map_without(m, &key, size, size, hash, vex_key_equals_Integer);
        check(m, &before, hash);
        drop(m);
        m = without;
        if (at >= 0) {
          now.length--;
          memmove(now.keys + at, now.keys + at + 1, (size_t)(now.length - at) * size);
          memmove(now.values + at, now.values + at + 1, (size_t)(now.length - at) * size);
        }
      } else if (at < 0) {
        /* Added to a copy or in place: the map copied stays as it was. */
        vex_Map old = m;
        int copied = next() % 2;
        if (copied) m = vex_map_copy(old, size, size);
        uint64_t slot;
        vex_map_look(m, &key, size, hash, vex_key_equals_Integer, &slot);
        vex_map_add(&m, &key, &value, size, size, hash, slot);
        if (copied) { check(old, &before, hash); drop(old); }
        now.keys[now.length] = key;
        now.values[now.length++] = value;
      }
      if (round % 10 == 0 || now.length < 20) check(m, &now, hash);
    }
    drop(m);
    /* A key given twice when the map is written keeps its first place, and its last value. */
    int64_t keys[] = { 5, 7, 5, 9, 7 }, values[] = { 1, 2, 3, 4, 5 };
    m = vex_map_build(5, keys, values, size, size, hash, vex_key_equals_Integer);
    check(m, &(Pairs){ 3, { 5, 7, 9 }, { 3, 5, 4 } }, hash);
    drop(m);
  }
  printf("%s, %d wrong\n", checks > 2000 ? "thousands of maps" : "too few maps", wrong);

  /* A list given one item at a time: its block moves a few times only. */
  int64_t *items = vex_alloc(0);
  int moves = 0, kept = 1;
  for (int64_t n = 0; n < 100000; n++) {
    uint32_t before = vex_head(items)->room;
    items = vex_room(items, n, size);
    moves += vex_head(items)->room != before;
    items[n] = n;
  }
  for (int64_t n = 0; n < 100000; n++) kept &= items[n] == n;
  uint32_t room = vex_head(items)->room;
  printf("100000 items: %s, all there: %s, room to spare below half: %s\n", moves < 100 ? "few moves" : "many moves", kept ? "yes" : "no", room <= 150004 ? "yes" : "no");
  vex_free(items);
  return 0;
}
