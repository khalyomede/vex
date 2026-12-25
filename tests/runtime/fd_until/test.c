/* A task waiting on a descriptor with a limit (VEX_WAIT_FD_UNTIL), which no Vex program
   asks for yet: whichever comes first, the descriptor or the time, wakes it, and the other
   is cleared. The runtime is the one vexc wrote for main.vex, in main.c.

   The lines tell in which order things came, by times a few milliseconds apart. A busy
   machine may pause the program for longer, and what was due meanwhile then comes at once,
   in another order. So it all runs again while only the order is wrong, 50 times at most:
   once without such a pause is enough, and a loop that wakes tasks in a wrong order never
   passes. What each reader got must be right every time, whatever the pauses: those that
   must get a byte have a limit far away, and every time is counted from the same start. */
#define main vex_program_main
#include "main.c"
#undef main

static int many_late, many_read;
/* What the readers with a name say, in the order it came. */
static char said[8][64];
static int said_count;
/* When the tasks of this run started. */
static int64_t begun;
static int64_t due(int64_t milliseconds) { return begun + milliseconds * 1000; }
/* A reader: waits for a byte on fd, at most limit milliseconds. */
typedef struct { vex_A_ExitCode base; const char *name; int fd, late; int64_t limit, until; } Reader;
static int reader_step(vex_Frame *f) {
  Reader *F = (Reader *)f;
  switch (f->state) {
  case 0:
    F->until = due(F->limit);
    VEX_WAIT_FD_UNTIL(1, F->fd, POLLIN, F->until, F->late);
    char c = '?';
    if (!F->late && read(F->fd, &c, 1) != 1) c = '!';
    /* The many readers are only counted. */
    if (!F->name) {
      if (F->late) many_late++;
      else if (c == 'e') many_read++;
    } else if (F->late) snprintf(said[said_count++], sizeof said[0], "%s: nothing within %lld ms", F->name, (long long)F->limit);
    else snprintf(said[said_count++], sizeof said[0], "%s: read %c", F->name, c);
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
    F->until = due(F->after);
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
  tasks[count] = (vex_Task){ .frame = f };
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

/* Far more than any pause: only for a reader that gets its byte before. */
#define FAR 60000

static void run(void) {
  int a[2], b[2], c[2], many[MANY][2];
  count = many_late = many_read = said_count = 0;
  if (pipe(a) || pipe(b) || pipe(c)) exit(2);
  for (int i = 0; i < MANY; i++)
    if (pipe(many[i])) exit(2);
  begun = vex_now();
  /* Nothing comes: the time wins, and the byte written later is never waited for. */
  reader("a", a[0], 50);
  writer(a[1], 'x', 120);
  /* The byte comes first. */
  reader("b", b[0], FAR);
  writer(b[1], 'y', 20);
  /* Two tasks on one descriptor: the first gives up, the second reads. */
  reader("c1", c[0], 40);
  reader("c2", c[0], FAR);
  writer(c[1], 'z', 80);
  /* Many descriptors, past FD_SETSIZE (1024) in all: half get a byte at once, half give up. */
  for (int i = 0; i < MANY; i++) {
    reader(0, many[i][0], i % 2 == 0 ? FAR : 150);
    if (i % 2 == 0) writer(many[i][1], 'e', 0);
  }
  vex_loop();
  int *ends[] = { a, b, c };
  for (int i = 0; i < 3 + MANY; i++) {
    int *p = i < 3 ? ends[i] : many[i - 3];
    close(p[0]);
    close(p[1]);
  }
}

/* The lines, in the order of a run without a pause. */
static const char *expected[] = { "b: read y", "c1: nothing within 40 ms", "a: nothing within 50 ms", "c2: read z" };
#define LINES ((int)(sizeof expected / sizeof *expected))

/* Whether the lines are the expected ones, only in another order. */
static int only_the_order_is_wrong(void) {
  int in_place = 0;
  if (said_count != LINES) return 0;
  for (int i = 0; i < LINES; i++) {
    int found = 0;
    for (int j = 0; j < LINES; j++) found |= strcmp(said[j], expected[i]) == 0;
    if (!found) return 0;
    in_place += strcmp(said[i], expected[i]) == 0;
  }
  return in_place < LINES;
}

int main(void) {
  vex_leaks_start();
  vex_signals_start();
  int ended = 1, right = 1;
  for (int tries = 0; tries < 50; tries++) {
    run();
    for (int i = 0; i < count; i++) {
      if (!vex_task_ended(&tasks[i])) ended = 0;
      vex_free(tasks[i].frame);
    }
    right = many_read == MANY / 2 && many_late == MANY / 2 && ended && !vex_fd_waiting && !vex_timers.length;
    if (!right || !only_the_order_is_wrong()) break;
  }
  for (int i = 0; i < said_count; i++) puts(said[i]);
  printf("of %d readers on descriptors of their own: %d read, %d gave up\n", MANY, many_read, many_late);
  printf("every task ended: %s\n", ended ? "yes" : "no");
  printf("tasks still waiting on a descriptor: %d, on a time: %zu\n", vex_fd_waiting, vex_timers.length);
  return 0;
}
