/* Floats read and written directly, compared with strtod and snprintf: the same number bit for
   bit, and the same text, whatever its shape. Usual numbers must need neither of the two. The
   runtime is the one vexc wrote for main.vex, in main.c. */
#include <float.h>
#include <stdio.h>
#include <stdlib.h>
static long strtod_calls, snprintf_calls;
#define strtod(text, end) (strtod_calls++, strtod(text, end))
#define snprintf(...) (snprintf_calls++, snprintf(__VA_ARGS__))
#define main vex_program_main
#include "main.c"
#undef main
#undef strtod
#undef snprintf

static uint64_t state = 88172645463325252u;
static uint64_t next(void) {
  state ^= state << 13;
  state ^= state >> 7;
  return state ^= state << 17;
}
/* A number from 0 to n - 1. */
static int upto(int n) { return (int)(next() % (uint64_t)n); }

static int same(double a, double b) { return memcmp(&a, &b, sizeof a) == 0; }
static int reads, wrong_reads;
/* The text of a number, read from JSON, and by to_float when it has no exponent. */
static void read_text(const char *text) {
  double expected = strtod(text, 0) + 0.0; /* -0.0 is 0.0 */
  reads++;
  /* In a block of its exact size, so AddressSanitizer sees any byte read after the end. */
  size_t n = strlen(text);
  char *exact = malloc(n + 1);
  memcpy(exact, text, n + 1);
  vex_JsonIn in = { .at = exact, .end = exact + n };
  double x = 0;
  int ok = vex_json_read_Float(&in, &x, 0);
  if (ok != !!isfinite(expected) || in.at != in.end || (ok && !same(x, expected))) {
    if (!wrong_reads++) printf("%s in JSON: %a, not %a\n", text, ok ? x : NAN, expected);
  }
  if (in.message.s) vex_free(in.message.s);
  if (!strpbrk(text, "eE")) {
    Result_Float_Error f = vex_String_to_float(exact);
    if (f.ok != !!isfinite(expected) || (f.ok && !same(f.value, expected))) {
      if (!wrong_reads++) printf("%s to_float: %a, not %a\n", text, f.ok ? f.value : NAN, expected);
    }
  }
  free(exact);
}
/* A number of any shape: up to 22 digits, more zeros in front or behind, a dot anywhere, an
   exponent. JSON has no 0 in front of other digits. */
static void any_text(char *to) {
  char digits[64];
  int n = 0, count = 1 + upto(22);
  if (!upto(3)) for (int zeros = upto(9); zeros; zeros--) digits[n++] = '0';
  while (count--) digits[n++] = (char)('0' + upto(10));
  if (!upto(3)) for (int zeros = upto(9); zeros; zeros--) digits[n++] = '0';
  int whole = digits[0] == '0' ? 1 : 1 + upto(n);
  to += sprintf(to, "%s%.*s", upto(2) ? "-" : "", whole, digits);
  if (whole < n) to += sprintf(to, ".%.*s", n - whole, digits + whole);
  static const char *const signs[] = { "", "-", "+" };
  if (upto(2)) sprintf(to, "%c%s%d", "eE"[upto(2)], signs[upto(3)], upto(upto(8) ? 30 : 400));
}

static int decimals, wrong_decimals;
static void decimal(int64_t digits, int scale) {
  vex_Decimal a = { digits, scale };
  const char *text = vex_Decimal_to_string(a);
  decimals++;
  if (!same(vex_Decimal_to_float(a), strtod(text, 0))) {
    if (!wrong_decimals++) printf("Decimal %s: %a\n", text, vex_Decimal_to_float(a));
  }
  vex_release_text(text);
}

/* digits / 10^places, read as a text and as a Decimal. */
static void quotient(uint64_t digits, int places) {
  char text[32];
  sprintf(text, "%llue-%d", (unsigned long long)digits, places);
  read_text(text);
  if (digits <= INT64_MAX && places <= 18) decimal((int64_t)digits, places);
}
/* More digits than a Float holds, where the nearest one is hardest to tell. */
static void long_digits(void) {
  for (int i = 0; i < 20000; i++) {
    /* Exactly half way between two Floats, an odd number of 54 bits over 2^k, then next to it:
       over 2^k is times 5^k over 10^k. */
    uint64_t odd = (uint64_t)1 << 53 | next() >> 11 | 1, five = 1;
    for (int k = 0; k <= 4; k++, five *= 5) for (int j = -1; j <= 1; j++) quotient(odd * five + (uint64_t)j, k);
    odd <<= upto(11);
    for (int j = -1; j <= 1; j++) quotient(odd + (uint64_t)j, 0);
  }
  /* Around the powers of two, where the Float before is twice as close as the one after. */
  uint64_t five = 1;
  for (int places = 0; places <= 22; places++, five *= 5) {
    for (uint64_t power = five; power < (uint64_t)1 << 63; power *= 2) {
      if (power <= (uint64_t)1 << 54) continue;
      for (int i = -80; i <= 80; i++) quotient(power + (uint64_t)((int64_t)(power >> 50) * i / 128), places);
    }
  }
}

