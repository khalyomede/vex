/* What the clocks of a timezone show, and when. The clocks of each place are in a text of
   src/timezones.txt, which tools/timezones.py explains, and generate writes those of the
   timezones the program names in vex_zones, or all of them when it reads one from a text.
   The same steps as clocks_at and instants_of_local in vexc.ml, for vexc --run.
   Needs: dates.c, memory.c. */
#include "dates.c"

/* A day of every year, like the last Sunday of March: 5 is the last week, and 0 is Sunday.
   after: the seconds since midnight, on the clocks there. */
typedef struct { int month, week, weekday, after; } vex_YearDay;
/* The clocks of a timezone, in seconds: each change with the distance from UTC from then on,
   and, when they still change every year after the last one, the usual distance, the summer
   one, and when each starts. */
typedef struct {
  int tag, count, first, yearly, usual, summer;
  vex_YearDay starts, ends;
  int64_t at[VEX_ZONE_CHANGES];
  int distance[VEX_ZONE_CHANGES];
} vex_Clocks;

static int vex_zone_number(const char **s) {
  char *end;
  long n = strtol(*s, &end, 10);
  /* The comma after it. */
  *s = end + (*end == ',');
  return (int)n;
}
static vex_YearDay vex_zone_day(const char **s) {
  vex_YearDay a;
  a.month = vex_zone_number(s);
  a.week = vex_zone_number(s);
  a.weekday = vex_zone_number(s);
  a.after = vex_zone_number(s);
  return a;
}
static void vex_zone_read(vex_Clocks *c, int tag, const char *s) {
  int distances[26], n = 0;
  while (*s != ';') distances[n++] = vex_zone_number(&s);
  c->tag = tag;
  c->first = distances[0];
  c->count = 0;
  int64_t at = INT64_C(-5364662400), number = 0;
  for (s++; *s != ';'; s++) {
    if (*s >= '0' && *s <= '9') number = number * 36 + (*s - '0');
    else if (*s >= 'a') number = number * 36 + (*s - 'a') + 10;
    else {
      at += number;
      number = 0;
      c->at[c->count] = at;
      c->distance[c->count++] = distances[*s - 'A'];
    }
  }
  s++;
  c->yearly = *s != '\0';
  if (!c->yearly) return;
  c->usual = distances[vex_zone_number(&s)];
  c->summer = distances[vex_zone_number(&s)];
  c->starts = vex_zone_day(&s);
  c->ends = vex_zone_day(&s);
}
/* The place of a tag in vex_zones, which are in the order of the tags. */
static const vex_Zone *vex_zone(int tag) {
  size_t low = 0, high = sizeof vex_zones / sizeof *vex_zones;
  while (high - low > 1) {
    size_t middle = (low + high) / 2;
    if (vex_zones[middle].tag <= tag) low = middle;
    else high = middle;
  }
  return &vex_zones[low];
}
/* The last timezones used stay read. */
static const vex_Clocks *vex_clocks_of(int tag) {
  static vex_Clocks read[4];
  static int next;
  for (int i = 0; i < 4; i++)
    if (read[i].tag == tag) return &read[i];
  vex_Clocks *c = &read[next];
  next = (next + 1) % 4;
  vex_zone_read(c, tag, vex_zone(tag)->clocks);
  return c;
}

static int64_t vex_year_day_at(int64_t year, vex_YearDay a) {
  int64_t first = vex_day_number(year, a.month, 1), weekday = (first + 719471) % 7;
  int64_t day = 1 + (a.weekday - weekday + 7) % 7 + 7 * (a.week - 1);
  if (day > vex_days_in_month(year, a.month)) day -= 7;
  return (first + day - 1) * 86400 + a.after;
}
/* The time around at when the clocks did not change: from when, until when, and how far from
   UTC they are. */
