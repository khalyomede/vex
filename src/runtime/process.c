/* The program as the system sees it: how many values it left alive (VEX_LEAKS), the signals
   that stop it, the files it has open, and its stack, which may be full.
   Needs: clock.c (the pipe a signal writes to), memory.c (the count of values). */
#include "check/event_loop.h"

/* With VEX_LEAKS set to a file, the program writes there how many values it left alive,
   then the most it held at once. */
static const char *vex_leaks_file = 0;
__attribute__((cold)) static void vex_leaks_report(void) {
  FILE *f = fopen(vex_leaks_file, "w");
  if (!f) return;
  fprintf(f, "%lld\n%lld\n", (long long)vex_live, (long long)vex_live_peak);
  fclose(f);
}
static void vex_leaks_start(void) {
  vex_leaks_file = getenv("VEX_LEAKS");
  if (vex_leaks_file && *vex_leaks_file) atexit(vex_leaks_report);
}
/* Stopping: SIGINT (Ctrl-C), SIGTERM or SIGHUP only records the signal in vex_stop and
   writes a byte to a pipe the loop also watches (vex_wake), so a task waiting for input
   or a time wakes. A pipe rather than signalfd(2) or EVFILT_SIGNAL: the same on every
   back end, poll(2) included, and the signals stay unblocked, so a program started from
   Vex later gets them as usual. The loop then runs no task further: every one stops where it is, at an await,
   and vex_cancel_task frees what it holds. The handlers go back to the default action
   first, so a second signal ends the program at once. A signal ignored when the program
   started, like SIGHUP under nohup or SIGINT for a job started with &, stays ignored. */
static int vex_caught[3] = { 0, 0, 0 };
__attribute__((cold)) static void vex_on_signal(int sig) {
  int saved = errno;
  struct sigaction d;
  memset(&d, 0, sizeof d);
  d.sa_handler = SIG_DFL;
  for (int i = 0; i < 3; i++)
    if (vex_caught[i]) sigaction(vex_stop_signals[i], &d, 0);
  if (vex_draining > 0) vex_signal = sig;
  else vex_stop = sig;
  char byte = 0;
  if (write(vex_wake[1], &byte, 1) < 0) {}
  errno = saved;
}
/* stdin, stdout and stderr, when the program starts with some closed: the next descriptor
   opened would take their place, like a file that would then receive what the program
   prints. /dev/null takes it instead, opened the wrong way around, so reading or writing it
   fails with EBADF, as when it is closed. open gives the lowest one free, so each its own. */
static void vex_standard_files_start(void) {
  for (int fd = STDIN_FILENO; fd <= STDERR_FILENO; fd++)
    if (fcntl(fd, F_GETFD) < 0 && open("/dev/null", fd == STDIN_FILENO ? O_WRONLY : O_RDONLY) < 0) return;
}
/* Open files: the soft limit goes up to the hard one when a program starts, like Go and
   nginx do, so a server holds as many connections as the system lets it rather than 1024
   (Linux) or 256 (macOS). macOS refuses a limit above OPEN_MAX for some hard limits. */
static void vex_open_files_start(void) {
  struct rlimit r;
  if (getrlimit(RLIMIT_NOFILE, &r) != 0 || r.rlim_cur >= r.rlim_max) return;
  rlim_t was = r.rlim_cur;
  r.rlim_cur = r.rlim_max;
  if (setrlimit(RLIMIT_NOFILE, &r) == 0) return;
#ifdef OPEN_MAX
  if (r.rlim_max > OPEN_MAX && was < OPEN_MAX) {
    r.rlim_cur = OPEN_MAX;
    setrlimit(RLIMIT_NOFILE, &r);
  }
#else
  (void)was;
#endif
}
static void vex_signals_start(void) {
  if (pipe(vex_wake) < 0) return;
  for (int i = 0; i < 2; i++) vex_nonblocking(vex_wake[i]);
  struct sigaction a, old;
  memset(&a, 0, sizeof a);
  a.sa_handler = vex_on_signal;
  vex_stop_signal_set(&a.sa_mask);
  for (int i = 0; i < 3; i++) {
    if (sigaction(vex_stop_signals[i], 0, &old) == 0 && old.sa_handler == SIG_IGN) continue;
    vex_caught[i] = 1;
    sigaction(vex_stop_signals[i], &a, 0);
  }
}
/* Functions calling each other too deeply: the program's one stack is full, and the system
   sends SIGSEGV, or SIGBUS on some. The program then says so and exits with 2, like with
   vexc --run, instead of crashing. The handler runs on a small stack of its own, since no
   room is left on the other, and frees nothing: the program stopped in the middle of a
   function. Only an address where the stack grows counts, from vex_stack_low to
   vex_stack_high; any other is a bug in vexc, left to what handled the signal before. */
