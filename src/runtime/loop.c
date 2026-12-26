/* The event loop of a program with several tasks: running them all, and cancelling one.
   Needs: tasks.c, waiting.c, spawn.c, frames.c, clock.c. */
#include "channels.c"

/* A task cancelled, because the program stops, or while it goes on: it leaves its place,
   then its frames release what they hold (see vex_frames_cancel). The tasks it spawned and has
   not awaited are cancelled and freed before it, and before them those they spawned: in a
   loop, not on the C stack, whatever their depth, and without looking at any other task.
   One woken for what came on a channel hands it over (see vex_chan_hand_over); one that
   still waited there was given nothing. */
__attribute__((cold)) static void vex_cancel_task(vex_Task *t) {
  for (vex_Task *s = t;;) {
    while (s->children) s = s->children;
    unsigned char given = s->place == VEX_READY ? s->woken : 0;
    vex_task_leave(s);
    s->woken = given;
    vex_frames_cancel(s->frame);
    s->frame = 0;
    if (s == t) return;
    vex_Task *parent = s->parent;
    vex_task_free(s);
    s = parent;
  }
}
/* Tasks can stay ready for ever, like two that send each other values, so the loop also
   looks at the times and the descriptors the others wait for while some are ready, once
   VEX_LOOK_EVERY microseconds passed since the last look. Tasks woken then go after those
   ready already, so each gets its turn, and a program quicker than that runs them as if
   the loop only looked once none is ready. Those in vex_yields still wait for that, but
   VEX_YIELD_MOST looks at most: counted so, a small program does the same on a machine
   busy with others.
   Running a task can take 10 nanoseconds, and reading the clock 25, so the loop goes by the
   last time read, vex_clock: a task reads it whenever it starts to wait with a limit. Once
   vex_sight tasks ran and none did, the loop reads it: 128 at most, and fewer when they
   take long. */
#define VEX_LOOK_EVERY 1000
#define VEX_YIELD_MOST 10
static int64_t vex_look = 0, vex_seen = 0;
static int vex_sight = 1;
__attribute__((noinline)) static int vex_look_due(void) {
  if (vex_clock == vex_seen) {
    int64_t took = vex_now() - vex_seen;
    if (took > 100) vex_sight = 1;
    else if (took < 20 && vex_sight < 128) vex_sight *= 2;
  }
  vex_seen = vex_clock;
  return vex_clock >= vex_look;
}
/* Runs the tasks until none is left, or the program is stopped. */
static void vex_loop(void) {
  vex_look = vex_now() + VEX_LOOK_EVERY;
  for (int runs = 0;;) {
    while (vex_ready.first && !vex_stop_now()) {
      vex_Task *t = vex_ready.first;
      vex_ready.first = t->next;
      if (t->next) t->next->prev = 0;
      else vex_ready.last = 0;
      t->place = VEX_NOWHERE;
      vex_task_run(t);
      if (++runs < vex_sight && vex_clock < vex_look) continue;
      runs = 0;
      if (vex_look_due()) break;
    }
    if (vex_stop) return;
    int busy = vex_ready.first != 0;
    vex_looks += busy;
    /* No task can run, nor will. */
    if (!busy && !vex_timers.length && !vex_yields.length) {
      vex_io_end();
      return;
    }
    int timeout = 0;
    int64_t now = vex_now();
    if (!busy && !vex_yields.length) timeout = vex_wait_length(vex_timers.items[1].until, now);
    /* Only times to look at, and nothing to wait for: nothing to ask the kernel. */
    if (timeout != 0 || vex_fd_waiting) {
      vex_io_wait(timeout);
      now = vex_now();
    }
    while (vex_timers.length && vex_timers.items[1].until <= now) vex_timer_over(vex_timers.items[1].task);
    while (vex_yields.length && (!busy || vex_yields.items[1].until + VEX_YIELD_MOST <= vex_looks)) vex_timer_over(vex_yields.items[1].task);
    vex_woken_go();
    if (vex_stop_now()) return;
    vex_look = now + VEX_LOOK_EVERY;
  }
}
