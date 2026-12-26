/* The tasks waiting on one descriptor, to read, to write, or for either: whichever leaves,
   the first, the last or one between them, those left are woken in the order they came.
   No time counts here: the descriptor is said to be ready. The runtime is the one vexc
   wrote for main.vex, in main.c. */
#define main vex_program_main
#include "main.c"
#undef main

static vex_Task tasks[6];
static int fd;
static void wait_for(int task, short events) {
  vex_running = &tasks[task];
  vex_wait_fd(fd, events);
  vex_running = 0;
}
static void all_wait(short events) {
  for (int i = 0; i < 6; i++) wait_for(i, events);
}
static void leaves(int task) { vex_task_leave(&tasks[task]); }
/* fd is ready: who goes on. */
static void ready(const char *what, int in, int out) {
  vex_fd_woke(fd, in, out);
  printf("%s:", what);
  for (size_t i = 0; i < vex_woken.length; i++) printf(" %d", (int)(vex_woken.items[i].task - tasks));
  printf(", %d still waiting\n", vex_fd_waiting);
  vex_woken.length = 0;
}

int main(void) {
  int pair[2];
  vex_leaks_start();
  vex_signals_start();
  if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) return 2;
  fd = pair[0];
  all_wait(POLLIN);
  ready("all of them", 1, 0);
  all_wait(POLLOUT);
  leaves(0);
  ready("without the first", 0, 1);
  all_wait(POLLIN | POLLOUT);
  leaves(5);
  ready("without the last", 1, 0);
  all_wait(POLLIN);
  leaves(2);
  leaves(3);
  ready("without two between them", 1, 0);
  all_wait(POLLIN);
  for (int i = 5; i > 0; i--) leaves(i);
  wait_for(3, POLLIN);
  ready("one left, then another one", 1, 0);
  all_wait(POLLIN);
  for (int i = 0; i < 6; i++) leaves(i);
  ready("none left", 1, 1);
  wait_for(0, POLLIN);
  wait_for(1, POLLOUT);
  wait_for(2, POLLIN | POLLOUT);
  wait_for(3, POLLOUT);
  wait_for(4, POLLIN);
  ready("ready to read", 1, 0);
  ready("then to write", 0, 1);
  printf("descriptors given to poll(2): %zu, times: %zu\n", vex_polled.length, vex_timers.length);
  /* A table as long as the highest descriptor has one for each. */
  printf("a descriptor takes %zu bytes\n", sizeof(vex_FdWaits));
  vex_io_end();
  close(pair[0]);
  close(pair[1]);
  return 0;
}
