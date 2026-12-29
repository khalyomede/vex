/* Values on the heap: allocated here, shared and released by counting who uses them.
   Needs: values.h, out_of_memory.c. */
#include "number_texts.c"


/* Every value on the heap is allocated here, behind a header holding its counter: the
   number of things using it. An empty list still gets a valid pointer. */
static int64_t vex_live = 0, vex_live_peak = 0;
__attribute__((noinline)) static void *vex_alloc(size_t size) {
  vex_Head *h = vex_malloc(sizeof *h + (size ? size : 1));
  h->refs = 1;
  h->check = VEX_CHECK;
  h->room = 0;
  if (++vex_live > vex_live_peak) vex_live_peak = vex_live;
  return h + 1;
}
/* A block of malloc(3), whose first bytes were left for the header, becomes a value with one
   user: until then nobody counts it, like a line whose end has not come yet. */
__attribute__((unused)) static void *vex_counted(vex_Head *h) {
  *h = (vex_Head){ 1, VEX_CHECK, 0 };
  if (++vex_live > vex_live_peak) vex_live_peak = vex_live;
  return h + 1;
}
/* The header of a value. A value without one is a bug in vexc: stop at once. */
__attribute__((noreturn, cold)) static void vex_not_counted(void) {
  fputs("vex: a value without a counter was counted\n", stderr);
  abort();
}
static vex_Head *vex_head(const void *p) {
  vex_Head *h = (vex_Head *)p - 1;
  if (h->check != VEX_CHECK) vex_not_counted();
  return h;
}
/* What a Secret holds is hidden: a block whose counter has this bit too. Whoever is its last
   user, vex_free then fills it with zeros. Its counter is never 1, so nothing changes it in
   place (see vex_only_user): what is made from it goes to another block, an ordinary one. */
#define VEX_HIDDEN (INT64_C(1) << 62)
/* Hides the block p of size bytes: whether it was not hidden yet. Its room, of no use to a
   block that never grows, says how much to fill, up to 4 GB. A text written in the code is in
   the file of the program anyway. */
__attribute__((unused)) static int vex_hide(const void *p, size_t size) {
  vex_Head *h = vex_head(p);
  if (h->refs <= 0 || h->refs >= VEX_HIDDEN) return 0;
  h->refs += VEX_HIDDEN;
  h->room = size > UINT32_MAX ? UINT32_MAX : (uint32_t)size;
  return 1;
}
/* One more user. A text written in the code is never freed, so it is never counted. */
__attribute__((unused)) static void vex_retain(const void *p) {
  vex_Head *h = vex_head(p);
  if (h->refs > 0) h->refs++;
}
/* One user less: 1 when that was the last one, and the caller must then release what the
   value holds and free it. */
__attribute__((unused)) static int vex_drop(const void *p) {
  vex_Head *h = vex_head(p);
  return h->refs > 0 && (--h->refs & ~VEX_HIDDEN) == 0;
}
/* Not inlined: gcc would otherwise warn that a text written in the code may be freed,
   not seeing that its counter of -1 never reaches 0. */
__attribute__((noinline)) static void vex_free(const void *p) {
  vex_Head *h = vex_head(p);
  if (h->refs >= VEX_HIDDEN) {
    memset(h + 1, 0, h->room);
    /* Nothing reads these zeros, so the compiler would leave them out without this. */
    __asm__ __volatile__("" : : "r"(h) : "memory");
  }
  /* Both at once: free(3) may read them as one number, which is slow after writing half. */
  h->check = h->room = 0;
  vex_live--;
  free(h);
}
/* Whether nothing else uses a value: its only user, who is done with it, can then change
   it in place to make the next one, like a list with one more item. */
__attribute__((unused)) static int vex_only_user(const void *p) { return vex_head(p)->refs == 1; }
/* The block p of length items of size bytes, with only one user, where one more item can
   be added. It grows by half when it is full, so adding items one by one copies each of
   them a few times at most. Its room is how many items it can hold, or 0 when it was made
   for the ones it has (or for more than 4 billion: it then grows by one). */
__attribute__((unused)) static void *vex_room(void *p, int64_t length, size_t size) {
  vex_Head *h = vex_head(p);
  if (h->room > length || size == 0) return p;
  uint64_t room = (uint64_t)length + (uint64_t)length / 2 + 4;
  if (room > UINT32_MAX) room = (uint64_t)length + 1;
  h = vex_realloc(h, sizeof *h + room * size);
  h->room = room > UINT32_MAX ? 0 : (uint32_t)room;
  return h + 1;
}
/* The block p, with only one user, made for size bytes. Not inlined, like vex_free: gcc would
   otherwise warn about a value that was given away, not seeing that nothing uses it after. */
