/* Running and cancelling the frames of a task, for both forms of the event loop.
   Needs: async.h, memory.c, and vex_stop_now, which each form of the event loop has. */
#include "memory.c"

/* Frames. A task runs its frames one after the other: a frame awaiting a call gives the
   call's frame, which runs until it ended, then its caller goes on. A frame that must wait
   gives VEX_WAIT, and the loop runs it again once what it waits for came. */
static void *vex_frame_of(size_t size, const vex_FrameKind *kind) {
  vex_Frame *f = vex_alloc(size);
  memset(f, 0, size);
  f->kind = kind;
  return f;
}
static int vex_stop_now(void);
/* Runs a task's frames, from the one it stopped in, until one waits or the first one ended
   (VEX_DONE): in a loop, not on the C stack, so async calls can nest as deep as memory
   allows. */
static int vex_frames_run(vex_Frame **frame) {
  vex_Frame *f = *frame;
  int step;
  for (;;) {
    step = f->kind->step(f);
    if (step == VEX_CALL) {
      vex_callee->caller = f;
      f = vex_callee;
      /* Each await is a place where a stopped program stops: the call is cancelled
         before it starts. */
      if (vex_stop_now()) break;
    } else if (step == VEX_DONE) {
      f->state = -1;
      if (!f->caller) break;
      /* Or with its result, before its caller takes it. */
      if (vex_stop_now()) { step = VEX_STOP; break; }
      vex_callee = f;
      f = f->caller;
    } else break;
  }
  *frame = f;
  return step;
}
/* A task is cancelled: each of its frames, from the one it stopped in to its first,
   releases what it holds where it stopped (its cancel, by its state) and is freed. */
static void vex_frames_cancel(vex_Frame *f) {
  for (vex_Frame *caller; f; f = caller) {
    caller = f->caller;
    f->kind->cancel(f);
    vex_free(f);
  }
}
