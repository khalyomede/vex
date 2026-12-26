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
static Result_Float_Error vex_String_to_float(const char *a) {
  Result_Float_Error r = vex_float_result(vex_number_text(a, 1) ? strtod(a, 0) : NAN);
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
