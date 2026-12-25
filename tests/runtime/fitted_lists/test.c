/* A list made from another one gives back the room it does not use: lists of one item, made
   from 10,000 by filter, awaited or not, and by unique, and the union of a set with itself.
   Then blocks of every size around those where vex_fit does something else. The runtime is
   the one vexc wrote for main.vex, in main.c. */
#define _GNU_SOURCE
#include <malloc.h>
#include <stdio.h>
#include <stdlib.h>
/* What the program holds, in bytes, and the most it held. */
static long held, held_most;
static void *hold(void *p) {
  if (p && (held += (long)malloc_usable_size(p)) > held_most) held_most = held;
  return p;
}
static void let_go(void *p) {
  if (p) held -= (long)malloc_usable_size(p);
}
static void *counted_malloc(size_t n) { return hold(malloc(n)); }
static void *counted_realloc(void *p, size_t n) {
  let_go(p);
  return hold(realloc(p, n));
}
static void counted_free(void *p) {
  let_go(p);
  free(p);
}
#define malloc counted_malloc
#define realloc counted_realloc
#define free counted_free
#define main vex_program_main
#include "main.c"
#undef main
#undef malloc
#undef realloc
#undef free
#include <sys/wait.h>

static void blocks(size_t size) {
  int wrong = 0, wasted = 0;
  for (int64_t room = 0; room < 700; room += room < 40 ? 1 : 13)
    for (int64_t length = 0; length <= room; length++) {
      long before = held;
      unsigned char *p = vex_alloc((size_t)room * size);
      for (size_t i = 0; i < (size_t)length * size; i++) p[i] = (unsigned char)(i * 31 + 7);
      p = vex_fit(p, length, room, size);
      for (size_t i = 0; i < (size_t)length * size; i++)
        if (p[i] != (unsigned char)(i * 31 + 7)) {
          wrong++;
          break;
        }
      /* The header, what malloc(3) rounds up, and what is not worth cutting. */
      size_t used = (size_t)length * size, block = malloc_usable_size(vex_head(p));
      if (block > used + sizeof(vex_Head) + 40 + VEX_FIT_MIN && block > used + used / 2 + sizeof(vex_Head) + 40) wasted++;
      /* It can still take more items. */
      p = vex_room(p, length, size);
      memset(p + used, 1, size);
      if (!vex_only_user(p)) wrong++;
      vex_free(p);
      if (held != before) wrong++;
    }
  printf("blocks of items of %d bytes: %d wrong, %d too large\n", (int)size, wrong, wasted);
}

int main(void) {
  blocks(1);
  blocks(8);
  blocks(24);
  fflush(stdout);
  pid_t program = fork();
  if (program == 0) {
    /* The program ends with exit(3). */
    held = held_most = 0;
    int code = vex_program_main();
    printf("exit %d, it held less than 4 MB: %s\n", code, held_most < 4000000 ? "yes" : "no");
    if (held_most >= 4000000) printf("it held up to %ld bytes\n", held_most);
    exit(0);
  }
  waitpid(program, 0, 0);
  return 0;
}
