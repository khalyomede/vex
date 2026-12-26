/* The turn an async function gives the other tasks while it goes round with return again:
   only in a program that has both such a loop and other tasks (see gen_again in vexc.ml).
   Needs: spawn.c. */
#include "spawn.c"

/* A task gives the others a turn when it waits, and a loop may never have to: each of its
   awaits finds what it needs, like a channel with room. So once a task went
   VEX_TURN_EVERY rounds without waiting, in any of its functions, it goes
   after the tasks ready already, as if it had waited for them. Counted in rounds, not in
   time, so a program does the same at each run, and the same with vexc --run. */
#define VEX_TURN_EVERY 128
static int vex_rounds_left = 0; /* the running task's, before it gives a turn */
__attribute__((noinline)) static int vex_give_turn(void) {
  vex_ready_push(vex_running);
  return VEX_WAIT;
}
static void vex_task_run_rounds(vex_Task *t) {
  vex_rounds_left = VEX_TURN_EVERY;
  vex_task_run(t);
}
/* For the loop, which comes after: each task it runs has all its rounds. */
#define vex_task_run vex_task_run_rounds
