/* What a task is, the list of those ready to run, and how the running one waits.
   Needs: async.h. Waiting itself is in waiting.c. */
#include "timezones.c"

/* Tasks and the event loop. One thread runs every task, so reference counts need no locks.
   While the frame of a task must wait, the loop runs the other tasks; with none ready, it
   waits for the first descriptor or time it needs (see waiting.c). */
struct vex_Task {
  vex_Frame *frame;         /* the frame to run next, or, once it ended, its first one */
  vex_Task *next, *prev;    /* in the one list it is in, that of its place */
  vex_Task *parent;         /* the task that spawned it: it awaits it, or cancels it when cancelled */
  vex_Task *children, *after, *before; /* the tasks it spawned, not freed yet, the last one first */
  union { int fd; vex_Chan *chan; vex_Task *task; } on; /* what it waits for at its place */
  uint32_t timer_at;        /* twice its place in vex_timers, from 1, and 1 more in vex_yields, or 0 */
  /* Bytes rather than bits: each is written without reading the others first. */
  unsigned char place;      /* where it is: VEX_READY, VEX_TO_READ, ... */
  unsigned char woken;      /* the place it had on a channel, once taken off it to go on, and not cancelled meanwhile */
  unsigned char timed_out;  /* woken by its time, not by what it waited for */
  unsigned char life;       /* VEX_AWAITED, VEX_DETACHED or VEX_ENDED */
};
/* The places of a task: running, sleeping or in no list; ready to run; waiting on a
   descriptor, to read, to write, or for either; on a channel, to receive or to send; for a
   task it spawned to end. */
enum { VEX_NOWHERE, VEX_READY, VEX_TO_READ, VEX_TO_WRITE, VEX_TO_READ_OR_WRITE, VEX_TO_RECEIVE, VEX_TO_SEND, VEX_TO_JOIN };
/* A frame awaits it, or none does and the one that spawned it is told once it ended; its
   first frame ended, so its result can be taken. */
enum { VEX_AWAITED, VEX_DETACHED, VEX_ENDED };
static struct { vex_Task *first, *last; } vex_ready;
static vex_Task *vex_running = 0;
static void vex_list_add(vex_Task **first, vex_Task **last, vex_Task *t) {
  t->next = 0;
  t->prev = *last;
  if (*last) (*last)->next = t;
  else *first = t;
  *last = t;
}
static void vex_list_remove(vex_Task **first, vex_Task **last, vex_Task *t) {
  if (t->prev) t->prev->next = t->next;
  else *first = t->next;
  if (t->next) t->next->prev = t->prev;
  else *last = t->prev;
}
static void vex_timer_add(vex_Task *t, int64_t until);
static void vex_fd_add(vex_Task *t, int fd, short events);
/* The running task waits for fd, for a time, or for both, whichever comes first: its step
   gives back what these give. */
__attribute__((noinline)) static int vex_wait_fd_until(int fd, short events, int64_t time) {
  vex_fd_add(vex_running, fd, events);
  vex_timer_add(vex_running, time);
  return VEX_WAIT;
}
__attribute__((noinline)) static int vex_wait_fd(int fd, short events) { return vex_wait_fd_until(fd, events, INT64_MAX); }
static int vex_wait_until(int64_t time) {
  vex_timer_add(vex_running, time);
  return VEX_WAIT;
}
/* Whether the running task was woken by its time rather than by what it waited for; read
   once, by the frame that waited. */
__attribute__((unused)) static int vex_took_too_long(void) {
  int late = vex_running->timed_out;
  vex_running->timed_out = 0;
  return late;
}
static void vex_ready_push(vex_Task *t) {
  t->place = VEX_READY;
  vex_list_add(&vex_ready.first, &vex_ready.last, t);
}
