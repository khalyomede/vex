/* What a Secret holds is filled with zeros before its memory is given back, whoever used it
   last. Before each line the program prints, this says how many of the blocks given back since
   the last one still held what the secrets of main.vex are made of. What is made from a secret,
   like a longer text, is not one, and is found. The runtime is the one vexc wrote for main.vex,
   in main.c. */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#ifdef __APPLE__
#include <malloc/malloc.h>
#define malloc_usable_size malloc_size
#else
#include <malloc.h>
#endif
static int found = 0;
static void look(const void *p) {
  static const char text[] = "hidden in a text", number[] = "^^^^^^^^";
  size_t size = p ? malloc_usable_size((void *)p) : 0;
  if (memmem(p, size, text, sizeof text - 1) || memmem(p, size, number, sizeof number - 1)) found++;
}
static void looked_free(void *p) {
  look(p);
  free(p);
}
static void *looked_realloc(void *p, size_t size) {
  look(p);
  return realloc(p, size);
}
static ssize_t looked_write(int fd, const void *line, size_t length) {
  if (fd == STDOUT_FILENO) {
    char first[32];
    int n = snprintf(first, sizeof first, "%d found: ", found);
    if (write(fd, first, (size_t)n) < 0) return -1;
    found = 0;
  }
  return write(fd, line, length);
}
#define free looked_free
#define realloc looked_realloc
#define write looked_write
#include "main.c"
