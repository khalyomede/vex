/* Dates and times: the calendar, the ISO 8601 texts, and the functions of Date, Time, DateTime,
   Period and Instant that need no timezone (see timezones.c for the others). The types are
   written by generate: they are records like a program's own. The same steps as Dates and
   times in vexc.ml, for vexc --run.
   Needs: texts.c, quantities.c, memory.c. */
#include "clock.c"

/* A day is a number, 0 for 1 January 1970, and an instant is in microseconds since then.
   Years go from 1 to 9999, and an instant stops one day before both ends, so its date is one
   in every timezone. */
#define VEX_FIRST_DAY (-719162)
#define VEX_LAST_DAY 2932896
#define VEX_DAY INT64_C(86400000000)
/* Rounded down, also below 0. */
static inline int64_t vex_floor_div(int64_t a, int64_t b) { return a / b - (a % b < 0); }
static int vex_instant_valid(int64_t n) { return n >= (VEX_FIRST_DAY + 1) * VEX_DAY && n < VEX_LAST_DAY * VEX_DAY; }

static int64_t vex_days_in_month(int64_t year, int64_t month) {
  if (month == 2) return year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28;
  return month == 4 || month == 6 || month == 9 || month == 11 ? 30 : 31;
}
/* Years are counted from 1 March here, so the day added every four years is their last one.
   719468 is the number of days from 1 March of the year 0 to 1 January 1970. */
static int64_t vex_day_number(int64_t year, int64_t month, int64_t day) {
  int64_t y = month <= 2 ? year - 1 : year, since_march = (month + 9) % 12;
  return 365 * y + y / 4 - y / 100 + y / 400 + (153 * since_march + 2) / 5 + day - 1 - 719468;
}
static vex_T_Date vex_date_of_day(int64_t n) {
  n += 719468;
  int64_t era = n / 146097, day = n % 146097;
  int64_t y = (day - day / 1460 + day / 36524 - day / 146096) / 365;
  day -= 365 * y + y / 4 - y / 100;
  int64_t since_march = (5 * day + 2) / 153, month = since_march < 10 ? since_march + 3 : since_march - 9;
  return (vex_T_Date){ .f_year = 400 * era + y + (month <= 2), .f_month = { (int)month }, .f_day = day - (153 * since_march + 2) / 5 + 1 };
}
static int64_t vex_date_number(vex_T_Date a) { return vex_day_number(a.f_year, a.f_month.tag, a.f_day); }
static int64_t vex_time_number(vex_T_Time a) { return ((a.f_hour * 60 + a.f_minute) * 60 + a.f_second) * 1000000 + a.f_microsecond; }
/* The microseconds since 1970 of a date and a time, as if the clocks showed UTC, and back. */
static int64_t vex_clock_number(vex_T_DateTime a) { return vex_date_number(a.f_date) * VEX_DAY + vex_time_number(a.f_time); }
static vex_T_DateTime vex_of_clock_number(int64_t n) {
  int64_t day = vex_floor_div(n, VEX_DAY), left = n - day * VEX_DAY, second = left / 1000000;
  return (vex_T_DateTime){ .f_date = vex_date_of_day(day), .f_time = { .f_hour = second / 3600, .f_minute = second / 60 % 60, .f_second = second % 60, .f_microsecond = left % 1000000 } };
}

/* Values made from numbers known only while running: those written are checked while
   compiling. A month's tag is its number, and so is the place of a PeriodUnit, from 1. */
static Result_Date_Error vex_Date_of(int64_t year, vex_E_Month month, int64_t day) {
  if (year < 1 || year > 9999 || day < 1 || day > vex_days_in_month(year, month.tag)) return (Result_Date_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_InvalidDateError) };
  return (Result_Date_Error){ .ok = 1, .value = { year, month, day } };
}
static Result_Time_Error vex_Time_of(int64_t hour, int64_t minute, int64_t second, int64_t microsecond) {
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59 || second < 0 || second > 59 || microsecond < 0 || microsecond > 999999)
    return (Result_Time_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_InvalidTimeError) };
  return (Result_Time_Error){ .ok = 1, .value = { hour, minute, second, microsecond } };
}
static Result_Period_Error vex_Period_of(int64_t value, vex_E_PeriodUnit unit) {
  if (value < 0) return (Result_Period_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_NegativePeriodError) };
  return (Result_Period_Error){ .ok = 1, .value = { value, unit } };
}
static int64_t vex_Month_to_number(vex_E_Month a) { return a.tag; }
static Result_Month_Error vex_Integer_to_month(int64_t a) {
  if (a < 1 || a > 12) return (Result_Month_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_ConversionError) };
  return (Result_Month_Error){ .ok = 1, .value = { (int)a } };
}

