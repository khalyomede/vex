/* Texts one after the other, like the parts of "${name}, ${city}".
   Needs: memory.c. */
#include "assertions.c"


static const char *vex_concat(int count, ...) {
  va_list ap;
  size_t length = 0;
  va_start(ap, count);
  for (int i = 0; i < count; i++) length += strlen(va_arg(ap, const char *));
  va_end(ap);
  char *s = vex_alloc(length + 1), *end = s;
  *end = '\0';
  va_start(ap, count);
  for (int i = 0; i < count; i++) end = stpcpy(end, va_arg(ap, const char *));
  va_end(ap);
  return s;
}
