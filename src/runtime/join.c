/* The texts of a list, one after the other, with a separator between them.
   Needs: memory.c. */
#include "process.c"

static const char *vex_join(int64_t length, const char **items, const char *separator) {
  size_t total = 1, gap = strlen(separator);
  for (int64_t i = 0; i < length; i++) total += strlen(items[i]) + (i ? gap : 0);
  char *s = vex_alloc(total), *end = s;
  for (int64_t i = 0; i < length; i++) {
    if (i) { memcpy(end, separator, gap); end += gap; }
    size_t n = strlen(items[i]);
    memcpy(end, items[i], n);
    end += n;
  }
  *end = '\0';
  return s;
}
