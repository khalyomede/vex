/* An Integer and a Float written as a text.
   Needs: numbers.c, conversions.c, texts.c, memory.c. */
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
/* How many digits follow the dot when a Float without its sign, size, has 15 in all: times
   vex_tens of it, size is from 10^14 to 10^15. -1 for one written with an exponent, below
   0.0001 or from 10^15, and on a machine that computes with more bits than a Float has. */
static inline int vex_float_places(double size) {
  if (size == 0) return 0;
  if (!(size >= 1e-4 && size < 1e15) || sizeof(double_t) != sizeof(double)) return -1;
  int places = size < 1 ? 18 : 14;
  while (size * vex_tens[places] >= 1e15) places--;
  return places;
}
/* Writes digits / 10^places right before end, without the zeros it ends with but always with
   a dot: where it starts. At most 21 characters, the sign included. */
static char *vex_float_digits(char *end, uint64_t digits, int places, int negative) {
  while (places && digits % 10 == 0) digits /= 10, places--;
  if (!places) *--end = '0';
  for (; places; places--, digits /= 10) *--end = (char)('0' + digits % 10);
  *--end = '.';
  end = vex_digits(end, (int64_t)digits);
  if (negative) *--end = '-';
  return end;
}
/* 15 significant digits. The compiler formats
   Floats the same way when it runs a constructor at compile time. */
static const char *vex_float_to_text(double f) {
  double size = fabs(f);
  int places = vex_float_places(size);
  if (places >= 0) {
    /* Below 2^50, the product is 1/16 away from the exact one at most, so unless it is that
       close to a half, both have the same nearest whole number: the 15 digits. 10^15 has 16. */
    double product = size * vex_tens[places];
    uint64_t digits = (uint64_t)(product + 0.5);
    if (fabs(product - (double)digits) < 0.4375 && digits < 1000000000000000) {
      char text[24], *end = text + sizeof text, *from = vex_float_digits(end, digits, places, signbit(f));
      return vex_string_part(from, (size_t)(end - from));
    }
  }
  char *s = vex_alloc(32);
  snprintf(s, 30, "%.15g", f);
  vex_float_dot(s);
  return s;
}