/* From Monday, whose tag is 1. */
static vex_E_Weekday vex_Date_weekday(vex_T_Date a) { return (vex_E_Weekday){ (int)((vex_date_number(a) + 719470) % 7) + 1 }; }
static int vex_Date_is_before(vex_T_Date a, vex_T_Date b) { return vex_date_number(a) < vex_date_number(b); }
static int vex_Date_is_after(vex_T_Date a, vex_T_Date b) { return vex_date_number(a) > vex_date_number(b); }
static int vex_Time_is_before(vex_T_Time a, vex_T_Time b) { return vex_time_number(a) < vex_time_number(b); }
static int vex_Time_is_after(vex_T_Time a, vex_T_Time b) { return vex_time_number(a) > vex_time_number(b); }
/* The date a period after another one, or before it when sign is -1. A month with no such day
   is an error holding its last day and the first one of the next month. */
static Result_Date_Error vex_date_moved(vex_T_Date a, vex_T_Period period, int64_t sign) {
  Result_Date_Error too_far = { .ok = 0, .error = vex_error_of(VEX_KIND_OverflowError) };
  int unit = period.f_unit.tag;
  /* That many days are more than there are, so the date is then too far, whatever the unit. */
  int64_t n = sign * (period.f_value > 4000000 ? 4000000 : period.f_value);
  /* Days, or weeks. */
  if (unit <= 2) {
    n = vex_date_number(a) + (unit == 1 ? n : 7 * n);
    if (n < VEX_FIRST_DAY || n > VEX_LAST_DAY) return too_far;
    return (Result_Date_Error){ .ok = 1, .value = vex_date_of_day(n) };
  }
  int64_t all = 12 * a.f_year + a.f_month.tag - 1 + (unit == 3 ? n : 12 * n);
  if (all < 12 || all >= 12 * 10000) return too_far;
  int64_t year = all / 12, month = all % 12 + 1, last = vex_days_in_month(year, month);
  if (a.f_day <= last) return (Result_Date_Error){ .ok = 1, .value = { year, { (int)month }, a.f_day } };
  vex_P_MissingDayError *missing = vex_alloc(sizeof *missing);
  *missing = (vex_P_MissingDayError){ .f_last_of_month = { year, { (int)month }, last }, .f_first_of_next_month = { year, { (int)month + 1 }, 1 } };
  return (Result_Date_Error){ .ok = 0, .error = { VEX_KIND_MissingDayError, 0, missing } };
}
static Result_Date_Error vex_Date_plus(vex_T_Date a, vex_T_Period b) { return vex_date_moved(a, b, 1); }
static Result_Date_Error vex_Date_minus(vex_T_Date a, vex_T_Period b) { return vex_date_moved(a, b, -1); }

/* The time of the computer. */
static int64_t vex_instant_now(void) {
  struct timespec t;
  clock_gettime(CLOCK_REALTIME, &t);
  return (int64_t)t.tv_sec * 1000000 + t.tv_nsec / 1000;
}
static Result_Instant_Error vex_instant_moved(int64_t a, int64_t length) {
  int64_t n;
  if (__builtin_add_overflow(a, length, &n) || !vex_instant_valid(n)) return (Result_Instant_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_OverflowError) };
  return (Result_Instant_Error){ .ok = 1, .value = n };
}
static Result_Instant_Error vex_Instant_plus(int64_t a, vex_Duration b) { return vex_instant_moved(a, vex_Duration_total(b)); }
static Result_Instant_Error vex_Instant_minus(int64_t a, vex_Duration b) { return vex_instant_moved(a, -vex_Duration_total(b)); }
/* In microseconds, the first unit of a Duration. */
static Result_Duration_Error vex_Instant_duration_since(int64_t a, int64_t b) {
  if (a < b) return (Result_Duration_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_NegativeDurationError) };
  return (Result_Duration_Error){ .ok = 1, .value = { a - b, { 1 } } };
}
static int vex_Instant_equals(int64_t a, int64_t b) { return a == b; }
static int vex_Instant_is_before(int64_t a, int64_t b) { return a < b; }
static int vex_Instant_is_after(int64_t a, int64_t b) { return a > b; }

/* ISO 8601 texts, written at a place that has room for VEX_ISO_LENGTH characters: where each
   one ends. Microseconds are only there when there are some. */
