/* What a Decimal is, and the results of its functions. The rest is in decimal_sums.c and
   decimal_division.c.
   Needs: values.h alone. */
#include "conversions.c"


/* A Decimal is digits / 10^scale, with 64-bit digits and a scale from 0 to 18. The
   compiler runs the same steps when it checks a constructor at compile time. */
static const int64_t vex_pow10[19] = {
  1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000, 10000000000,
  100000000000, 1000000000000, 10000000000000, 100000000000000, 1000000000000000,
  10000000000000000, 100000000000000000, 1000000000000000000
};
static Result_Decimal_Error vex_decimal_ok(int64_t digits, int scale) {
  return (Result_Decimal_Error){ 1, (vex_Decimal){ digits, scale }, { 0, 0, 0 } };
}
static Result_Decimal_Error vex_decimal_error(int kind) {
  return (Result_Decimal_Error){ 0, (vex_Decimal){ 0, 0 }, (VexError){ kind, 0, 0 } };
}
static int vex_decimal_rescale(vex_Decimal a, int scale, int64_t *out) {
  return !__builtin_mul_overflow(a.digits, vex_pow10[scale - a.scale], out);
}