typedef struct { int64_t from, until; int distance; } vex_ClockSpan;
static vex_ClockSpan vex_clocks_at(const vex_Clocks *c, int64_t at) {
  /* How many changes there are up to then. */
  int low = 0, high = c->count;
  while (low < high) {
    int middle = (low + high) / 2;
    if (c->at[middle] <= at) low = middle + 1;
    else high = middle;
  }
  vex_ClockSpan span = { low ? c->at[low - 1] : INT64_MIN, INT64_MAX, low ? c->distance[low - 1] : c->first };
  if (low < c->count) span.until = c->at[low];
  else if (c->yearly) {
    int64_t year = vex_date_of_day(vex_floor_div(at, 86400)).f_year;
    for (int64_t y = year - 1; y <= year + 1; y++) {
      int64_t start = vex_year_day_at(y, c->starts) - c->usual, end = vex_year_day_at(y, c->ends) - c->summer;
      /* In the south, summer ends first in a year. */
      int64_t changes[2] = { start < end ? start : end, start < end ? end : start };
      int after[2] = { start < end ? c->summer : c->usual, start < end ? c->usual : c->summer };
      for (int i = 0; i < 2; i++) {
        if (changes[i] <= span.from) continue;
        if (changes[i] <= at) {
          span.from = changes[i];
          span.distance = after[i];
        } else if (changes[i] < span.until) span.until = changes[i];
      }
    }
  }
  return span;
}

static vex_T_DateTime vex_Instant_to_date_time(int64_t a, vex_E_Timezone timezone) {
  return vex_of_clock_number(a + vex_clocks_at(vex_clocks_of(timezone.tag), vex_floor_div(a, 1000000)).distance * INT64_C(1000000));
}
/* The clocks show a time twice when they went back, and never when they jumped over it. */
static Result_Instant_Error vex_DateTime_to_instant(vex_T_DateTime a, vex_E_Timezone timezone) {
  const vex_Clocks *c = vex_clocks_of(timezone.tag);
  int64_t local = vex_clock_number(a), second = vex_floor_div(local, 1000000), part = local - second * 1000000;
  int64_t found[2], jump = INT64_MIN;
  int count = 0;
  /* Clocks are less than a day from UTC. */
  for (int64_t at = second - 86400;;) {
    vex_ClockSpan span = vex_clocks_at(c, at);
    int64_t shown = second - span.distance;
    if (shown >= span.from && shown < span.until && count < 2) found[count++] = shown * 1000000 + part;
    if (shown < span.from && jump == INT64_MIN) jump = span.from;
    if (span.until > second + 86400) break;
    at = span.until;
  }
  if (count == 1 && vex_instant_valid(found[0])) return (Result_Instant_Error){ .ok = 1, .value = found[0] };
  if (count == 2) {
    vex_P_RepeatedTimeError *repeated = vex_alloc(sizeof *repeated);
    *repeated = (vex_P_RepeatedTimeError){ .f_first = found[0], .f_second = found[1] };
    return (Result_Instant_Error){ .ok = 0, .error = { VEX_KIND_RepeatedTimeError, 0, repeated } };
  }
  if (count == 0 && jump != INT64_MIN) {
    vex_P_SkippedTimeError *skipped = vex_alloc(sizeof *skipped);
    *skipped = (vex_P_SkippedTimeError){ .f_clock_change = jump * 1000000 };
    return (Result_Instant_Error){ .ok = 0, .error = { VEX_KIND_SkippedTimeError, 0, skipped } };
  }
  return (Result_Instant_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_OverflowError) };
}

/* As the IANA database writes it: Europe/Paris. */
static const char *vex_Timezone_name(vex_E_Timezone a) { return vex_concat(1, vex_zone(a.tag)->name); }
static Result_Timezone_Error vex_String_to_timezone(const char *a) {
  for (size_t i = 0; i < sizeof vex_zones / sizeof *vex_zones; i++)
    if (strcmp(vex_zones[i].name, a) == 0) return (Result_Timezone_Error){ .ok = 1, .value = { vex_zones[i].tag } };
  return (Result_Timezone_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_ConversionError) };
}