static char vex_fault_stack[65536];
static uintptr_t vex_stack_low = 0, vex_stack_high = 0;
static const int vex_fault_signals[2] = { SIGSEGV, SIGBUS };
static struct sigaction vex_fault_before[2];
__attribute__((cold)) static void vex_on_fault(int sig, siginfo_t *info, void *context) {
  (void)context;
  uintptr_t at = (uintptr_t)info->si_addr;
  /* On Linux, a signal sent by kill(1) has a code of 0 or less, and no address. */
  if (info->si_code > 0 && at >= vex_stack_low && at < vex_stack_high) {
    static const char message[] = "The program called itself too deeply, and stopped.\n";
    if (write(STDERR_FILENO, message, sizeof message - 1) < 0) {}
    _exit(2);
  }
  /* Raised again, and not only left to fail again: a signal sent by kill(1) would not, and
     macOS does not tell the two apart. */
  for (int i = 0; i < 2; i++) sigaction(vex_fault_signals[i], &vex_fault_before[i], 0);
  raise(sig);
}
static void vex_stack_start(void) {
  /* A call may need more than what is left: up to a megabyte past the limit counts too. */
  const uintptr_t past = 1 << 20;
  uintptr_t here = (uintptr_t)__builtin_frame_address(0);
  struct rlimit r;
  if (getrlimit(RLIMIT_STACK, &r) != 0) return;
  vex_stack_high = here;
  vex_stack_low = r.rlim_cur == RLIM_INFINITY || r.rlim_cur >= here - 2 * past ? past : here - (uintptr_t)r.rlim_cur - past;
  stack_t own;
  memset(&own, 0, sizeof own);
  own.ss_sp = vex_fault_stack;
  own.ss_size = sizeof vex_fault_stack;
  if (sigaltstack(&own, 0) != 0) return;
  struct sigaction a;
  memset(&a, 0, sizeof a);
  a.sa_sigaction = vex_on_fault;
  a.sa_flags = SA_SIGINFO | SA_ONSTACK;
  sigemptyset(&a.sa_mask);
  for (int i = 0; i < 2; i++) sigaction(vex_fault_signals[i], &a, &vex_fault_before[i]);
}
/* The program starts, before its first task. */
static void vex_start(void) {
  /* A closed pipe, or connection, must become Result.Error, not kill the program: no write
     says so again. */
  signal(SIGPIPE, SIG_IGN);
  vex_standard_files_start();
  vex_stack_start();
  vex_leaks_start();
  vex_signals_start();
  vex_open_files_start();
}
/* The program was stopped: what is left was freed, so it ends by the signal itself, as
   shells expect (130 for SIGINT, 143 for SIGTERM, 129 for SIGHUP). */
__attribute__((cold)) static void vex_stopped(void) {
  if (vex_leaks_file && *vex_leaks_file) vex_leaks_report();
  sigset_t set;
  sigemptyset(&set);
  sigaddset(&set, (int)vex_stop);
  sigprocmask(SIG_UNBLOCK, &set, 0);
  signal((int)vex_stop, SIG_DFL);
  raise((int)vex_stop);
  _exit(128 + (int)vex_stop);
}
