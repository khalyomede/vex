/* main, in a program that never has a second task.
   Needs: process.c, one_task.c, and vex_main, the top level of the program. */
#define VEX_ONE_TASK
#include "concat.c"

int main(void) {
  vex_start();
  /* The top level is the only task: the loop runs until it ended. */
  vex_Frame *top = vex_main();
  vex_loop(&top);
  /* Stopped by a signal. */
  if (vex_stop) {
    vex_frames_cancel(top);
    vex_stopped();
  }
  int code = ((vex_A_ExitCode *)top)->result;
  vex_free(top);
  return code;
}
