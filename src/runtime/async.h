/* Async functions as state machines, before the program's own types: the frame each one runs
   in, and the macros its step is made of (see Code generator in vexc.ml).
   Needs: values.h. The functions they call are in frames.c, clock.c, input.c and the event loop. */
#include "values.h"

/* An async function's frame: what its function is (kind), the frame awaiting it (caller),
   and the place it paused at (state, 0 at the start, -1 once it ended). Each async
   function's frame type starts with it, then its result. A kind is written once per
   function: the C function running a frame from where it paused (step), and the one
   releasing what it holds at that place when its task is cancelled (cancel). */
typedef struct vex_Frame vex_Frame;
typedef struct vex_Task vex_Task;
typedef struct {
  int (*step)(vex_Frame *);
  void (*cancel)(vex_Frame *);
  void (*child_ended)(vex_Frame *, vex_Task *); /* for a frame of the runtime that spawns tasks nothing awaits */
} vex_FrameKind;
struct vex_Frame { const vex_FrameKind *kind; vex_Frame *caller; int state; };
/* The frame a step starts, from its VEX_CALL until it runs; then the one that just ended,
   while its caller takes its result: nothing else runs in between. */
static vex_Frame *vex_callee = 0;
typedef struct { vex_Frame frame; int result; } vex_A_ExitCode;
/* What a step gives back: the function ended, it awaits vex_callee, or its task waits, for
   an input or output to be ready, a time, a channel, or a task it spawned to end;
   VEX_STOP: the program was stopped where it is (see vex_stop). */
enum { VEX_DONE, VEX_CALL, VEX_WAIT, VEX_STOP };
/* The signal stopping the program, 0 until one came. */
static volatile sig_atomic_t vex_stop = 0;
/* The signals that stop a program: Ctrl-C, kill(1), and a terminal that closes. */
static const int vex_stop_signals[3] = { SIGINT, SIGTERM, SIGHUP };
static void vex_stop_signal_set(sigset_t *set) {
  sigemptyset(set);
  for (int i = 0; i < 3; i++) sigaddset(set, vex_stop_signals[i]);
}
/* While servers stopped by a signal (Stop.on_signal()) serve, vex_draining counts them, and
   a signal goes to vex_signal instead: they stop accepting and finish what they answer,
   then vex_stop is set, and the program stops as usual (see vex_signal_take). */
static volatile sig_atomic_t vex_signal = 0, vex_draining = 0;
static int vex_signal_taken = 0;
static void (*vex_signal_drain)(void) = 0;
/* Inside a step, F is the frame. VEX_AWAIT(n, call) starts call, gives its frame to the
   task to run, and resumes at n once it ended; VEX_TAKE(A) then takes its result out and
   frees its frame. VEX_WAIT_FD resumes at n once ready. */
#define VEX_AWAIT(n, call) do { F->base.frame.state = n; vex_callee = (call); return VEX_CALL; case n:; } while (0)
#define VEX_TAKE(A) ({ A *vex_done = (A *)vex_callee; __typeof__(vex_done->result) vex_r = vex_done->result; vex_free(vex_done); vex_r; })
#define VEX_WAIT_FD(n, fd, events) do { F->base.frame.state = n; case n: if (!vex_fd_ready(fd, events)) return vex_wait_fd(fd, events); } while (0)
/* VEX_WAIT_FD_UNTIL: the same, or until a time on vex_now(), whichever comes first; late
   is then 1 when the time came first, and fd is no longer waited on. */
#define VEX_WAIT_FD_UNTIL(n, fd, events, until, late) do { F->base.frame.state = n; (late) = 0; case n: if (vex_took_too_long()) (late) = 1; else if (!vex_fd_ready(fd, events)) return vex_wait_fd_until(fd, events, until); } while (0)
/* Input.line and InputReader.next: resumes at n once the next line of the input, or its end,
   is there, or what is read is known already; or once the limit is over, late being then 1.
   until is the time it is over, read only if the task waits. */
#define VEX_WAIT_INPUT(n, known, limit, until, late) do { F->base.frame.state = n; (until) = 0; case n: if (!vex_input_came(known, limit, &(until), &(late))) return VEX_WAIT; } while (0)
/* Clock.sleep: the task waits until a time, on vex_now(), and resumes at n. It always goes
   through the loop, so even a sleep of 0 gives the other tasks a turn. */
#define VEX_SLEEP(n, until) do { F->base.frame.state = n; return vex_wait_until(until); case n:; } while (0)
/* await of a task the function spawned: resumes at n once the task ended, and
   VEX_TASK_TAKE(A, task) takes its result out, freeing its frame and the task. A list of
   tasks resumes once each one ended, going on from the first that had not (i). */
#define VEX_AWAIT_TASK(n, task) do { F->base.frame.state = n; case n: if (!vex_task_ended(task)) return vex_join_task(task); } while (0)
/* The same with a limit, a time on vex_now(): late is then 1 when the time came first. */
#define VEX_AWAIT_TASK_WITHIN(n, task, until, late) do { F->base.frame.state = n; case n: (late) = vex_took_too_long(); if (vex_task_ended(task)) (late) = 0; else if (!(late)) return vex_join_until(task, until); } while (0)
#define VEX_AWAIT_TASKS(n, list, i) do { F->base.frame.state = n; (i) = 0; case n: for (; (i) < (list).length; (i)++) if (!vex_task_ended(((vex_Task **)(list).items)[i])) return vex_join_task(((vex_Task **)(list).items)[i]); } while (0)
#define VEX_TASK_TAKE(A, task) ({ vex_Task *vex_t = (task); A *vex_done = (A *)vex_t->frame; __typeof__(vex_done->result) vex_r = vex_done->result; vex_free(vex_done); vex_task_free(vex_t); vex_r; })
/* A channel, and its receiving end: see channels.c. */
typedef struct vex_Chan vex_Chan;
typedef struct vex_ChanEnd vex_ChanEnd;
static vex_Task *vex_spawn(vex_Frame *frame);
static int vex_task_ended(const vex_Task *t);
static int vex_join_task(vex_Task *t);
static int vex_join_until(vex_Task *t, int64_t time);
static void vex_task_free(vex_Task *t);
static void *vex_frame_of(size_t size, const vex_FrameKind *kind);
#define vex_frame_new(size, step, cancel) ({ static const vex_FrameKind vex_kind = { step, cancel, 0 }; vex_frame_of(size, &vex_kind); })
static int vex_poll(struct pollfd *p, nfds_t n, int timeout);
static int vex_fd_ready(int fd, short events);
static int vex_wait_fd(int fd, short events);
static int vex_wait_fd_until(int fd, short events, int64_t time);
static int vex_took_too_long(void);
static int vex_input_came(int known, int64_t limit, int64_t *until, int *late);
static int vex_wait_until(int64_t time);
static int64_t vex_sleep_until(int64_t microseconds);