static int writes, wrong_writes;
/* Float.to_string: 15 digits, whether they read back or not. */
static void to_text(double a) {
  char expected[48];
  snprintf(expected, sizeof expected, "%.15g", a);
  if (!strpbrk(expected, ".e")) strcat(expected, ".0");
  const char *text = vex_float_to_text(a);
  if (strcmp(text, expected) && !wrong_writes++) printf("%a to_string: %s, not %s\n", a, text, expected);
  vex_release_text(text);
}
static vex_JsonOut out;
static void write_float(double a) {
  if (!isfinite(a)) return;
  char expected[48];
  for (int digits = 15; digits <= 17; digits++) {
    snprintf(expected, sizeof expected, "%.*g", digits, a);
    if (strtod(expected, 0) == a) break;
  }
  if (!strpbrk(expected, ".e")) strcat(expected, ".0");
  out.n = 0;
  vex_json_write_Float(&out, a);
  writes++;
  to_text(a);
  if (strcmp(out.s, expected) && !wrong_writes++) printf("%a is written %s, not %s\n", a, out.s, expected);
}
static double from_bits(uint64_t bits) {
  double a;
  memcpy(&a, &bits, sizeof a);
  return a;
}
/* A Float and the ones just before and after it, with both signs. */
static void write_around(double a) {
  uint64_t bits;
  memcpy(&bits, &a, sizeof bits);
  for (int i = -3; i <= 3; i++) {
    write_float(from_bits(bits + (uint64_t)i));
    write_float(-from_bits(bits + (uint64_t)i));
  }
}

