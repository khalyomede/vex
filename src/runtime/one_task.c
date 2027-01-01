/* The event loop of a program that never has a second task. Any other gets, instead of this
   file, tasks.c, waiting.c, spawn.c, channels.c and loop.c.
   Needs: frames.c, clock.c. */
#include "timezones.c"

/* The event loop of a program with one task: it spawns none, opens no channel, and serves
   nothing (see several in generate). There is never another task to run meanwhile, so what
   its frame waits for is all there is to wait for: poll(2) is asked for that descriptor
   and the signal pipe, until the time. */
static struct { int fd; short events; int64_t until; } vex_waited; /* fd is -1 with only a time */
static int vex_late = 0;
/* The frame waits for fd, for a time, or for both, whichever comes first: its step gives
   back what these give. */
__attribute__((noinline)) static int vex_wait_fd_until(int fd, short events, int64_t time) {
  vex_waited.fd = fd;
  vex_waited.events = events;
  vex_waited.until = time;
  return VEX_WAIT;
}
__attribute__((noinline)) static int vex_wait_fd(int fd, short events) { return vex_wait_fd_until(fd, events, INT64_MAX); }
static int vex_wait_until(int64_t time) { return vex_wait_fd_until(-1, 0, time); }
/* See waiting.c: no other task waits for what was read. */
static void vex_fd_read_ahead(int fd) { (void)fd; }
/* Whether the time came first, rather than what the frame waited for; read once. */
static int vex_took_too_long(void) {
  int late = vex_late;
  vex_late = 0;
  return late;
}
static int vex_stop_now(void) { return vex_stop != 0; }
static void vex_wait(void) {
  struct pollfd p[2] = { { vex_waited.fd, vex_waited.events, 0 }, { vex_wake[0], POLLIN, 0 } };
  int64_t until = vex_waited.until, now = until == INT64_MAX ? 0 : vex_now();
  /* Only a time, which came already, like a sleep of 0: nothing to ask the kernel. */
  if (vex_waited.fd < 0 && until <= now) return;
  for (;;) {
    int n = vex_poll(p, 2, vex_wait_length(until, now));
    if (vex_stop || (n > 0 && p[0].revents)) return;
    if (until == INT64_MAX) continue;
    now = vex_now();
    if (now < until) continue;
    vex_late = vex_waited.fd >= 0;
    return;
  }
}
/* Runs the task until it ended, or the program is stopped. */
static void vex_loop(vex_Frame **frame) {
  while (!vex_stop_now() && vex_frames_run(frame) == VEX_WAIT) vex_wait();
}
