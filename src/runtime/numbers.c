/* Integer and Float: arithmetic, which fails rather than overflows, and comparisons.
   Needs: values.h alone. */
#include "output.c"


static Result_Integer_Error vex_integer_error(int kind) {
  return (Result_Integer_Error){ 0, 0, (VexError){ kind, 0, 0 } };
}
/* Only for src/library, on places and lengths in bytes: they are never too large. */
static int64_t vex_Integer_increased(int64_t a, int64_t by) { return (int64_t)((uint64_t)a + (uint64_t)by); }
static int64_t vex_Integer_decreased(int64_t a, int64_t by) { return (int64_t)((uint64_t)a - (uint64_t)by); }
static Result_Integer_Error vex_Integer_plus(int64_t a, int64_t b) {
  Result_Integer_Error r = { 1, 0, { 0, 0, 0 } };
  if (__builtin_add_overflow(a, b, &r.value)) return vex_integer_error(VEX_KIND_OverflowError);
  return r;
}
static Result_Integer_Error vex_Integer_minus(int64_t a, int64_t b) {
  Result_Integer_Error r = { 1, 0, { 0, 0, 0 } };
  if (__builtin_sub_overflow(a, b, &r.value)) return vex_integer_error(VEX_KIND_OverflowError);
  return r;
}
static Result_Integer_Error vex_Integer_multiplied_by(int64_t a, int64_t b) {
  Result_Integer_Error r = { 1, 0, { 0, 0, 0 } };
  if (__builtin_mul_overflow(a, b, &r.value)) return vex_integer_error(VEX_KIND_OverflowError);
  return r;
}
static Result_Integer_Error vex_Integer_divided_by(int64_t a, int64_t b) {
  if (b == 0) return vex_integer_error(VEX_KIND_DivisionByZeroError);
  if (a == INT64_MIN && b == -1) return vex_integer_error(VEX_KIND_OverflowError);
  return (Result_Integer_Error){ 1, a / b, { 0, 0, 0 } };
}
static Result_Integer_Error vex_Integer_remainder(int64_t a, int64_t b) {
  if (b == 0) return vex_integer_error(VEX_KIND_DivisionByZeroError);
  /* INT64_MIN % -1 is undefined in C, and always 0. */
  if (b == -1) return (Result_Integer_Error){ 1, 0, { 0, 0, 0 } };
  return (Result_Integer_Error){ 1, a % b, { 0, 0, 0 } };
}

/* An Integer without its sign: the lowest one fits too. */
static uint64_t vex_magnitude(int64_t a) { return a < 0 ? 0 - (uint64_t)a : (uint64_t)a; }

/* A Float is always finite, and -0.0 is 0.0. */
static Result_Float_Error vex_float_result(double x) {
  if (!isfinite(x)) return (Result_Float_Error){ 0, 0.0, (VexError){ VEX_KIND_OverflowError, 0, 0 } };
  return (Result_Float_Error){ 1, x == 0.0 ? 0.0 : x, { 0, 0, 0 } };
}
static Result_Float_Error vex_Float_plus(double a, double b) { return vex_float_result(a + b); }
static Result_Float_Error vex_Float_minus(double a, double b) { return vex_float_result(a - b); }
static Result_Float_Error vex_Float_multiplied_by(double a, double b) { return vex_float_result(a * b); }
static Result_Float_Error vex_Float_divided_by(double a, double b) {
  if (b == 0.0) return (Result_Float_Error){ 0, 0.0, (VexError){ VEX_KIND_DivisionByZeroError, 0, 0 } };
  return vex_float_result(a / b);
}

static int vex_Integer_equals(int64_t a, int64_t b) { return a == b; }
static int vex_Integer_is_less_than(int64_t a, int64_t b) { return a < b; }
static int vex_Integer_is_greater_than(int64_t a, int64_t b) { return a > b; }
static int vex_Integer_is_between(int64_t a, int64_t minimum, int64_t maximum) {
  return a >= minimum && a <= maximum;
}
static int vex_Float_equals(double a, double b) { return a == b; }
static int vex_Float_is_less_than(double a, double b) { return a < b; }
static int vex_Float_is_greater_than(double a, double b) { return a > b; }
static int vex_Float_is_between(double a, double minimum, double maximum) {
  return a >= minimum && a <= maximum;
}
