/* Random.
   Needs: decimals.c, numbers.c, memory.c. */
#include "decimals.c"

/* Random: bytes from the system's secure source, which has no seed to guess. */
static void vex_random_fill(void *p, size_t n) {
  char *b = p;
  while (n) {
    size_t k = n > 256 ? 256 : n;
    if (getentropy(b, k) != 0) {
      fputs("The system gave no random bytes.\n", stderr);
      exit(70);
    }
    b += k;
    n -= k;
  }
}
/* Asking the system costs far more than a number, so 32 are asked at once, the most it
   gives in one call. Each is used once, then erased. */
static uint64_t vex_random_u64(void) {
  static uint64_t ready[32];
  static int left = 0;
  if (left == 0) {
    vex_random_fill(ready, sizeof ready);
    left = 32;
  }
  uint64_t r = ready[--left];
  ready[left] = 0;
  return r;
}
/* A number from 0 to n - 1, each as likely: the few draws that would favour the small
   numbers are drawn again. */
static uint64_t vex_random_below(uint64_t n) {
  uint64_t least = -n % n, r;
  do r = vex_random_u64(); while (r < least);
  return r % n;
}
/* From minimum to maximum, both included. The whole range of Integer has 2^64 values. */
static uint64_t vex_random_between(int64_t minimum, int64_t maximum) {
  uint64_t span = (uint64_t)maximum - (uint64_t)minimum + 1;
  return (uint64_t)minimum + (span == 0 ? vex_random_u64() : vex_random_below(span));
}
static Result_Integer_Error vex_random_integer(int64_t minimum, int64_t maximum) {
  if (minimum > maximum) return vex_integer_error(VEX_KIND_EmptyRangeError);
  return (Result_Integer_Error){ 1, (int64_t)vex_random_between(minimum, maximum), { 0, 0, 0 } };
}
/* `length` bytes from the system's secure source. */
static Result_Bytes_Error vex_random_bytes(int64_t length) {
  if (length < 0) return (Result_Bytes_Error){ 0, { 0, 0 }, (VexError){ VEX_KIND_NegativeLengthError, 0, 0 } };
  unsigned char *items = vex_alloc((size_t)length);
  vex_random_fill(items, (size_t)length);
  return (Result_Bytes_Error){ 1, { length, items }, (VexError){ 0, 0, 0 } };
}
/* A value with `scale` digits after the dot, from minimum to maximum, both included:
   the bounds are never rounded, so the value always lies between them. In 128 bits,
   the bounds at that scale cannot overflow; only the value can fail to fit a Decimal. */
static __int128 vex_random_bound(vex_Decimal a, int scale, int up) {
  if (scale >= a.scale) return (__int128)a.digits * vex_pow10[scale - a.scale];
  int64_t q = vex_pow10[a.scale - scale], d = a.digits / q, r = a.digits % q;
  if (r != 0 && up && a.digits > 0) d++;
  if (r != 0 && !up && a.digits < 0) d--;
  return d;
}
static Result_Decimal_Error vex_random_decimal(vex_Decimal minimum, vex_Decimal maximum, int64_t scale) {
  if (scale < 0 || scale > 18) return vex_decimal_error(VEX_KIND_OverflowError);
  __int128 low = vex_random_bound(minimum, (int)scale, 1), high = vex_random_bound(maximum, (int)scale, 0);
  if (low > high) return vex_decimal_error(VEX_KIND_EmptyRangeError);
  if (low < INT64_MIN || high > INT64_MAX) return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok((int64_t)vex_random_between((int64_t)low, (int64_t)high), (int)scale);
}