int main(void) {
  vex_leaks_start();
  static const char *const texts[] = {
    "0", "-0", "0.0", "-0.0", "-0.000", "0e5", "-0E-400", "1", "-1", "0.000123", "100000", "1.500000",
    /* 15 digits, 16, and the first whole numbers a Float cannot hold */
    "123456789012345", "999999999999999", "0.123456789012345", "1234567890123456", "9999999999999999", "0.1234567890123456",
    "999999999999999.9", "9007199254740991", "9007199254740992", "9007199254740993", "900719925474099.3", "9007199254740995",
    /* 19 digits, 20, and more than 64 bits hold */
    "9223372036854775807", "1844674407370955161", "18446744073709551615", "18446744073709551616", "18446744073709551617.5",
    "0.00000000000000000001", "1.0000000000000000000000",
    /* powers of ten, up to 10^22 and after */
    "1e3", "1E-7", "1e+07", "2.5e22", "1e22", "1e23", "1e-22", "1e-23", "9007199254740991e22", "9007199254740991e-22",
    "123.456e24", "123.456e25", "0.001e25", "0.001e26", "1e0000000000000000000005", "1e-00000000000000000000005",
    /* the least Floats, which have fewer bits, and the largest */
    "4.9e-324", "2.5e-324", "2.4e-324", "1e-400", "2.2250738585072014e-308", "2.2250738585072011e-308", "1.7976931348623157e308",
    "1.7976931348623158e308", "1.7976931348623159e308", "1e309", "-1e999", "1e99999999999999999999", "1e-99999999999999999999",
    "1e4294967296", "1e-18446744073709551615",
  };
  for (size_t i = 0; i < sizeof texts / sizeof *texts; i++) read_text(texts[i]);
  char text[128];
  for (int i = 0; i < 200000; i++) {
    any_text(text);
    read_text(text);
  }
  for (int i = 0; i < 50000; i++) {
    /* What to_json writes, then halfway between two Floats, and next to it. */
    double a = from_bits(next());
    if (isfinite(a)) {
      sprintf(text, "%.*g", 15 + upto(3), a);
      read_text(text);
    }
    int n = sprintf(text, "%llu", (unsigned long long)((((uint64_t)1 << 53) + (next() >> 12)) * 2 + 1));
    read_text(text);
    sprintf(text + n, ".%s1", upto(2) ? "" : "00000000");
    read_text(text);
  }
  long_digits();
  printf("%d numbers read, %d wrong\n", reads, wrong_reads);

  for (int scale = 0; scale <= 18; scale++) {
    decimal(0, scale), decimal(INT64_MAX, scale), decimal(INT64_MIN, scale);
    for (int i = -2; i <= 2; i++) decimal(((int64_t)1 << 53) + i, scale), decimal(-((int64_t)1 << 53) + i, scale);
    for (int i = 0; i < 3000; i++) {
      int64_t digits = (int64_t)next();
      decimal(digits >> upto(64), scale);
    }
  }
  printf("%d Decimals to Floats, %d wrong\n", decimals, wrong_decimals);

  /* The powers of ten, where the number of digits changes, and those where a Float gets an
     exponent: below 0.0001, and from 10^15. */
  write_float(0.0), write_float(-0.0), write_float(DBL_MAX), write_float(DBL_MIN), write_float(from_bits(1));
  for (int e = -30; e <= 30; e++) {
    sprintf(text, "1e%d", e);
    write_around(strtod(text, 0));
    sprintf(text, "9.99999999999995e%d", e);
    write_around(strtod(text, 0));
  }
  for (int i = 0; i < 100000; i++) {
    /* 15 digits then a half, or nearly: which way it is rounded depends on its last bits. */
    double half = (double)(100000000000000 + next() % 900000000000000) + 0.5;
    if (i % 10 == 0) write_around(half / vex_tens[upto(19)]);
    /* From 1 to 17 digits, then any Float. */
    uint64_t digits = next() % 100000000000000000u;
    for (int n = upto(17); n; n--) digits /= 10;
    write_float((double)digits / vex_tens[upto(23)] * (upto(2) ? 1 : -1));
    write_float(from_bits(next()));
  }
  /* 15 to 17 digits then exactly a half: a number over 2^k has k digits after the dot, the last
     one a 5. The even one of the two texts is written. */
  for (int k = 1; k <= 20; k++) for (int digits = 16; digits <= 18; digits++) {
    if (digits < k) continue;
    double end = vex_tens[digits - k] * (double)(1 << k);
    for (int i = 0; i < 2000; i++) {
      double odd = (double)((next() >> 11 | 1) % (uint64_t)end | 1);
      if (odd < 9007199254740992.0) write_float(odd / (double)(1 << k));
    }
  }
  printf("%d Floats written, %d wrong\n", writes, wrong_writes);

  /* Prices, places on a map, shares: read, written and read again. */
  strtod_calls = snprintf_calls = 0;
  for (int i = 0; i < 100000; i++) {
    int kind = upto(3);
    if (kind == 0) sprintf(text, "%d.%02d", upto(100000), upto(100));
    if (kind == 1) sprintf(text, "-%d.%06d", upto(180), upto(1000000));
    if (kind == 2) sprintf(text, "%.15g", (double)(1000 + upto(1000000)) / 1000001);
    read_text(text);
    double x = strtod(text, 0);
    out.n = 0;
    vex_json_write_Float(&out, x);
    read_text(out.s);
    vex_release_text(vex_float_to_text(x));
    vex_Decimal price = { upto(1000000), 2 };
    wrong_decimals += !same(vex_Decimal_to_float(price), (double)price.digits / 100);
  }
  printf("100000 usual numbers: strtod called %ld times, snprintf %ld\n", strtod_calls, snprintf_calls);
  /* What a calculation gives has 16 or 17 digits most often: 0.1 and 0.2 give
     0.30000000000000004, which to_string writes 0.3, and 1 / 4001 starts with zeros. */
  strtod_calls = snprintf_calls = 0;
  for (int i = 0; i < 100000; i++) {
    double x = upto(2) ? upto(100000) / 100.0 + 0.1 + 0.2 : (1 + upto(1000)) / (double)(1 + upto(10000));
    vex_release_text(vex_float_to_text(x));
    out.n = 0;
    vex_json_write_Float(&out, x);
    read_text(out.s);
    vex_Decimal share = { (int64_t)(next() >> 1), 1 + upto(18) };
    vex_Decimal_to_float(share);
  }
  printf("100000 results of calculations: strtod called %ld times, snprintf %ld\n", strtod_calls, snprintf_calls);
  printf("%d wrong\n", wrong_reads + wrong_decimals + wrong_writes);
  vex_free(out.s);
  return 0;
}
