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
   a dot: where it starts. At most 23 characters, the sign included. */
static char *vex_float_digits(char *end, uint64_t digits, int places, int negative) {
  while (places && digits % 10 == 0) digits /= 10, places--;
  if (!places) *--end = '0';
  for (; places; places--, digits /= 10) *--end = (char)('0' + digits % 10);
  *--end = '.';
  end = vex_digits(end, (int64_t)digits);
  if (negative) *--end = '-';
  return end;
}
/* The whole number nearest to size * 10^places, and the even one of two as near, as snprintf
   rounds, for 15 to 17 digits. Gives whether they read back as size. The product of Floats is
   a few units away at most, and whole numbers tell how many. size is m / 2^a and 10^places is
   ten / 2^b, so the exact product is left / 2^(a + b) after digits, where left is
   m * ten - digits * 2^(a + b). These two have up to 106 bits, but a + b is from 48 to 59, so
   left fits in 64 bits, and 64 bits that wrap around give it exactly. Never inlined: a price
   does not come here, and would be written more slowly. */
__attribute__((noinline)) static int vex_float_rounded(double size, int places, uint64_t *digits) {
  int a, b;
  uint64_t m = vex_float_parts(size, &a), ten = vex_float_parts(vex_tens[places], &b);
  uint64_t near = (uint64_t)(size * vex_tens[places]), one = (uint64_t)1 << (a + b);
  int64_t left = (int64_t)(m * ten - (near << (a + b)));
  near += (uint64_t)(left >> (a + b));
  left &= (int64_t)(one - 1);
  int up = (uint64_t)left + (near & 1) > one / 2;
  *digits = near + (uint64_t)up;
  if (up) left = (int64_t)one - left;
  /* size is the nearest Float up to half a step away, and a step is 1 / 2^a. Only before a power
     of two are steps shorter, but those have at most 15 digits here. */
  return (uint64_t)left * 2 < ten;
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
    if (fabs(product - (double)digits) >= 0.4375) vex_float_rounded(size, places, &digits);
    if (digits < 1000000000000000) {
      char text[24], *end = text + sizeof text, *from = vex_float_digits(end, digits, places, signbit(f));
      return vex_string_part(from, (size_t)(end - from));
    }
  }
  char *s = vex_alloc(32);
  snprintf(s, 30, "%.15g", f);
  vex_float_dot(s);
  return s;
}
