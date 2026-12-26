/* Decimals written, read and made from Floats directly, compared with snprintf and strtoll:
   the same text, the same digits and scale, and the same error. Integers read from a text too.
   Usual numbers must need neither of the two. The runtime is the one vexc wrote for main.vex,
   in main.c. */
#include <float.h>
#include <stdio.h>
#include <stdlib.h>
static long strtoll_calls, snprintf_calls;
#define strtoll(text, end, base) (strtoll_calls++, strtoll(text, end, base))
#define snprintf(...) (snprintf_calls++, snprintf(__VA_ARGS__))
#define main vex_program_main
#include "main.c"
#undef main
#undef strtoll
#undef snprintf

static uint64_t state = 88172645463325252u;
static uint64_t next(void) {
  state ^= state << 13;
  state ^= state >> 7;
  return state ^= state << 17;
}
/* A number from 0 to n - 1. */
static int upto(int n) { return (int)(next() % (uint64_t)n); }

static int written, wrong_written;
static vex_JsonOut out;
/* The digits of snprintf, zeros in front until one is before the dot, then the dot. */
static void write_decimal(int64_t digits, int scale) {
  char expected[48];
  int sign = digits < 0, n = snprintf(expected, sizeof expected, "%s%0*llu", sign ? "-" : "", scale + 1, (unsigned long long)vex_magnitude(digits));
  if (scale) {
    memmove(expected + n - scale + 1, expected + n - scale, (size_t)scale + 1);
    expected[n - scale] = '.';
  }
  const char *text = vex_Decimal_to_string((vex_Decimal){ digits, scale });
  out.n = 0;
  vex_json_write_Decimal(&out, (vex_Decimal){ digits, scale });
  written++;
  if ((strcmp(text, expected) || strcmp(out.s, expected)) && !wrong_written++) printf("written %s, and %s in JSON, not %s\n", text, out.s, expected);
  vex_release_text(text);
}
/* Digits of any length, some of which end with zeros. */
static int64_t any_digits(void) {
  int64_t digits = (int64_t)next() >> upto(64);
  return upto(4) ? digits : digits / 1000000 * 1000000;
}

static int texts, wrong_texts;
/* The number in text, or 0 when it is none, or does not fit. An exponent moves the dot, only in
   JSON, where no other digit follows a first 0. */
