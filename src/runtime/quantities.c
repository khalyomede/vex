/* Duration and FileSize: a number and its unit. Their types, and what one is in microseconds
   or in bytes (vex_Duration_total), are written by generate, from quantities.
   Needs: concat.c. */
#include "writers.c"

/* A size: the exact number of bytes, and as people read it, by powers of 1000. The same
   steps as file_size_text in vexc --run. */
static int64_t vex_FileSize_byte_count(vex_FileSize a) { return vex_FileSize_total(a); }
VEX_CLANG_APART static const char *vex_FileSize_to_string(vex_FileSize size) {
  int64_t a = vex_FileSize_total(size);
  char text[64];
  if (a < 1000) snprintf(text, sizeof text, a == 1 ? "1 byte" : "%lld bytes", (long long)a);
  else {
    static const char *names[] = { "KB", "MB", "GB", "TB", "PB", "EB" };
    int64_t unit = 1000;
    for (int i = 0; i < 6; i++) {
      int64_t d = unit / 10;
      int64_t tenths = a / d + (a % d >= (d + 1) / 2 ? 1 : 0);
      if (tenths >= 10000 && i < 5) { unit *= 1000; continue; }
      if (tenths % 10 == 0) snprintf(text, sizeof text, "%lld %s", (long long)(tenths / 10), names[i]);
      else snprintf(text, sizeof text, "%lld.%lld %s", (long long)(tenths / 10), (long long)(tenths % 10), names[i]);
      break;
    }
  }
  return vex_concat(1, text);
}
/* A number and its unit known only while running (written ones are checked while
   compiling): the same steps as quantity_error in vexc --run. */
#define VEX_QUANTITY(function, Made, Unit, units, negative) \
  static Made function(int64_t value, Unit unit) { \
    if (value < 0) return (Made){ .ok = 0, .error = { negative, 0, 0 } }; \
    if (value > INT64_MAX / units[unit.tag]) return (Made){ .ok = 0, .error = { VEX_KIND_OverflowError, 0, 0 } }; \
    return (Made){ .ok = 1, .value = { value, unit } }; \
  }
VEX_QUANTITY(vex_Duration_of, Result_Duration_Error, vex_E_DurationUnit, vex_Duration_units, VEX_KIND_NegativeDurationError)
VEX_QUANTITY(vex_FileSize_of, Result_FileSize_Error, vex_E_FileSizeUnit, vex_FileSize_units, VEX_KIND_NegativeFileSizeError)
static int64_t vex_Duration_to_microseconds(vex_Duration a) { return vex_Duration_total(a); }
static int vex_Duration_equals(vex_Duration a, vex_Duration b) { return vex_Duration_total(a) == vex_Duration_total(b); }
static int vex_Duration_is_less_than(vex_Duration a, vex_Duration b) { return vex_Duration_total(a) < vex_Duration_total(b); }
static int vex_Duration_is_greater_than(vex_Duration a, vex_Duration b) { return vex_Duration_total(a) > vex_Duration_total(b); }
/* That many microseconds in the smaller unit of two durations, which holds a whole number
   of them when they come from both. */
static vex_Duration vex_duration_of_both(int64_t microseconds, vex_Duration a, vex_Duration b) {
  vex_E_DurationUnit unit = a.f_unit.tag < b.f_unit.tag ? a.f_unit : b.f_unit;
  return (vex_Duration){ microseconds / vex_Duration_units[unit.tag], unit };
}
static Result_Duration_Error vex_Duration_plus(vex_Duration a, vex_Duration b) {
  int64_t n;
  if (__builtin_add_overflow(vex_Duration_total(a), vex_Duration_total(b), &n)) return (Result_Duration_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_OverflowError) };
  return (Result_Duration_Error){ .ok = 1, .value = vex_duration_of_both(n, a, b) };
}
static Result_Duration_Error vex_Duration_minus(vex_Duration a, vex_Duration b) {
  int64_t n = vex_Duration_total(a) - vex_Duration_total(b);
  if (n < 0) return (Result_Duration_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_NegativeDurationError) };
  return (Result_Duration_Error){ .ok = 1, .value = vex_duration_of_both(n, a, b) };
}
/* From the largest unit there is to the smallest, so nothing is dropped: "2 h 0 min 5 s".
   The same steps as duration_text in vexc --run. */
VEX_CLANG_APART static const char *vex_Duration_to_string(vex_Duration a) {
  static const char *names[] = { "h", "min", "s", "ms", "µs" };
  static const int64_t units[] = { 3600000000, 60000000, 1000000, 1000, 1 };
  int64_t left = vex_Duration_total(a);
  char text[64] = "0 s";
  int length = 0;
  for (int i = 0; left > 0; i++) {
    int64_t count = left / units[i];
    left %= units[i];
    if (length || count) length += snprintf(text + length, sizeof text - (size_t)length, "%s%lld %s", length ? " " : "", (long long)count, names[i]);
  }
  return vex_concat(1, text);
}
