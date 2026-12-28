/* What both forms of the event loop ask the system for: the time, whether a descriptor is
   ready, and the pipe a signal writes to.
   Needs: system.h, concat.c. */
#include "frames.c"

/* Microseconds on a clock that never goes back. The last time read stays in vex_clock (see
   vex_look_due). */
static int64_t vex_clock = 0;
__attribute__((noinline)) static int64_t vex_now(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return vex_clock = (int64_t)t.tv_sec * 1000000 + t.tv_nsec / 1000;
}
/* The time that many microseconds after another: one too far for the clock is as far as it
   can count. */
static int64_t vex_after(int64_t time, int64_t microseconds) {
  int64_t t;
  return __builtin_add_overflow(time, microseconds, &t) ? INT64_MAX : t;
}
/* When a sleep of that many microseconds, starting now, is over: never sooner, since the
   clock is read rounded down, so one more microsecond is waited (none for a sleep of 0,
   which only gives the other tasks a turn). */
static int64_t vex_sleep_until(int64_t microseconds) {
  int64_t now = vex_now();
  return microseconds == 0 ? now : vex_after(now + 1, microseconds);
}
/* A Stopwatch is the time it started, on the same clock. */
static vex_Duration vex_Stopwatch_elapsed(int64_t started) { return (vex_Duration){ vex_now() - started, { 1 } }; }
/* What poll(2) is given to wait until a time: milliseconds, rounded up, so it never ends
   before, or -1 when there is no time to wait for, INT64_MAX. */
static int vex_wait_length(int64_t until, int64_t now) {
  if (until == INT64_MAX) return -1;
  int64_t left = until > now ? (until - now + 999) / 1000 : 0;
  return left > INT32_MAX ? INT32_MAX : (int)left;
}
#define VEX_NOTHING_RECEIVED "Nothing was received within"
/* A limit in the texts of errors: "2 milliseconds", or "1500 microseconds" when it is not a
   whole number of them. */
typedef struct { char text[40]; } vex_LimitText;
__attribute__((cold)) static vex_LimitText vex_limit_text(int64_t microseconds) {
  vex_LimitText limit;
  int whole = microseconds % 1000 == 0;
  int64_t n = whole ? microseconds / 1000 : microseconds;
  snprintf(limit.text, sizeof limit.text, "%lld %ssecond%s", (long long)n, whole ? "milli" : "micro", n == 1 ? "" : "s");
  return limit;
}
/* The error of a limit that is over: "Nothing was received within 2 milliseconds." is what,
   the limit, then the end of the sentence. */
__attribute__((cold)) static VexError vex_timeout_error(const char *what, int64_t microseconds, const char *end) {
  vex_LimitText limit = vex_limit_text(microseconds);
  const char *text = vex_concat(4, what, " ", limit.text, end);
  return (VexError){ VEX_KIND_TimeoutError, 0, (void *)text };
}
/* Whether fd is ready, without waiting: an error or a hang-up counts, so the call sees it. */
__attribute__((noinline)) static int vex_fd_ready(int fd, short events) {
  struct pollfd p = { fd, events, 0 };
  return poll(&p, 1, 0) != 0;
}
/* A descriptor of the program's own: a call never waits on it, and no program it starts has it. */
static void vex_nonblocking(int fd) {
  fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
  fcntl(fd, F_SETFD, FD_CLOEXEC);
}
/* Whether the call that just failed, on such a descriptor, can be made again later. */
static int vex_try_later(void) { return errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR; }
/* A signal stopping the program writes to this pipe, which the loop always watches. */
static int vex_wake[2] = { -1, -1 };