static int expected_number(const char *text, int json, int dot, vex_Decimal *a) {
  char digits[512];
  const char *p = text;
  int n = 0;
  long scale = 0;
  if (*p == '-') digits[n++] = *p++;
  const char *first = p;
  while (*p >= '0' && *p <= '9') digits[n++] = *p++;
  if (p == first || (json && *first == '0' && p > first + 1)) return 0;
  if (dot && *p == '.') {
    first = ++p;
    while (*p >= '0' && *p <= '9') digits[n++] = *p++;
    if (p == first) return 0;
    scale = p - first;
  }
  if (json && (*p == 'e' || *p == 'E')) {
    p++;
    first = *p == '-' || *p == '+' ? p + 1 : p;
    long e = strtol(p, 0, 10);
    for (p = first; *p >= '0' && *p <= '9';) p++;
    if (p == first) return 0;
    scale = e < -100000 ? 100000 : e > 100000 ? -100000 : scale - e;
  }
  digits[n] = '\0';
  int zero = strspn(digits, "-0") == (size_t)n;
  for (; scale < 0 && !zero && n < 400; scale++) digits[n++] = '0';
  digits[n] = '\0';
  if (zero && scale < 0) scale = 0;
  errno = 0;
  *a = (vex_Decimal){ (int64_t)strtoll(digits, 0, 10), (int)scale };
  return *p == '\0' && errno != ERANGE && scale >= 0 && scale <= 18;
}
static int same(int ok, vex_Decimal a, int expected_ok, vex_Decimal expected) {
  return ok == expected_ok && (!ok || (a.digits == expected.digits && a.scale == expected.scale));
}
static void read_text(const char *text) {
  /* In a block of its exact size, so AddressSanitizer sees any byte read after the end. */
  size_t n = strlen(text);
  char *exact = malloc(n + 1), list[600];
  memcpy(exact, text, n + 1);
  vex_Decimal expected = { 0, 0 };
  int ok = expected_number(text, 0, 1, &expected);
  Result_Decimal_Error decimal = vex_String_to_decimal(exact);
  texts++;
  if (!same(decimal.ok, decimal.value, ok, expected) || (!ok && decimal.error.kind != VEX_KIND_ConversionError)) {
    if (!wrong_texts++) printf("%s to_decimal: %d %lld, scale %d\n", text, decimal.ok, (long long)decimal.value.digits, decimal.value.scale);
  }
  ok = expected_number(text, 0, 0, &expected);
  Result_Integer_Error integer = vex_String_to_integer(exact);
  if (integer.ok != ok || (ok && integer.value != expected.digits) || (!ok && integer.error.kind != VEX_KIND_ConversionError)) {
    if (!wrong_texts++) printf("%s to_integer: %d %lld\n", text, integer.ok, (long long)integer.value);
  }
  free(exact);
  /* In a list, these are several values, or none. */
  if (strpbrk(text, " ,]\"") || !*text) return;
  ok = expected_number(text, 1, 1, &expected);
  sprintf(list, "[%s]", text);
  vex_List_Decimal values = { 0 };
  VexError error = { 0 };
  int read_ok = vex_json_parse(list, &values, &vex_json_of_List_Decimal, &error);
  vex_Decimal value = read_ok ? *(vex_Decimal *)values.items : (vex_Decimal){ 0, 0 };
  if (!same(read_ok, value, ok, expected) && !wrong_texts++) printf("%s in JSON: %d %lld, scale %d\n", list, read_ok, (long long)value.digits, value.scale);
  if (read_ok) vex_release_List_Decimal(values);
  else vex_release_Error(error);
}
/* digits, with zeros in front of them, and a dot before the last places of them. */
static void text_of(char *to, int negative, int zeros, const char *digits, int places) {
  int n = (int)strlen(digits);
  if (zeros + n <= places) zeros = places + 1 - n;
  to += sprintf(to, "%s%0*d", negative ? "-" : "", zeros, 0);
  if (!zeros) to--;
  to += sprintf(to, "%s", digits);
  if (!places) return;
  memmove(to - places + 1, to - places, (size_t)places + 1);
  to[-places] = '.';
}

static int converted, wrong_converted;
/* The 15 digits of snprintf, then the scale: digits * 10^e, with what is left compared with half
   of the last digit kept. */
static void convert(double f, int64_t scale, int rounding) {
  Result_Decimal_Error r = vex_Float_to_decimal(f, scale, (vex_E_Rounding){ rounding });
  int ok = scale >= 0 && scale <= 18;
  __int128 value = 0;
  if (ok) {
    char text[48];
    snprintf(text, sizeof text, "%.14e", fabs(f));
    unsigned __int128 digits = 0, rest = 0, tens = 1;
    char *p = text;
    for (; *p != 'e'; p++) if (*p != '.') digits = digits * 10 + (unsigned)(*p - '0');
    int e = atoi(p + 1) - 14 + (int)scale;
    if (e > 20) e = 20;
    for (; e > 0 && digits; e--) digits *= 10;
    /* 10^-20 of 15 digits is next to 0, as any smaller number is. */
    for (e = e < -20 ? -20 : e; e < 0; e++) tens *= 10;
    rest = digits % tens;
    digits /= tens;
    int up = 0;
    switch (rounding) {
      case 1: up = rest * 2 > tens || (rest * 2 == tens && digits % 2); break;
      case 2: up = rest * 2 >= tens; break;
      case 3: up = rest > 0; break;
      case 5: up = rest > 0 && f > 0; break;
      case 6: up = rest > 0 && f < 0; break;
    }
    value = (__int128)(digits + (unsigned)up) * (f < 0 ? -1 : 1);
    ok = value >= INT64_MIN && value <= INT64_MAX;
  }
  converted++;
  if (r.ok != ok || (ok && (r.value.digits != (int64_t)value || r.value.scale != scale)) || (!ok && r.error.kind != VEX_KIND_OverflowError)) {
    if (!wrong_converted++) printf("%.17g to_decimal, scale %lld, rounding %d: %d %lld, not %d %lld\n", f, (long long)scale, rounding, r.ok, (long long)r.value.digits, ok, (long long)value);
  }
}
/* A Float and the ones next to it, with both signs, rounded in every way. */
static void convert_around(double f, int scale) {
  uint64_t bits;
  memcpy(&bits, &f, sizeof bits);
  for (int i = -3; i <= 3; i++) for (int rounding = 1; rounding <= 6; rounding++) {
    uint64_t near = bits + (uint64_t)i;
    memcpy(&f, &near, sizeof f);
    if (!isfinite(f)) continue;
    convert(f, scale, rounding);
    convert(-f, scale, rounding);
  }
}

