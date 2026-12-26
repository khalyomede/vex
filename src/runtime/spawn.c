/* spawn, await of a task, and what a task does once it ended; then a signal that stops the
   program, between two tasks.
   Needs: tasks.c, waiting.c, frames.c, clock.c, memory.c. */
#include "waiting.c"

/* spawn: a new task running frame, after the tasks ready before it. It is on the heap,
   like its frame, and freed with it by the await that takes its result. The running task
   owns it until then: cancelled, it cancels it first. */
__attribute__((unused)) static vex_Task *vex_spawn(vex_Frame *frame) {
  vex_Task *t = vex_alloc(sizeof *t), *next = vex_running->children;
  /* Each on its own, as they are read right after: faster than clearing the whole first. */
  t->frame = frame;
  t->parent = vex_running;
  t->children = 0;
  t->after = next;
  t->before = 0;
  t->timer_at = 0;
  t->woken = 0;
  t->timed_out = 0;
  t->life = VEX_AWAITED;
  if (next) next->before = t;
  vex_running->children = t;
  vex_ready_push(t);
  return t;
}
static void vex_task_free(vex_Task *t) {
  if (t->before) t->before->after = t->after;
  else t->parent->children = t->after;
  if (t->after) t->after->before = t->before;
  vex_free(t);
}
__attribute__((unused)) static int vex_task_ended(const vex_Task *t) { return t->life == VEX_ENDED; }
/* await of a task: the running one, which spawned it, waits in no list, and t wakes it when
   it ends (vex_task_end); with a limit, its time wakes it too. */
__attribute__((unused)) static int vex_join_task(vex_Task *t) {
  vex_running->place = VEX_TO_JOIN;
  vex_running->on.task = t;
  return VEX_WAIT;
}
__attribute__((unused)) static int vex_join_until(vex_Task *t, int64_t time) {
  vex_timer_add(vex_running, time);
  return vex_join_task(t);
}
/* A task ended: the one awaiting it goes on, unless its time already woke it. */
static void vex_task_end(vex_Task *t) {
  vex_Task *p = t->parent;
  if (t->life == VEX_DETACHED) {
    p->frame->kind->child_ended(p->frame, t);
    return;
  }
  t->life = VEX_ENDED;
  if (p && p->place == VEX_TO_JOIN && p->on.task == t) {
    vex_timer_remove(p);
    vex_ready_push(p);
  }
}
/* A signal came while servers stopped by one serve: each stops accepting, and the
   program stops once the last one ended. The byte the handler wrote is read, so the loop
   does not wake for it again. Not inlined: vex_stop_now is asked at each await, and this
   would make it slower. */
__attribute__((cold)) static void vex_signal_take(void) {
  vex_signal_taken = 1;
  char bytes[16];
  while (vex_wake[0] >= 0 && read(vex_wake[0], bytes, sizeof bytes) > 0) {}
  if (vex_signal_drain) vex_signal_drain();
  if (vex_draining <= 0) vex_stop = vex_signal;
}
/* Whether the program is stopped, a signal for servers taken first. */
static int vex_stop_now(void) {
  if (vex_signal && !vex_signal_taken) vex_signal_take();
  return vex_stop != 0;
}
/* A server stopped by a signal ended: once it was the last one, after a signal, the
   program stops. */
__attribute__((unused)) static void vex_drained(void) {
  vex_draining--;
  if (vex_draining <= 0 && vex_signal_taken) vex_stop = vex_signal;
}
/* Runs a task until it waits or ends. */
static void vex_task_run(vex_Task *t) {
  vex_running = t;
  int step = vex_frames_run(&t->frame);
  vex_running = 0;
  if (step == VEX_DONE) vex_task_end(t);
}
