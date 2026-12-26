/* JSON read with little memory, whatever the text: a client of a server chooses it. Large
   texts made to cost the most, which fit the type or not, are read here, counting what is
   held meanwhile: the value read, and a few bytes for each byte of the text at most. Each
   must take a time in proportion to its length, and leave nothing behind. A text written in
   JSON is in memory once. The runtime is the one vexc wrote for main.vex, in main.c. */
#define _GNU_SOURCE
#include <malloc.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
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

/* The text being made: about a megabyte. */
#define LONG 1000000
static char text[2 * LONG];
static size_t length;
static void add(const char *format, ...) {
  va_list values;
  va_start(values, format);
  length += (size_t)vsnprintf(text + length, sizeof text - length, format, values);
  va_end(values);
}
/* The same piece until the text is long; %d in it is 0, then 1... */
static void fill(const char *piece) {
  for (int i = 0; length < LONG; i++) add(piece, i);
}
static void times(int n, const char *piece) {
  while (n--) add("%s", piece);
}
/* Reads the text, then says what it gave, and whether it held less than most bytes for each
   byte of the text, beyond the value itself. */
static void check(const char *what, double most) {
  long before = held_most = held;
  int alive = (int)vex_live;
  clock_t start = clock();
  vex_T_Node node;
  VexError e = { 0, 0, 0 };
  int ok = vex_json_parse(text, &node, &vex_json_of_Node, &e);
  double seconds = (double)(clock() - start) / CLOCKS_PER_SEC, each = (double)(held_most - before) / (double)length;
  if (ok) vex_json_release_object(&node, &vex_json_of_Node);
  const char *message = ok ? "read" : vex_error_message(e);
  printf("%s: %.75s%s\n", what, message, strlen(message) > 75 ? "..." : "");
  if (each > most) printf("  held %.1f bytes for each one of the text, more than %.1f\n", each, most);
  if (seconds > 1) printf("  took %.1f s\n", seconds);
  if (!ok) {
    vex_release_text(message);
    vex_release_Error(e);
  }
  if (vex_live != alive || held != before) printf("  left %d values, %ld bytes\n", (int)vex_live - alive, held - before);
  length = 0;
}

int main(void) {
  vex_leaks_start();

  /* Values the type does not have are looked at, and nothing is kept of them. */
  add("{\"other\":["), fill("[],"), add("0],\"id\":1}");
  check("lists left out", 0.1);
  add("{\"other\":["), fill("{\"a\":%d},"), add("0],\"id\":1}");
  check("objects left out", 0.1);
  add("{\"other\":\""), fill("\\u00e9"), add("\",\"id\":1}");
  check("a text left out", 0.1);
  times(1, "{\"other\":"), times(500, "["), add("\""), fill("x"), add("\""), times(500, "]"), add(",\"id\":1}");
  check("lists in lists left out", 0.1);

  /* The keys the type does not have: each may be there twice. */
  add("{"), fill("\"%d\":0,"), add("\"id\":1}");
  check("keys left out", 4);
  add("{"), fill("\"%d\":0,"), add("\"id\":1,\"9\":0}");
  check("keys left out, one there twice", 4);
  add("{"), fill("\"a long start, the same for all of these keys %d\":0,"), add("\"id\":1}");
  check("long keys left out", 4);
  add("{"), fill("\"\\u0061%d\":0,"), add("\"a7\":1,\"id\":1}");
  check("escaped keys left out, one there twice", 4);

  /* A value that does not fit: what follows is only looked at. */
  add("{\"id\":true,\"numbers\":["), fill("%d,"), add("0]}");
  check("wrong first", 0.1);
  add("{\"id\":1,\"nodes\":7,\"other\":{"), fill("\"%d\":{},"), add("\"x\":0}}");
  check("wrong before an object", 4);
  add("{\"id\":1,\"numbers\":["), fill("1,"), add("null]}");
  check("wrong last", 8);
  add("{\"id\":1,\"numbers\":["), fill("1,"), add("1");
  check("not JSON at the end", 8);

  /* A wrong value under 500 others, each with more after it, then a key there twice. */
  times(500, "{\"id\":1,\"next\":"), add("3");
  for (int i = 0; i < 500; i++) {
    add(",\"more\":\"");
    for (int k = 0; k < 1900; k++) text[length++] = 'x';
    add("\"}");
  }
  check("wrong at the deepest", 0.5);
  times(500, "{\"id\":1,\"next\":"), add("3"), fill(" "), times(499, "}"), add(",\"id\":2}");
  check("wrong at the deepest, a key there twice around it", 0.5);
  times(500, "{\"k\":0,\"next\":"), add("{}"), times(500, ",\"k\":0}"), fill(" ");
  check("a key there twice at each depth", 0.5);
  times(600, "{\"next\":"), fill("[");
  check("too deep", 0.5);

  /* What fits: the value, and half of it more at most while its list grows. */
  add("{\"id\":1,\"numbers\":["), fill("%d,"), add("0]}");
  check("numbers", 3);
  add("{\"id\":1,\"name\":\""), fill("text "), add("\"}");
  check("a text", 1.1);
  add("{\"id\":1,\"named\":{"), fill("\"%d\":0,"), add("\"0\":0}}");
  check("a map, a key there twice", 14);

  /* Written, a text is in the block it keeps, without the room left. */
  vex_JsonOut out = { 0, 0, 0 };
  long before = held_most = held;
  vex_out_add(&out, "[", 1);
  for (int i = 0; i < LONG; i++) vex_json_write_Integer(&out, i), vex_out_add(&out, ",", 1);
  const char *written = vex_out_done(&out);
  size_t n = strlen(written);
  printf("written: %zu bytes, held once: %s, no room left: %s\n", n, held_most - before <= 2 * (long)n ? "yes" : "no",
         held - before < (long)n + 5000 ? "yes" : "no");
  vex_free(written);
  return 0;
}
