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
/* The time that many milliseconds after another: one too far for the clock is as far as it
   can count. */
static int64_t vex_after(int64_t time, int64_t milliseconds) {
  int64_t t;
  if (__builtin_mul_overflow(milliseconds, (int64_t)1000, &t) || __builtin_add_overflow(t, time, &t)) return INT64_MAX;
  return t;
}
/* When a sleep of that many milliseconds, starting now, is over: never sooner, since the
   clock is read rounded down, so one more microsecond is waited (none for a sleep of 0,
   which only gives the other tasks a turn). */
static int64_t vex_sleep_until(int64_t milliseconds) {
  int64_t now = vex_now();
  return milliseconds == 0 ? now : vex_after(now + 1, milliseconds);
}
/* What poll(2) is given to wait until a time: milliseconds, rounded up, so it never ends
   before, or -1 when there is no time to wait for, INT64_MAX. */
static int vex_wait_length(int64_t until, int64_t now) {
  if (until == INT64_MAX) return -1;
  int64_t left = until > now ? (until - now + 999) / 1000 : 0;
  return left > INT32_MAX ? INT32_MAX : (int)left;
}
#define VEX_NOTHING_RECEIVED "Nothing was received within"
/* The error of a limit that is over: "Nothing was received within 2 milliseconds." is what,
   the limit, then the end of the sentence. */
__attribute__((cold)) static VexError vex_timeout_error(const char *what, int64_t milliseconds, const char *end) {
  char limit[21], *last = limit + sizeof limit - 1;
  *last = '\0';
  const char *text = vex_concat(5, what, " ", vex_digits(last, milliseconds), milliseconds == 1 ? " millisecond" : " milliseconds", end);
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
