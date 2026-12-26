/* From one simple type to another: a text read as a number, a Float as an Integer. Then what
   Booleans do.
   Needs: numbers.c. */
#include "quantities.c"

static int vex_Symbol_equals(const char *a, const char *b) { return strcmp(a, b) == 0; }
static double vex_Integer_to_float(int64_t a) { return (double)a; }
/* A number written the way Vex writes one: -12, or 2.5. */
static int vex_number_text(const char *s) {
  const char *p = s + (*s == '-');
  const char *q = p;
  while (*q >= '0' && *q <= '9') q++;
  if (q == p) return 0;
  if (*q == '\0') return 1;
  if (*q != '.') return 0;
  const char *r = ++q;
  while (*r >= '0' && *r <= '9') r++;
  return r > q && *r == '\0';
}
/* Reads the digits at p, and those after a dot if there is one, as one whole number: how many
   follow the dot, and where they end, or 0 when there is none, or none after the dot. 64 bits
   hold any 19 digits, the first zeros aside: with more of them, digits is wrong and fits is 0. */
static inline const char *vex_digits_read(const char *p, uint64_t *digits, int64_t *places, int *fits) {
  const char *first = p;
  uint64_t n = 0;
  while (*p >= '0' && *p <= '9') n = n * 10 + (uint64_t)(*p++ - '0');
  if (p == first) return 0;
  int64_t count = p - first;
  *places = 0;
  if (*p == '.') {
    const char *fraction = ++p;
    while (*p >= '0' && *p <= '9') n = n * 10 + (uint64_t)(*p++ - '0');
    if (p == fraction) return 0;
    *places = p - fraction;
    count += *places;
  }
  if (count > 19) for (; *first == '0' || *first == '.'; first++) count -= *first == '0';
  *digits = n;
  *fits = count <= 19;
  return p;
}
/* Reads all of s as digits / 10^places, as it is written: -12, or 2.50. 0 when it is no number,
   or when an Integer cannot hold its digits. */
static inline int vex_text_digits(const char *s, int64_t *digits, int64_t *places) {
  int negative = *s == '-', fits;
  uint64_t size;
  const char *end = vex_digits_read(s + negative, &size, places, &fits);
  if (!end || *end || !fits || size > (uint64_t)INT64_MAX + (uint64_t)negative) return 0;
  *digits = (int64_t)(negative ? 0 - size : size);
  return 1;
}
static Result_Integer_Error vex_String_to_integer(const char *a) {
  int64_t n, places;
  if (!vex_text_digits(a, &n, &places) || places) return vex_integer_error(VEX_KIND_ConversionError);
  return (Result_Integer_Error){ 1, n, { 0, 0, 0 } };
}
/* 10^0 to 10^22: a Float holds each of them exactly, and no higher power of ten. */
static const double vex_tens[23] = {
  1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20,
  1e21, 1e22
};
/* A Float from 2^-1022, without its sign, is exactly m / 2^shift: gives m, which has 53 bits. */
static inline uint64_t vex_float_parts(double x, int *shift) {
  uint64_t bits, first = (uint64_t)1 << 52;
  memcpy(&bits, &x, sizeof bits);
  *shift = 1075 - (int)(bits >> 52);
  return (bits & (first - 1)) | first;
}
/* The Float nearest to digits / 10^places, when a Float cannot hold digits: above 2^53, with
   places up to 22. Dividing Floats rounds twice, digits then the quotient x, so x is less than
   one step and a half away, a step being from a Float to the next one: the nearest is x, or the
   one before or after. Whole numbers tell which. x is m / 2^a and 10^places is ten / 2^b, and a
   step is 1 / 2^a, so the exact quotient is left / ten steps after x, where left is
   digits * 2^(a + b) - m * ten. These two have up to 106 bits, but left is between -2 * ten and
   2 * ten, so 64 bits that wrap around give it exactly. */
