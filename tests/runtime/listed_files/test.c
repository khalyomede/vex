/* The files of a folder are gathered in the list itself: nothing else holds their paths, and
   no room is left in it. The runtime is the one vexc wrote for main.vex, in main.c. */
#define _GNU_SOURCE
#include <malloc.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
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

/* Lists a folder, then shows how many files came, whether they are in order, and what is
   held: the paths, and a block of a pointer for each. */
static void check(const char *folder, int recursive) {
  long before = held_most = held;
  const char *path = vex_concat(1, folder);
  Result_List_File_Error r = vex_Directory_files(path, recursive);
  vex_release_text(path);
  if (!r.ok) {
    printf("%s: not read, %ld bytes held\n", folder, held - before);
    return;
  }
  const char **items = r.value.items;
  long n = (long)r.value.length, pointers = n * (long)sizeof *items, texts = 0;
  int sorted = 1;
  for (long i = 0; i < n; i++) {
    texts += (long)malloc_usable_size(vex_head(items[i]));
    if (i && strcmp(items[i - 1], items[i]) >= 0) sorted = 0;
  }
  printf("%s: %ld files, in order: %s, held once: %s, no room left: %s\n", folder, n, sorted ? "yes" : "no",
         held_most - before < texts + 2 * pointers + 2000 ? "yes" : "no", held - before <= texts + pointers + 100 ? "yes" : "no");
  vex_paths_release(r.value);
}

int main(void) {
  vex_leaks_start();
  mkdir("listed", 0777);
  mkdir("listed/inside", 0777);
  mkdir("listed/none", 0777);
  for (int i = 0; i < 3000; i++) {
    char name[64];
    snprintf(name, sizeof name, i % 3 ? "listed/%d.txt" : "listed/inside/%d.txt", i);
    FILE *f = fopen(name, "w");
    if (!f) return 2;
    fclose(f);
  }
  check("listed", 0);
  check("listed", 1);
  check("listed/none", 1);
  check("listed/0.txt", 1);
  check("listed/missing", 0);
  return 0;
}
