/* main, in a program that can have several tasks (see several in generate).
   Needs: process.c, loop.c, and vex_main, the top level of the program. */
#include "test_run.c"

int main(void) {
  vex_start();
  /* The top level is the first task: the loop runs until every task ended. */
  vex_Task top = { .frame = vex_main() };
  vex_ready_push(&top);
  vex_loop();
  /* Stopped by a signal: every task is cancelled with the top level, which owns them. */
  if (vex_stop) {
    vex_cancel_task(&top);
    vex_stopped();
  }
  /* Every task left waits, and none can go on. */
  if (!vex_task_ended(&top)) {
    fputs("vex: every task waits, and none can go on.\n", stderr);
    vex_cancel_task(&top);
    return 1;
  }
  int code = ((vex_A_ExitCode *)top.frame)->result;
  vex_free(top.frame);
  return code;
}