#define VEX_ISO_LENGTH 32
static char *vex_put_digits(char *at, int64_t n, int count) {
  for (int i = count; i-- > 0; n /= 10) at[i] = (char)('0' + n % 10);
  return at + count;
}
static char *vex_put_date(char *at, vex_T_Date a) {
  at = vex_put_digits(at, a.f_year, 4);
  *at++ = '-';
  at = vex_put_digits(at, a.f_month.tag, 2);
  *at++ = '-';
  return vex_put_digits(at, a.f_day, 2);
}
static char *vex_put_time(char *at, vex_T_Time a) {
  at = vex_put_digits(at, a.f_hour, 2);
  *at++ = ':';
  at = vex_put_digits(at, a.f_minute, 2);
  *at++ = ':';
  at = vex_put_digits(at, a.f_second, 2);
  if (!a.f_microsecond) return at;
  *at++ = '.';
  return vex_put_digits(at, a.f_microsecond, 6);
}
static char *vex_put_date_time(char *at, vex_T_DateTime a) {
  at = vex_put_date(at, a.f_date);
  *at++ = 'T';
  return vex_put_time(at, a.f_time);
}
static char *vex_put_instant(char *at, int64_t a) {
  at = vex_put_date_time(at, vex_of_clock_number(a));
  *at++ = 'Z';
  return at;
}
static const char *vex_Date_to_string(vex_T_Date a) { char s[VEX_ISO_LENGTH]; return vex_string_part(s, (size_t)(vex_put_date(s, a) - s)); }
static const char *vex_Time_to_string(vex_T_Time a) { char s[VEX_ISO_LENGTH]; return vex_string_part(s, (size_t)(vex_put_time(s, a) - s)); }
static const char *vex_DateTime_to_string(vex_T_DateTime a) { char s[VEX_ISO_LENGTH]; return vex_string_part(s, (size_t)(vex_put_date_time(s, a) - s)); }
static const char *vex_Instant_to_string(int64_t a) { char s[VEX_ISO_LENGTH]; return vex_string_part(s, (size_t)(vex_put_instant(s, a) - s)); }

/* The same texts read, from their n characters: whether they are one. */
static int64_t vex_get_digits(const char *s, int count) {
  int64_t n = 0;
  for (int i = 0; i < count; i++) {
    if (s[i] < '0' || s[i] > '9') return -1;
    n = 10 * n + s[i] - '0';
  }
  return n;
}
static int vex_get_date(const char *s, size_t n, vex_T_Date *a) {
  if (n != 10 || s[4] != '-' || s[7] != '-') return 0;
  int64_t year = vex_get_digits(s, 4), month = vex_get_digits(s + 5, 2), day = vex_get_digits(s + 8, 2);
  if (year < 1 || month < 1 || month > 12 || day < 1 || day > vex_days_in_month(year, month)) return 0;
  *a = (vex_T_Date){ year, { (int)month }, day };
  return 1;
}
/* 09:30:00, then maybe a dot and one to six digits: more would be dropped. */
static int vex_get_time(const char *s, size_t n, vex_T_Time *a) {
  if (n < 8 || n == 9 || n > 15 || s[2] != ':' || s[5] != ':' || (n > 8 && s[8] != '.')) return 0;
  int64_t hour = vex_get_digits(s, 2), minute = vex_get_digits(s + 3, 2), second = vex_get_digits(s + 6, 2), microsecond = 0;
  if (n > 8) {
    microsecond = vex_get_digits(s + 9, (int)n - 9);
    if (microsecond < 0) return 0;
    for (size_t i = n; i < 15; i++) microsecond *= 10;
  }
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59 || second < 0 || second > 59) return 0;
  *a = (vex_T_Time){ hour, minute, second, microsecond };
  return 1;
}
static int vex_get_date_time(const char *s, size_t n, vex_T_DateTime *a) {
  return n >= 19 && s[10] == 'T' && vex_get_date(s, 10, &a->f_date) && vex_get_time(s + 11, n - 11, &a->f_time);
}
/* A date and a time, then Z or how far from UTC they are: +01:00. */
static int vex_get_instant(const char *s, size_t n, int64_t *a) {
  int64_t minutes = 0;
  vex_T_DateTime shown;
  if (n > 0 && s[n - 1] == 'Z') n--;
  else {
    if (n <= 6 || (s[n - 6] != '+' && s[n - 6] != '-') || s[n - 3] != ':') return 0;
    int64_t hour = vex_get_digits(s + n - 5, 2), minute = vex_get_digits(s + n - 2, 2);
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return 0;
    minutes = (s[n - 6] == '-' ? -1 : 1) * (60 * hour + minute);
    n -= 6;
  }
  if (!vex_get_date_time(s, n, &shown)) return 0;
  *a = vex_clock_number(shown) - minutes * 60000000;
  return vex_instant_valid(*a);
}
/* The function's name is given whole, as only_used asks. */
#define VEX_FROM_TEXT(function, Made, get) \
  static Made function(const char *a) { \
    Made made = { .ok = 0 }; \
    made.ok = get(a, strlen(a), &made.value); \
    if (!made.ok) made.error = vex_error_of(VEX_KIND_ConversionError); \
    return made; \
  }
VEX_FROM_TEXT(vex_String_to_date, Result_Date_Error, vex_get_date)
VEX_FROM_TEXT(vex_String_to_time, Result_Time_Error, vex_get_time)
VEX_FROM_TEXT(vex_String_to_date_time, Result_DateTime_Error, vex_get_date_time)
VEX_FROM_TEXT(vex_String_to_instant, Result_Instant_Error, vex_get_instant)
