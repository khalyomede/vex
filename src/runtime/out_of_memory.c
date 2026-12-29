/* What a program does when the system has no memory left for it, and the runtime's own blocks
   of malloc(3): no Vex value, so nobody counts them, and free(3) gives them back.
   Needs nothing. */
#ifndef VEX_SQLITE_ALONE
#include "decimal_division.c"
#endif


/* Not abort(3): the system could then save the whole memory in a file, with what the program
   held in it. 134 is what a shell gives for one. Nothing here asks for memory. */
__attribute__((noreturn, cold)) static void vex_out_of_memory(void) {
  static const char message[] = "vex: out of memory\n";
  if (write(STDERR_FILENO, message, sizeof message - 1) < 0) {}
  _exit(134);
}
/* malloc(3) and realloc(3), which never give 0. */
static inline void *vex_malloc(size_t size) {
  void *p = malloc(size);
  if (!p) vex_out_of_memory();
  return p;
}
static inline void *vex_realloc(void *p, size_t size) {
  p = realloc(p, size);
  if (!p) vex_out_of_memory();
  return p;
}
/* An array of such a block, with room for at least n items: it starts with least, then
   doubles. */
__attribute__((noinline)) static void *vex_grown(void *items, size_t *size, size_t n, size_t least, size_t item) {
  size_t more = *size ? *size : least;
  while (more < n) more *= 2;
  *size = more;
  return vex_realloc(items, more * item);
}
static inline void *vex_grow(void *items, size_t *size, size_t n, size_t least, size_t item) {
  return n <= *size ? items : vex_grown(items, size, n, least, item);
}
