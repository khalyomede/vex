/* Decimal: plus, minus, multiplied_by, and which of two is larger. Always exact.
   Needs: decimals.c. */
#include "random.c"

static Result_Decimal_Error vex_Decimal_plus(vex_Decimal a, vex_Decimal b) {
  int s = a.scale > b.scale ? a.scale : b.scale;
  int64_t x, y, r;
  if (!vex_decimal_rescale(a, s, &x) || !vex_decimal_rescale(b, s, &y) || __builtin_add_overflow(x, y, &r))
    return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(r, s);
}
static Result_Decimal_Error vex_Decimal_minus(vex_Decimal a, vex_Decimal b) {
  int s = a.scale > b.scale ? a.scale : b.scale;
  int64_t x, y, r;
  if (!vex_decimal_rescale(a, s, &x) || !vex_decimal_rescale(b, s, &y) || __builtin_sub_overflow(x, y, &r))
    return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(r, s);
}
/* Every digit is kept: 2.50 times 1.2 is 3.000. */
static Result_Decimal_Error vex_Decimal_multiplied_by(vex_Decimal a, vex_Decimal b) {
  int64_t r;
  if (a.scale + b.scale > 18 || __builtin_mul_overflow(a.digits, b.digits, &r))
    return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(r, a.scale + b.scale);
}
/* Whole parts first, then the parts after the dot, which always fit side by side. */
static int vex_decimal_compare(vex_Decimal a, vex_Decimal b) {
  int64_t ia = a.digits / vex_pow10[a.scale], ib = b.digits / vex_pow10[b.scale];
  if (ia != ib) return ia < ib ? -1 : 1;
  int s = a.scale > b.scale ? a.scale : b.scale;
  int64_t fa = (a.digits % vex_pow10[a.scale]) * vex_pow10[s - a.scale];
  int64_t fb = (b.digits % vex_pow10[b.scale]) * vex_pow10[s - b.scale];
  return (fa > fb) - (fa < fb);
}
static int vex_Decimal_equals(vex_Decimal a, vex_Decimal b) { return vex_decimal_compare(a, b) == 0; }
/* The same for those that two secrets hold: both parts are always compared. */
static int vex_same_decimals(vex_Decimal a, vex_Decimal b) {
  int s = a.scale > b.scale ? a.scale : b.scale;
  int64_t fa = (a.digits % vex_pow10[a.scale]) * vex_pow10[s - a.scale];
  int64_t fb = (b.digits % vex_pow10[b.scale]) * vex_pow10[s - b.scale];
  return (a.digits / vex_pow10[a.scale] == b.digits / vex_pow10[b.scale]) & (fa == fb);
}