int main(void) {
  vex_leaks_start();
  char text[600];
  static const char *const limits[] = {
    "0", "5", "9223372036854775807", "9223372036854775808", "9223372036854775809", "922337203685477580", "922337203685477581",
    /* 19 digits, 20, and what 64 bits would hold again from 0 */
    "9999999999999999999", "10000000000000000000", "18446744073709551615", "18446744073709551616", "18446744073709551621",
    "184467440737095516165", "340282366920938463463374607431768211461",
  };
  for (int scale = 0; scale <= 18; scale++) {
    for (int64_t digits = -1100; digits <= 1100; digits++) write_decimal(digits, scale);
    for (int i = 0; i < 12; i++) write_decimal(INT64_MAX - i, scale), write_decimal(INT64_MIN + i, scale);
    int64_t power = 1;
    for (int k = 0; k <= 18; k++, power = k <= 18 ? power * 10 : 0) for (int i = -1; i <= 1; i++) write_decimal(power + i, scale), write_decimal(-power + i, scale);
    for (int i = 0; i < 8000; i++) write_decimal(any_digits(), scale);
  }
  printf("%d Decimals written, %d wrong\n", written, wrong_written);

  /* Each limit with every scale and one more, both signs, zeros in front, exponents, and what
     no number ends with. */
  static const char *const ends[] = { "", "0", "00000000000000000000", ".", "-", " ", "x", "e", "e0", "E+2", "e-3", "e-18", "e-19", "e99999999999999999999", "e-99999999999999999999" };
  for (size_t i = 0; i < sizeof limits / sizeof *limits; i++) for (int places = 0; places <= 20; places++) for (int zeros = 0; zeros <= 33; zeros += 11) for (int negative = 0; negative < 2; negative++) {
    text_of(text, negative, zeros, limits[i], places);
    size_t n = strlen(text);
    for (size_t j = 0; j < sizeof ends / sizeof *ends; j++) {
      strcpy(text + n, ends[j]);
      read_text(text);
    }
  }
  /* Every text of up to five of these characters: a dot with no digit, "01.", "+1", "-", "". */
  static const char characters[] = "019-.e+ ";
  for (int length = 0, count = 1; length <= 5; length++, count *= 8) for (int i = 0; i < count; i++) {
    for (int j = 0, left = i; j < length; j++, left /= 8) text[j] = characters[left % 8];
    text[length] = '\0';
    read_text(text);
  }
  for (int i = 0; i < 150000; i++) {
    char digits[24];
    uint64_t any = next() >> upto(64);
    if (upto(4) == 0) any = (uint64_t)INT64_MAX - 20 + (uint64_t)upto(40);
    sprintf(digits, "%llu", (unsigned long long)any);
    text_of(text, upto(2), upto(3) ? 0 : upto(30), digits, upto(21));
    if (upto(8) == 0) text[upto((int)strlen(text))] = "0123456789.-+e /:"[upto(17)];
    read_text(text);
  }
  printf("%d texts read, %d wrong\n", texts, wrong_texts);

  for (int scale = -1; scale <= 19; scale++) convert_around(0.0, scale), convert(1.5, scale, 1), convert(-1e300, scale, 1);
  convert(1.5, INT64_MIN, 1), convert(1.5, INT64_MAX, 1), convert(1.5, (int64_t)1 << 32, 1);
  for (int scale = 0; scale <= 18; scale++) {
    /* Half of the last digit kept, and next to it; what is too small to round any other way;
       what 64 bits hold; then where the 15 digits are found in another way, and those that
       round up to 10^15. */
    static const char *const around[] = { "0.05", "0.2", "0.25", "0.3", "0.499999999999995", "0.5", "0.999999999999995", "1.5", "2.5", "9223372036854775807", "922337203685477e4", "922337203685478e4", "1e19" };
    for (size_t i = 0; i < sizeof around / sizeof *around; i++) convert_around(strtod(around[i], 0) / vex_tens[scale], scale);
    for (int e = -20; e <= 20; e++) {
      sprintf(text, "1e%d", e);
      convert_around(strtod(text, 0), scale);
      sprintf(text, "9.99999999999995e%d", e);
      convert_around(strtod(text, 0), scale);
    }
    convert_around(DBL_MAX, scale), convert_around(DBL_MIN, scale);
    for (int i = 0; i < 400; i++) {
      /* Exactly a half once at 15 digits, and 15 digits then exactly a half. */
      sprintf(text, "%llu5e-%d", (unsigned long long)(next() % 10000000000000 >> upto(43)), scale + 1);
      convert_around(strtod(text, 0), scale);
      convert_around(((double)(100000000000000 + next() % 900000000000000) + 0.5) / vex_tens[upto(23)], scale);
    }
    for (int i = 0; i < 6000; i++) {
      double any;
      uint64_t bits = next();
      memcpy(&any, &bits, sizeof any);
      if (isfinite(any)) convert(any, scale, 1 + upto(6));
      /* From 2^-64 to 2^65. */
      bits = (bits & 0x800FFFFFFFFFFFFFu) | (uint64_t)(1023 - 64 + upto(130)) << 52;
      memcpy(&any, &bits, sizeof any);
      convert(any, scale, 1 + upto(6));
    }
  }
  printf("%d Floats to Decimals, %d wrong\n", converted, wrong_converted);

  /* Prices, rates and shares: read, written, and made from a Float. */
  strtoll_calls = snprintf_calls = 0;
  double sum = 0;
  for (int i = 0; i < 100000; i++) {
    int scale = upto(8);
    sprintf(text, "%s%d.%02d", upto(4) ? "" : "-", upto(100000), upto(100));
    Result_Decimal_Error price = vex_String_to_decimal(text);
    vex_release_text(vex_Decimal_to_string(price.value));
    out.n = 0;
    vex_json_write_Decimal(&out, price.value);
    vex_JsonIn in = { .at = out.s, .end = out.s + out.n };
    vex_json_read_Decimal(&in, &price.value, 0);
    double x = vex_Decimal_to_float(price.value);
    sum += (double)vex_Float_to_decimal(x * 1.2, 2, (vex_E_Rounding){ 1 }).value.digits;
    sum += (double)vex_Float_to_decimal(x + 0.1 + 0.2 - x, scale, (vex_E_Rounding){ 1 + upto(6) }).value.digits;
    sum += (double)vex_Float_to_decimal(x / 30000000000, scale, (vex_E_Rounding){ 1 }).value.digits;
    sprintf(text, "%d", upto(1000000));
    sum += (double)vex_String_to_integer(text).value;
  }
  printf("100000 usual numbers: strtoll called %ld times, snprintf %ld\n", strtoll_calls, snprintf_calls);
  printf("%d wrong\n", wrong_written + wrong_texts + wrong_converted + (sum == 0));
  vex_free(out.s);
  return 0;
}
