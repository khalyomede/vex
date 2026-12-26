/* Test.run: an async function running each test in turn, written after the program's types and
   before its functions, in programs that run tests. Its frame, vex_F_test_run, and what it
   releases are written by generate (see test_runner).
   Needs: output.c, number_texts.c, concat.c, frames.c, and declared.h, which has Test. */
#include "json.c"


/* Stopped: the tests, and the line being written. */
static void vex_test_run_cancel(vex_Frame *vex_frame) {
  vex_F_test_run *F = (vex_F_test_run *)vex_frame;
  if (F->base.frame.state == -1) return;
  if (F->base.frame.state == 2) vex_release_text(F->line);
  vex_apart_release_List_Test(F->tests);
}

static vex_Frame *vex_test_run(vex_List_Test tests) {
  vex_F_test_run *F = vex_frame_new(sizeof *F, vex_test_run_step, vex_test_run_cancel);
  F->tests = tests;
  F->output_ok = 1;
  return &F->base.frame;
}

/* Test.run: runs each test in order, prints one line for it, then a summary. The exit
   code is 0 when every test passed, 1 otherwise, or when the output failed. */
static int vex_test_run_step(vex_Frame *vex_frame) {
  vex_F_test_run *F = (vex_F_test_run *)vex_frame;
  vex_Test *test;
  switch (F->base.frame.state) {
  case 0:
  for (F->i = 0; F->i < F->tests.length; F->i++) {
    test = &((vex_Test *)F->tests.items)[F->i];
    if (test->start) {
      VEX_AWAIT(1, test->start(test->env));
      F->r = VEX_TAKE(vex_A_Result_Nothing_Error);
    } else F->r = test->run(test->env);
    test = &((vex_Test *)F->tests.items)[F->i];
    if (F->r.ok) {
      F->passed++;
      F->line = vex_concat(2, "\xe2\x9c\x93 ", test->name);
    } else {
      F->failed++;
      const char *message = vex_error_message(F->r.error);
      F->line = vex_concat(4, "\xe2\x9c\x97 ", test->name, ": ", message);
      vex_release_text(message);
      vex_release_Error(F->r.error);
    }
    VEX_WAIT_FD(2, STDOUT_FILENO, POLLOUT);
    if (!vex_output_log(F->line).ok) F->output_ok = 0;
    vex_release_text(F->line);
  }
  VEX_WAIT_FD(3, STDOUT_FILENO, POLLOUT);
  {
    const char *p = vex_integer_to_text(F->passed), *f = vex_integer_to_text(F->failed);
    const char *summary = vex_concat(4, p, " passed, ", f, " failed");
    if (!vex_output_log(summary).ok) F->output_ok = 0;
    vex_release_text(summary);
    vex_release_text(p);
    vex_release_text(f);
  }
  vex_apart_release_List_Test(F->tests);
  F->base.result = F->failed == 0 && F->output_ok ? 0 : 1;
  return VEX_DONE;
  }
  abort();
}
