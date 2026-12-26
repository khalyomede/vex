/* An Integer and a Float written as a text.
   Needs: numbers.c, texts.c, memory.c. */
#include "out_of_memory.c"


/* The digits of n, written so that they stop right before end: where they start. At most
   20 characters, the sign included. */
static char *vex_digits(char *end, int64_t n) {
  uint64_t left = vex_magnitude(n);
  do *--end = (char)('0' + left % 10); while (left /= 10);
  if (n < 0) *--end = '-';
  return end;
}
static const char *vex_integer_to_text(int64_t n) {
  char digits[20], *end = digits + sizeof digits, *from = vex_digits(end, n);
  return vex_string_part(from, (size_t)(end - from));
}

/* A Float always has a dot, or an exponent: 200.0 reads "200.0". */
static void vex_float_dot(char *s) {
  if (!strpbrk(s, ".e")) strcat(s, ".0");
}
/* 15 significant digits. The compiler formats
   Floats the same way when it runs a constructor at compile time. */
static const char *vex_float_to_text(double f) {
  char *s = vex_alloc(32);
  snprintf(s, 30, "%.15g", f);
  vex_float_dot(s);
  return s;
}