static double vex_float_divided(uint64_t digits, int places) {
  double x = (double)digits / vex_tens[places];
  int a, b;
  uint64_t m = vex_float_parts(x, &a), ten = vex_float_parts(vex_tens[places], &b), bits;
  int64_t left = (int64_t)((digits << (a + b)) - m * ten), odd = (int64_t)(m & 1);
  /* Before a power of two, steps are half as long. */
  if (left < 0 && m == (uint64_t)1 << 52) left *= 2;
  /* More than half a step away, or exactly half when x is the odd one. */
  int after = left * 2 + odd > (int64_t)ten, before = left * -2 + odd > (int64_t)ten;
  memcpy(&bits, &x, sizeof bits);
  bits += (uint64_t)(after - before);
  memcpy(&x, &bits, sizeof x);
  return x;
}
/* The Float nearest to digits * 10^e, the one strtod gives, or 0 when only strtod can tell, like
   on a machine that computes with more bits than a Float has. Up to 2^53, a Float holds both
   numbers exactly, so their product or quotient is rounded once. */
static inline int vex_float_nearest(uint64_t digits, int64_t e, double *out) {
  if (sizeof(double_t) != sizeof(double) || e < -22 || e > 22) return 0;
  if (digits <= (uint64_t)1 << 53) *out = e < 0 ? (double)digits / vex_tens[-e] : (double)digits * vex_tens[e];
  else if (e <= 0) *out = vex_float_divided(digits, (int)-e);
  else return 0;
  return 1;
}
/* Reads the number at s, like 12, -2.50 or 1e-7, and gives where it ends, or 0 when there is
   none. Always the Float strtod gives, about four times sooner for a usual number. */
static const char *vex_float_read(const char *s, double *out) {
  const char *p = s + (*s == '-'), *first = p;
  uint64_t digits = 0; /* right when there are 19 of them at most, the first zeros aside */
  int64_t e = 0;
  while (*p >= '0' && *p <= '9') digits = digits * 10 + (uint64_t)(*p++ - '0');
  if (p == first) return 0;
  int64_t count = p - first;
  if (*p == '.') {
    const char *fraction = ++p;
    while (*p >= '0' && *p <= '9') digits = digits * 10 + (uint64_t)(*p++ - '0');
    if (p == fraction) return 0;
    e = fraction - p;
    count -= e;
  }
  if (count > 19) for (; *first == '0' || *first == '.'; first++) count -= *first == '0';
  if (*p == 'e' || *p == 'E') {
    int down = *++p == '-', n = 0;
    if (*p == '-' || *p == '+') p++;
    const char *from = p;
    for (; *p >= '0' && *p <= '9'; p++) if (n < 1000) n = n * 10 + (*p - '0');
    if (p == from) return 0;
    e += down ? -n : n;
  }
  if (count > 19 || !vex_float_nearest(digits, e, out)) *out = strtod(s, 0);
  else if (*s == '-') *out = -*out;
  return p;
}
static Result_Float_Error vex_String_to_float(const char *a) {
  double x = NAN;
  if (vex_number_text(a)) vex_float_read(a, &x);
  Result_Float_Error r = vex_float_result(x);
  if (!r.ok) r.error.kind = VEX_KIND_ConversionError;
  return r;
}
/* An Integer holds -2^63 up to 2^63 - 1. */
static Result_Integer_Error vex_float_to_integer(double r) {
  if (!(r >= -9223372036854775808.0 && r < 9223372036854775808.0)) return vex_integer_error(VEX_KIND_OverflowError);
  return (Result_Integer_Error){ 1, (int64_t)r, { 0, 0, 0 } };
}
static Result_Integer_Error vex_Float_round(double a) { return vex_float_to_integer(round(a)); }
static Result_Integer_Error vex_Float_floor(double a) { return vex_float_to_integer(floor(a)); }
static Result_Integer_Error vex_Float_ceil(double a) { return vex_float_to_integer(ceil(a)); }
static int vex_Boolean_not(int a) { return !a; }
/* Functions, not && and ||: both sides are always evaluated, like any argument. */
static int vex_Boolean_and(int a, int b) { return a && b; }
static int vex_Boolean_or(int a, int b) { return a || b; }