__attribute__((noinline)) static void *vex_resize(void *p, size_t size) {
  vex_Head *h = vex_realloc(vex_head(p), sizeof *h + (size ? size : 1));
  return h + 1;
}
/* A copy of the block p of length items, with room for one more. */
__attribute__((unused)) static void *vex_copy(const void *p, int64_t length, size_t size) {
  void *copy = vex_alloc(((size_t)length + 1) * size);
  memcpy(copy, p, (size_t)length * size);
  if (length < UINT32_MAX) vex_head(copy)->room = (uint32_t)length + 1;
  return copy;
}
/* The block p, with only one user, made for room items when only length of them came: its
   room is given back when more than a third of it is not used, the most that vex_room
   leaves, and at least VEX_FIT_MIN bytes. Less is not worth the time: a few nanoseconds, as
   long as filter takes to look at ten Integers. A few items go to a new block, which is
   faster than cutting theirs. */
#define VEX_FIT_MIN 1024
__attribute__((unused)) static void *vex_fit(void *p, int64_t length, int64_t room, size_t size) {
  size_t used = (size_t)length * size;
  if (room - length <= room / 3 || (size_t)(room - length) * size < VEX_FIT_MIN) return p;
  if (used <= 1024) {
    void *few = vex_alloc(used);
    memcpy(few, p, used);
    vex_free(p);
    return few;
  }
  vex_Head *h = vex_head(p), *cut;
  h->room = 0;
  cut = realloc(h, sizeof *h + used);
  return (cut ? cut : h) + 1;
}
/* A text given to one more user, who will release it. */
static const char *vex_share(const char *p) {
  vex_retain(p);
  return p;
}
/* A user of a text is done with it: freed when it was the last. */
static void vex_release_text(const char *p) {
  if (vex_drop(p)) vex_free(p);
}
/* The same, called rather than written in place: for code that runs at most once in each
   call of an async function, or for each message of a server, next to which a call costs
   nothing, while each copy takes gcc a while to compile. See apart, in generate. */
__attribute__((noinline)) static void vex_apart_retain(const void *p) { vex_retain(p); }
__attribute__((noinline)) static const char *vex_apart_share(const char *p) { return vex_share(p); }
__attribute__((noinline)) static void vex_apart_release_text(const char *p) { vex_release_text(p); }
/* Nested values: releasing a block releases what it holds, like a list its items, which may
   hold more, a million deep for a value built by a loop. Each level would go deeper on the
   stack, so past VEX_NESTED_MAX levels a block is left in vex_laters, and the first
   release, the one that nothing holds, takes them one after the other before it ends. A
   block goes there with one user again, and its release starts over: release is given a, a
   copy of the value whose block is p. */
#define VEX_NESTED_MAX 100
typedef struct vex_Later vex_Later;
struct vex_Later { vex_Later *next; void (*release)(const void *); char value[]; };
static vex_Later *vex_laters = 0;
static int vex_nested = 0;
/* A block's last user is gone: whether it is released later. If not, what it holds is
   released now, then vex_nested_end() ends it. */
__attribute__((unused)) static int vex_nested_later(const void *p, void (*release)(const void *), const void *a, size_t size) {
  if (vex_nested < VEX_NESTED_MAX) {
    vex_nested++;
    return 0;
  }
  vex_Later *l = vex_malloc(sizeof *l + size);
  l->next = vex_laters;
  l->release = release;
  memcpy(l->value, a, size);
  vex_laters = l;
  vex_head(p)->refs++;
  return 1;
}
__attribute__((unused)) static void vex_nested_end(void) {
  /* The first release stays counted while it takes the others, so theirs come here too. */
  while (vex_nested == 1 && vex_laters) {
    vex_Later *l = vex_laters;
    vex_laters = l->next;
    l->release(l->value);
    free(l);
  }
  vex_nested--;
}
/* A stored function's values: its block starts with how to release them. */
static void *vex_share_env(void *env) {
  if (env) vex_retain(env);
  return env;
}
static void vex_later_env(const void *env) { vex_release_env(*(void *const *)env); }
static void vex_release_env(void *env) {
  if (!env || !vex_drop(env) || vex_nested_later(env, vex_later_env, &env, sizeof env)) return;
  (*(void (**)(void *))env)(env);
  vex_free(env);
  vex_nested_end();
}
