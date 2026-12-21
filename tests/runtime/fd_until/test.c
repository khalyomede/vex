/* A task waiting on a descriptor with a limit (VEX_WAIT_FD_UNTIL), which no Vex program
   asks for yet: whichever comes first, the descriptor or the time, wakes it, and the other
   is cleared. The runtime is the one vexc wrote for main.vex, in main.c. */
#define main vex_program_main
#include "main.c"
#undef main

static int many_late = 0, many_read = 0;
/* A reader: waits for a byte on fd, at most limit milliseconds. */
typedef struct { vex_A_ExitCode base; const char *name; int fd, late; int64_t limit, until; } Reader;
static int reader_step(vex_Frame *f) {
  Reader *F = (Reader *)f;
  switch (f->state) {
  case 0:
    F->until = vex_sleep_until(F->limit);
    VEX_WAIT_FD_UNTIL(1, F->fd, POLLIN, F->until, F->late);
    char c = '?';
    if (!F->late && read(F->fd, &c, 1) != 1) c = '!';
    /* The many readers are only counted. */
    if (!F->name) {
      if (F->late) many_late++;
      else if (c == 'e') many_read++;
    } else if (F->late) printf("%s: nothing within %lld ms\n", F->name, (long long)F->limit);
    else printf("%s: read %c\n", F->name, c);
    F->base.result = 0;
    return VEX_DONE;
  }
  return VEX_DONE;
}
/* A writer: sleeps, then writes a byte to fd. */
typedef struct { vex_A_ExitCode base; int fd; char c; int64_t after, until; } Writer;
static int writer_step(vex_Frame *f) {
  Writer *F = (Writer *)f;
  switch (f->state) {
  case 0:
    F->until = vex_sleep_until(F->after);
    VEX_SLEEP(1, F->until);
    if (write(F->fd, &F->c, 1) != 1) printf("write failed\n");
    F->base.result = 0;
    return VEX_DONE;
  }
  return VEX_DONE;
}
static void no_cancel(vex_Frame *f) { (void)f; }

#define MANY 600
static vex_Task tasks[8 + 2 * MANY];
static int count = 0;
static void start(vex_Frame *f) {
  tasks[count] = (vex_Task){ .frame = f, .fd = -1, .until = -1 };
  vex_ready_push(&tasks[count++]);
}
static void reader(const char *name, int fd, int64_t limit) {
  Reader *r = vex_frame_new(sizeof *r, reader_step, no_cancel);
  r->name = name;
  r->fd = fd;
  r->limit = limit;
  start(&r->base.frame);
}
static void writer(int fd, char c, int64_t after) {
  Writer *w = vex_frame_new(sizeof *w, writer_step, no_cancel);
  w->fd = fd;
  w->c = c;
  w->after = after;
  start(&w->base.frame);
}

int main(void) {
  vex_leaks_start();
  vex_signals_start();
  int a[2], b[2], c[2], many[MANY][2];
  if (pipe(a) || pipe(b) || pipe(c)) return 2;
  /* Nothing comes: the time wins, and the byte written later is never waited for. */
  reader("a", a[0], 50);
  writer(a[1], 'x', 120);
  /* The byte comes first. */
  reader("b", b[0], 2000);
  writer(b[1], 'y', 30);
  /* Two tasks on one descriptor: the first gives up, the second reads. */
  reader("c1", c[0], 40);
  reader("c2", c[0], 2000);
  writer(c[1], 'z', 80);
  /* Many descriptors, past FD_SETSIZE (1024) in all: half get a byte at once, half give up. */
  for (int i = 0; i < MANY; i++) {
    if (pipe(many[i])) return 2;
    reader(0, many[i][0], 150);
    if (i % 2 == 0) writer(many[i][1], 'e', 0);
  }
  vex_loop();
  int ended = 1;
  for (int i = 0; i < count; i++) {
    if (!tasks[i].ended) ended = 0;
    vex_free(tasks[i].frame);
  }
  printf("of %d readers on descriptors of their own: %d read, %d gave up\n", MANY, many_read, many_late);
  printf("every task ended: %s\n", ended ? "yes" : "no");
  printf("tasks still waiting on a descriptor: %d, on a time: %zu\n", vex_fd_waiting, vex_timers.length);
  return 0;
}
