/* From one simple type to another: a text read as a number, a Float as an Integer. Then what
   Booleans do.
   Needs: numbers.c. */
#include "quantities.c"

static int vex_Symbol_equals(const char *a, const char *b) { return strcmp(a, b) == 0; }
static double vex_Integer_to_float(int64_t a) { return (double)a; }
/* A number written the way Vex writes one: -12, or 2.5 when decimals are allowed. */
static int vex_number_text(const char *s, int decimals) {
  const char *p = s + (*s == '-');
  const char *q = p;
  while (*q >= '0' && *q <= '9') q++;
  if (q == p) return 0;
  if (*q == '\0') return 1;
  if (!decimals || *q != '.') return 0;
  const char *r = ++q;
  while (*r >= '0' && *r <= '9') r++;
  return r > q && *r == '\0';
}
static Result_Integer_Error vex_String_to_integer(const char *a) {
  if (!vex_number_text(a, 0)) return vex_integer_error(VEX_KIND_ConversionError);
  errno = 0;
  long long n = strtoll(a, 0, 10);
  if (errno == ERANGE) return vex_integer_error(VEX_KIND_ConversionError);
  return (Result_Integer_Error){ 1, (int64_t)n, { 0, 0, 0 } };
}
/* 10^0 to 10^22: a Float holds each of them exactly, and no higher power of ten. */
static const double vex_tens[23] = {
  1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20,
  1e21, 1e22
};
/* The Float nearest to digits * 10^e, when one operation gives it: a Float holds both numbers
   exactly, so their product or quotient is rounded once, as strtod does. If not, 0, like on a
   machine that computes with more bits than a Float has, which would round twice. */
static inline int vex_float_exact(uint64_t digits, int e, double *out) {
  if (sizeof(double_t) != sizeof(double) || digits > (uint64_t)1 << 53 || e < -22 || e > 22) return 0;
  *out = e < 0 ? (double)digits / vex_tens[-e] : (double)digits * vex_tens[e];
  return 1;
}
/* Reads the number at s, like 12, -2.50 or 1e-7, and gives where it ends, or 0 when there is
   none. Always the Float strtod gives, about four times sooner for a usual number. */
static const char *vex_float_read(const char *s, double *out) {
  const char *p = s + (*s == '-'), *first = p;
  uint64_t digits = 0;
  int64_t e = 0;
  while (*p >= '0' && *p <= '9') digits = digits * 10 + (uint64_t)(*p++ - '0');
  if (p == first) return 0;
  if (*p == '.') {
    const char *fraction = ++p;
    while (*p >= '0' && *p <= '9') digits = digits * 10 + (uint64_t)(*p++ - '0');
    if (p == fraction) return 0;
    e = fraction - p;
    first++;
  }
  int fits = p - first <= 19; /* 64 bits hold any 19 digits */
  if (*p == 'e' || *p == 'E') {
    int down = *++p == '-', n = 0;
    if (*p == '-' || *p == '+') p++;
    const char *from = p;
    for (; *p >= '0' && *p <= '9'; p++) if (n < 1000) n = n * 10 + (*p - '0');
    if (p == from) return 0;
    e += down ? -n : n;
  }
  if (!fits || !vex_float_exact(digits, (int)e, out)) *out = strtod(s, 0);
  else if (*s == '-') *out = -*out;
  return p;
}
static Result_Float_Error vex_String_to_float(const char *a) {
  double x = NAN;
  if (vex_number_text(a, 1)) vex_float_read(a, &x);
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
