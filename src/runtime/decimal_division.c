/* Decimal: what rounds, then its text and its Float.
   Needs: decimals.c, decimal_sums.c, conversions.c, numbers.c, texts.c, number_texts.c, memory.c. */
#include "maps.c"

static int vex_Decimal_is_less_than(vex_Decimal a, vex_Decimal b) { return vex_decimal_compare(a, b) < 0; }
static int vex_Decimal_is_greater_than(vex_Decimal a, vex_Decimal b) { return vex_decimal_compare(a, b) > 0; }
static int vex_Decimal_is_between(vex_Decimal a, vex_Decimal minimum, vex_Decimal maximum) {
  return vex_decimal_compare(a, minimum) >= 0 && vex_decimal_compare(a, maximum) <= 0;
}
/* What a division leaves after the kept digits, compared with half of the last one. */
enum { VEX_EXACT, VEX_BELOW_HALF, VEX_HALF, VEX_ABOVE_HALF };
/* The magnitude of ua / ub * 10^e, cut to a whole number, and what it leaves; 0 when it
   cannot fit. Each digit is found by adding the remainder ten times, so nothing
   overflows. */
static int vex_magnitude_divide(uint64_t ua, uint64_t ub, int e, uint64_t *q, int *rest) {
  if (e >= 0) {
    uint64_t t = ua / ub, r = ua % ub;
    for (int i = 0; i < e; i++) {
      if (t > 922337203685477580ULL) return 0;
      uint64_t r10 = 0, digit = 0;
      for (int j = 0; j < 10; j++) {
        r10 += r;
        if (r10 >= ub) { r10 -= ub; digit++; }
      }
      t = t * 10 + digit;
      r = r10;
    }
    *q = t;
    *rest = r == 0 ? VEX_EXACT : r < ub - r ? VEX_BELOW_HALF : r == ub - r ? VEX_HALF : VEX_ABOVE_HALF;
  } else {
    uint64_t p = (uint64_t)vex_pow10[-e], t = ua / ub, r = ua % ub, m = t % p, half = p / 2;
    *q = t / p;
    *rest = m == 0 && r == 0 ? VEX_EXACT
          : m < half ? VEX_BELOW_HALF
          : m == half ? (r == 0 ? VEX_HALF : VEX_ABOVE_HALF)
          : VEX_ABOVE_HALF;
  }
  return 1;
}
/* Rounds the magnitude q by the tag of a Rounding: HalfEven, HalfUp, Up, Down, Ceiling,
   Floor, from 1. */
static int vex_decimal_rounded(int rounding, int negative, uint64_t q, int rest, int64_t *out) {
  int up = 0;
  if (rest != VEX_EXACT) switch (rounding) {
    case 1: up = rest == VEX_ABOVE_HALF || (rest == VEX_HALF && (q & 1)); break;
    case 2: up = rest != VEX_BELOW_HALF; break;
    case 3: up = 1; break;
    case 4: up = 0; break;
    case 5: up = !negative; break;
    default: up = negative;
  }
  q += up;
  if (negative) {
    if (q > 9223372036854775808ULL) return 0;
    *out = q == 9223372036854775808ULL ? INT64_MIN : -(int64_t)q;
  } else {
    if (q > 9223372036854775807ULL) return 0;
    *out = (int64_t)q;
  }
  return 1;
}
static Result_Decimal_Error vex_decimal_divide(vex_Decimal a, vex_Decimal b, int64_t scale, int rounding) {
  if (b.digits == 0) return vex_decimal_error(VEX_KIND_DivisionByZeroError);
  if (scale < 0 || scale > 18) return vex_decimal_error(VEX_KIND_OverflowError);
  uint64_t q;
  int rest;
  int64_t d;
  if (!vex_magnitude_divide(vex_magnitude(a.digits), vex_magnitude(b.digits), (int)scale + b.scale - a.scale, &q, &rest)
      || !vex_decimal_rounded(rounding, (a.digits < 0) != (b.digits < 0), q, rest, &d))
    return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(d, (int)scale);
}
static Result_Decimal_Error vex_Decimal_divided_by(vex_Decimal a, vex_Decimal b, int64_t scale, vex_E_Rounding rounding) {
  return vex_decimal_divide(a, b, scale, rounding.tag);
}
static Result_Decimal_Error vex_Decimal_round(vex_Decimal a, int64_t scale, vex_E_Rounding rounding) {
  return vex_decimal_divide(a, (vex_Decimal){ 1, 0 }, scale, rounding.tag);
}
/* Written with its scale: 2.50 reads "2.50", and 0.05 keeps its 0. Never inlined: with its
   digits on the stack of a function of the program, clang no longer jumps to the one that
   function ends with calling, and calls a million deep fill the stack. */
__attribute__((noinline)) static const char *vex_Decimal_to_string(vex_Decimal a) {
  char digits[21], *end = digits + sizeof digits, *from = vex_decimal_digits(end, a);
  return vex_string_part(from, (size_t)(end - from));
}
static double vex_Decimal_to_float(vex_Decimal a) {
  double f;
  if (vex_float_nearest(vex_magnitude(a.digits), -a.scale, &f)) return a.digits < 0 ? -f : f;
  const char *s = vex_Decimal_to_string(a);
  f = strtod(s, 0);
  vex_release_text(s);
  return f;
}
static vex_Decimal vex_Integer_to_decimal(int64_t a) { return (vex_Decimal){ a, 0 }; }
/* Read as written: "2.50" keeps its scale, 2. */
static Result_Decimal_Error vex_String_to_decimal(const char *a) {
  int64_t digits, scale;
  if (!vex_text_digits(a, &digits, &scale) || scale > 18) return vex_decimal_error(VEX_KIND_ConversionError);
  return vex_decimal_ok(digits, (int)scale);
}
/* What vex_float_fifteen gives, from the text of snprintf, for any Float: 1.23400000000000e-07. */
static int vex_float_fifteen_text(double size, uint64_t *digits) {
  char text[32], *p = text;
  snprintf(text, sizeof text, "%.14e", size);
  *digits = 0;
  for (; *p != 'e'; p++) if (*p != '.') *digits = *digits * 10 + (uint64_t)(*p - '0');
  return 14 - atoi(p + 1);
}
/* A Float is read with the 15 digits Float.to_string writes, so 0.1 is 0.1 and not its
   binary 0.1000000000000000055, then rounded to the scale. */
static Result_Decimal_Error vex_Float_to_decimal(double f, int64_t scale, vex_E_Rounding rounding) {
  if (scale < 0 || scale > 18) return vex_decimal_error(VEX_KIND_OverflowError);
  double size = fabs(f);
  uint64_t digits = 0, q = 0;
  int64_t r;
  int places = vex_float_fifteen(size, 1e-8, &digits), rest = VEX_BELOW_HALF;
  /* Next to 0 at this scale, whatever its digits are: too many places to keep one of them. */
  if (places < 0) places = size * vex_tens[scale] < 0.25 ? 40 : vex_float_fifteen_text(size, &digits);
  int e = (int)scale - places;
  if (e >= 0) {
    if (e > 18 || __builtin_mul_overflow(digits, vex_pow10[e], &q)) return vex_decimal_error(VEX_KIND_OverflowError);
    rest = VEX_EXACT;
  } else if (e >= -18) vex_magnitude_divide(digits, 1, e, &q, &rest);
  if (!vex_decimal_rounded(rounding.tag, f < 0, q, rest, &r)) return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(r, (int)scale);
}
