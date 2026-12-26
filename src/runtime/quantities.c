/* Duration and FileSize: a number and its unit. Their types, and what one is in milliseconds
   or in bytes (vex_Duration_total), are written by generate, from quantities.
   Needs: concat.c. */
#include "writers.c"

/* A size: the exact number of bytes, and as people read it, by powers of 1000. The same
   steps as file_size_text in vexc --run. */
static int64_t vex_FileSize_byte_count(vex_FileSize a) { return vex_FileSize_total(a); }
VEX_CLANG_APART static const char *vex_FileSize_to_text(vex_FileSize size) {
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
static int64_t vex_Duration_to_milliseconds(vex_Duration a) { return vex_Duration_total(a); }
static int vex_Duration_equals(vex_Duration a, vex_Duration b) { return vex_Duration_total(a) == vex_Duration_total(b); }
static int vex_Duration_is_less_than(vex_Duration a, vex_Duration b) { return vex_Duration_total(a) < vex_Duration_total(b); }
static int vex_Duration_is_greater_than(vex_Duration a, vex_Duration b) { return vex_Duration_total(a) > vex_Duration_total(b); }
