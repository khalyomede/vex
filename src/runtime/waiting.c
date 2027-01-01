/* What tasks wait for, a time or a descriptor, and waking them when it comes.
   Needs: tasks.c, clock.c, out_of_memory.c. A task on a channel leaves it with channels.c. */
#include "tasks.c"

/* Waiting. A waiting task is in up to two places, never in a list of every waiting task,
   so a round of the loop costs what woke, not what waits:
   - in vex_timers, a heap ordered by time, then by when it started waiting: one waiting
     for a descriptor with no limit is there too, with INT64_MAX. One whose time is over
     already, like with a limit of 0, only lets the others go first, so it is in a heap
     apart, vex_yields: it goes on once no task is ready, whatever time that takes, or it
     would do so sooner or later on a slow machine than on a fast one;
   - with a descriptor, in that descriptor's list of tasks waiting to read, to write, or
     for either (vex_fds, indexed by the descriptor); with a channel, in the channel's.
     A descriptor's list goes round: vex_fds only keeps its last task, whose next one is
     the first, since most descriptors have one task waiting, or none, and a server with
     ten thousand connections has as many of them.
   The kernel is told which descriptors have tasks waiting, and for what, once per wait,
   by the back end chosen while compiling the C: epoll(7) on Linux, kqueue(2) on macOS and
   the BSDs, both one-shot, so a descriptor stops being watched once it woke its tasks.
   Elsewhere, or with VEX_USE_POLL defined, poll(2) is given every descriptor with tasks
   waiting, at each round. A descriptor the back end refuses (a regular file or /dev/null
   on Linux, /dev/null on macOS), or one whose other side it does not see leaving (see
   vex_named_pipe), is given to poll(2) the same way, with the back end's own descriptor
   among them, while tasks wait on it.
   Whichever comes first, the descriptor or the time, wakes the task, and the other is
   cleared: a task woken by its time has timed_out set and no longer waits on its
   descriptor, nor on its channel. Nothing is allocated for a wait, so nothing is freed
   twice. The tasks woken in a round go on in the order they started waiting, those whose
   limit on a channel is over last.
   A signal stopping the program writes to vex_wake, which the back end always watches. */
#define VEX_IN 1
#define VEX_OUT 2
typedef struct {
  vex_Task *in, *out, *both;           /* the last task waiting to read, to write, or for either */
  uint32_t polled_at;                  /* its place in vex_polled, from 1, or 0 */
  unsigned char armed, added, polled;  /* what the back end watches it for, whether it knows it, and whether poll(2) watches it instead */
} vex_FdWaits;
static struct { vex_FdWaits *items; int size; } vex_fds;
static int vex_fd_waiting = 0;
static struct { int *items; size_t length, size; } vex_polled;
/* Each with its task's time and when it started waiting, counted in waits: the task holds
   neither, and ordering reads no task. */
typedef struct { int64_t until; uint64_t since; vex_Task *task; } vex_Timer;
typedef struct { vex_Timer *items; size_t length, size; } vex_Timers;
static vex_Timers vex_timers, vex_yields; /* in vex_yields, the time is counted in vex_looks */
static int64_t vex_looks = 0; /* how many times the loop looked while tasks were ready */
static struct { struct { vex_Task *task; uint64_t order; } *items; size_t length, size; } vex_woken;
static struct pollfd *vex_pollfds = 0;
static size_t vex_pollfds_size = 0;
static uint64_t vex_waits = 0;
static int vex_io = -1, vex_io_opened = 0;
static int vex_timer_before(const vex_Timer *a, const vex_Timer *b) {
  return a->until < b->until || (a->until == b->until && a->since < b->since);
}
/* Written once for both heaps, and compiled once for each: a switch between two tasks adds
   a time and removes it, so a heap known only while running would show. */
#define VEX_FOR_EACH_HEAP static inline __attribute__((always_inline))
VEX_FOR_EACH_HEAP void vex_timer_put(vex_Timers *h, size_t i, vex_Timer t) {
  h->items[i] = t;
  t.task->timer_at = (uint32_t)i * 2 + (h == &vex_yields);
}
VEX_FOR_EACH_HEAP void vex_timer_up(vex_Timers *h, size_t i) {
  vex_Timer t = h->items[i];
  while (i > 1 && vex_timer_before(&t, &h->items[i / 2])) {
    vex_timer_put(h, i, h->items[i / 2]);
    i /= 2;
  }
  vex_timer_put(h, i, t);
}
VEX_FOR_EACH_HEAP void vex_timer_down(vex_Timers *h, size_t i) {
  vex_Timer t = h->items[i];
  for (;;) {
    size_t c = 2 * i;
    if (c > h->length) break;
    if (c < h->length && vex_timer_before(&h->items[c + 1], &h->items[c])) c++;
    if (!vex_timer_before(&h->items[c], &t)) break;
    vex_timer_put(h, i, h->items[c]);
    i = c;
  }
  vex_timer_put(h, i, t);
}
VEX_FOR_EACH_HEAP void vex_timer_in(vex_Timers *h, vex_Task *t, int64_t until) {
  /* A place has 31 bits: so many tasks would need hundreds of gigabytes. */
  if (h->length >= UINT32_MAX / 2 - 1) vex_out_of_memory();
  h->items = vex_grow(h->items, &h->size, h->length + 2, 16, sizeof *h->items);
  h->items[++h->length] = (vex_Timer){ until, vex_waits++, t };
  t->timed_out = 0;
  vex_timer_up(h, h->length);
}
/* Gives when it started waiting. */
VEX_FOR_EACH_HEAP uint64_t vex_timer_out(vex_Timers *h, vex_Task *t) {
  size_t i = t->timer_at / 2;
  uint64_t since = h->items[i].since;
  t->timer_at = 0;
  vex_Timer last = h->items[h->length--];
  if (i > h->length) return since;
  vex_timer_put(h, i, last);
  vex_timer_up(h, i);
  vex_timer_down(h, last.task->timer_at / 2);
  return since;
}
__attribute__((noinline)) static void vex_yield_add(vex_Task *t) { vex_timer_in(&vex_yields, t, vex_looks); }
__attribute__((noinline)) static uint64_t vex_yield_remove(vex_Task *t) { return vex_timer_out(&vex_yields, t); }
static void vex_timer_add(vex_Task *t, int64_t until) {
  if (until <= vex_clock) vex_yield_add(t);
  else vex_timer_in(&vex_timers, t, until);
}
static uint64_t vex_timer_remove(vex_Task *t) {
  if (!t->timer_at) return 0;
  return t->timer_at & 1 ? vex_yield_remove(t) : vex_timer_out(&vex_timers, t);
}
/* The back end: opened at the first wait on a descriptor. vex_io stays -1 when there is
   none, or it could not be opened: every descriptor is then given to poll(2). */
__attribute__((cold)) static void vex_io_open(void) {
  if (vex_io_opened) return;
  vex_io_opened = 1;
#if defined(VEX_EPOLL)
  vex_io = epoll_create1(EPOLL_CLOEXEC);
  struct epoll_event e = { .events = EPOLLIN, .data.fd = vex_wake[0] };
  if (vex_io >= 0 && vex_wake[0] >= 0 && epoll_ctl(vex_io, EPOLL_CTL_ADD, vex_wake[0], &e) < 0) {
    close(vex_io);
    vex_io = -1;
  }
#elif defined(VEX_KQUEUE)
  vex_io = kqueue();
  if (vex_io >= 0) fcntl(vex_io, F_SETFD, FD_CLOEXEC);
  struct kevent e;
  EV_SET(&e, vex_wake[0], EVFILT_READ, EV_ADD, 0, 0, 0);
  if (vex_io >= 0 && vex_wake[0] >= 0 && kevent(vex_io, &e, 1, 0, 0, 0) < 0) {
    close(vex_io);
    vex_io = -1;
  }
#endif
}
/* Tells the back end what fd is watched for (VEX_IN, VEX_OUT, both or nothing) from now
   on: -1 when it refuses the descriptor. */
static int vex_io_watch(int fd, vex_FdWaits *w, int want) {
  vex_io_open();
  if (want == w->armed) return 0;
  if (vex_io < 0 || vex_named_pipe(fd)) return -1;
#if defined(VEX_EPOLL)
  if (!want) {
    epoll_ctl(vex_io, EPOLL_CTL_DEL, fd, 0);
    w->added = w->armed = 0;
    return 0;
  }
  struct epoll_event e = { .events = EPOLLONESHOT | (want & VEX_IN ? EPOLLIN : 0) | (want & VEX_OUT ? EPOLLOUT : 0), .data.fd = fd };
  int op = w->added ? EPOLL_CTL_MOD : EPOLL_CTL_ADD;
  /* The descriptor may have been closed and opened again since: the kernel then forgot
     it, or still knows it. */
  if (epoll_ctl(vex_io, op, fd, &e) < 0) {
    if (errno == ENOENT) op = EPOLL_CTL_ADD;
    else if (errno == EEXIST) op = EPOLL_CTL_MOD;
    else return -1;
    if (epoll_ctl(vex_io, op, fd, &e) < 0) return -1;
  }
  w->added = 1;
  w->armed = want;
  return 0;
#elif defined(VEX_KQUEUE)
  static const short filters[2] = { EVFILT_READ, EVFILT_WRITE };
  for (int i = 0; i < 2; i++) {
    int bit = i ? VEX_OUT : VEX_IN;
    struct kevent e;
    if ((want & bit) && !(w->armed & bit)) {
      EV_SET(&e, fd, filters[i], EV_ADD | EV_ONESHOT, 0, 0, 0);
      if (kevent(vex_io, &e, 1, 0, 0, 0) < 0) return -1;
      w->armed |= bit;
    } else if (!(want & bit) && (w->armed & bit)) {
      EV_SET(&e, fd, filters[i], EV_DELETE, 0, 0, 0);
      kevent(vex_io, &e, 1, 0, 0, 0);
      w->armed &= ~bit;
    }
  }
  return 0;
#else
  (void)fd;
  (void)w;
  (void)want;
  return -1;
#endif
}
/* Once the tasks waiting on fd changed: the back end, or poll(2), watches it for them. */
static void vex_fd_update(int fd) {
  vex_FdWaits *w = &vex_fds.items[fd];
  int want = (w->in || w->both ? VEX_IN : 0) | (w->out || w->both ? VEX_OUT : 0);
  if (!w->polled && vex_io_watch(fd, w, want) < 0) w->polled = 1;
  if (!w->polled) return;
  if (want && !w->polled_at) {
    vex_polled.items = vex_grow(vex_polled.items, &vex_polled.size, vex_polled.length + 1, 16, sizeof *vex_polled.items);
    vex_polled.items[vex_polled.length++] = fd;
    w->polled_at = (uint32_t)vex_polled.length;
  } else if (!want && w->polled_at) {
    int moved = vex_polled.items[--vex_polled.length];
    vex_polled.items[w->polled_at - 1] = moved;
    vex_fds.items[moved].polled_at = w->polled_at;
    w->polled_at = 0;
    w->polled = 0;
    vex_io_watch(fd, w, 0);
  }
}
/* The last task of the list t waits in. */
static vex_Task **vex_fd_list(vex_Task *t) {
  vex_FdWaits *w = &vex_fds.items[t->on.fd];
  return t->place == VEX_TO_READ ? &w->in : t->place == VEX_TO_WRITE ? &w->out : &w->both;
}
static void vex_fd_add(vex_Task *t, int fd, short events) {
  if (fd >= vex_fds.size) {
    size_t size = (size_t)vex_fds.size;
    vex_fds.items = vex_grow(vex_fds.items, &size, (size_t)fd + 1, 16, sizeof *vex_fds.items);
    memset(vex_fds.items + vex_fds.size, 0, (size - (size_t)vex_fds.size) * sizeof *vex_fds.items);
    vex_fds.size = (int)size;
  }
  t->place = !(events & POLLOUT) ? VEX_TO_READ : !(events & POLLIN) ? VEX_TO_WRITE : VEX_TO_READ_OR_WRITE;
  t->on.fd = fd;
  vex_Task **last = vex_fd_list(t);
  t->prev = *last ? *last : t;
  t->next = *last ? (*last)->next : t;
  t->prev->next = t->next->prev = t;
  *last = t;
  vex_fd_waiting++;
  vex_fd_update(fd);
}
static void vex_fd_remove(vex_Task *t) {
  vex_Task **last = vex_fd_list(t);
  t->prev->next = t->next;
  t->next->prev = t->prev;
  if (*last == t) *last = t->prev == t ? 0 : t->prev;
  t->place = VEX_NOWHERE;
  vex_fd_waiting--;
}
/* A task that stopped waiting goes on in this round, by order: when it started waiting. */
static void vex_woke(vex_Task *t, uint64_t order) {
  vex_woken.items = vex_grow(vex_woken.items, &vex_woken.size, vex_woken.length + 1, 16, sizeof *vex_woken.items);
  vex_woken.items[vex_woken.length].task = t;
  vex_woken.items[vex_woken.length++].order = order;
}
/* fd is ready, for reading or writing: the tasks waiting on it for that go on. */
static void vex_fd_woke(int fd, int in, int out) {
  if (fd < 0 || fd >= vex_fds.size) return;
  vex_FdWaits *w = &vex_fds.items[fd];
  while (in && w->in) {
    vex_Task *t = w->in->next;
    vex_fd_remove(t);
    vex_woke(t, vex_timer_remove(t));
  }
  while (out && w->out) {
    vex_Task *t = w->out->next;
    vex_fd_remove(t);
    vex_woke(t, vex_timer_remove(t));
  }
  while ((in || out) && w->both) {
    vex_Task *t = w->both->next;
    vex_fd_remove(t);
    vex_woke(t, vex_timer_remove(t));
  }
  vex_fd_update(fd);
}
/* A task leaves its place, and vex_timers: gives when it started waiting. One taken off a
   channel is woken, to take what came there. */
static void vex_chan_leave(vex_Task *t);
static uint64_t vex_task_leave(vex_Task *t) {
  int place = t->place, fd = t->on.fd;
  if (place == VEX_READY) vex_list_remove(&vex_ready.first, &vex_ready.last, t);
  else if (place >= VEX_TO_READ && place <= VEX_TO_READ_OR_WRITE) {
    vex_fd_remove(t);
    vex_fd_update(fd);
  } else if (place == VEX_TO_RECEIVE || place == VEX_TO_SEND) vex_chan_leave(t);
  t->place = VEX_NOWHERE;
  return vex_timer_remove(t);
}
/* What a waiting task waits for came: it goes on, after the tasks ready before it. */
static void vex_go_on(vex_Task *t) {
  vex_task_leave(t);
  vex_ready_push(t);
}
/* The first task in vex_timers, or vex_yields, whose time came: it goes on, and no longer waits for its
   descriptor, its channel or its task. Those whose limit on a channel is over go on last. */
static void vex_timer_over(vex_Task *t) {
  int place = t->place;
  uint64_t since = vex_task_leave(t);
  t->timed_out = place != VEX_NOWHERE;
  vex_woke(t, since | (place == VEX_TO_RECEIVE || place == VEX_TO_SEND ? UINT64_C(1) << 63 : 0));
}
/* Reads what the back end says is ready, waiting at most timeout milliseconds (-1: until
   something is). */
static void vex_io_events(int timeout) {
#if defined(VEX_EPOLL)
  struct epoll_event events[256];
  int n;
  while ((n = epoll_wait(vex_io, events, 256, timeout)) < 0)
    if (errno != EINTR || vex_stop || vex_signal) return;
  for (int i = 0; i < n; i++) {
    int fd = events[i].data.fd;
    if (fd == vex_wake[0] || fd < 0 || fd >= vex_fds.size) continue;
    uint32_t e = events[i].events;
    /* One-shot: the descriptor is no longer watched, until vex_fd_update asks again. */
    vex_fds.items[fd].armed = 0;
    vex_fd_woke(fd, (e & (EPOLLIN | EPOLLERR | EPOLLHUP)) != 0, (e & (EPOLLOUT | EPOLLERR | EPOLLHUP)) != 0);
  }
#elif defined(VEX_KQUEUE)
  struct kevent events[256];
  struct timespec limit = { timeout / 1000, (long)(timeout % 1000) * 1000000 };
  int n;
  while ((n = kevent(vex_io, 0, 0, events, 256, timeout < 0 ? 0 : &limit)) < 0)
    if (errno != EINTR || vex_stop || vex_signal) return;
  for (int i = 0; i < n; i++) {
    int fd = (int)events[i].ident;
    if (fd == vex_wake[0] || fd < 0 || fd >= vex_fds.size) continue;
    int bit = events[i].filter == EVFILT_WRITE ? VEX_OUT : VEX_IN;
    vex_fds.items[fd].armed &= ~bit;
    vex_fd_woke(fd, bit == VEX_IN, bit == VEX_OUT);
  }
#else
  (void)timeout;
#endif
}
/* Waits at most timeout milliseconds for a descriptor some task waits on, or the signal
   pipe, and wakes the tasks waiting on those that are ready. */
static void vex_io_wait(int timeout) {
  vex_io_open();
  if (vex_io >= 0 && !vex_polled.length) {
    vex_io_events(timeout);
    return;
  }
  /* poll(2): each descriptor the back end refused, then the back end's own descriptor,
     or the signal pipe when there is no back end. */
  size_t n = vex_polled.length;
  vex_pollfds = vex_grow(vex_pollfds, &vex_pollfds_size, n + 1, 16, sizeof *vex_pollfds);
  for (size_t i = 0; i < n; i++) {
    vex_FdWaits *w = &vex_fds.items[vex_polled.items[i]];
    vex_pollfds[i] = (struct pollfd){ vex_polled.items[i], (short)((w->in || w->both ? POLLIN : 0) | (w->out || w->both ? POLLOUT : 0)), 0 };
  }
  vex_pollfds[n] = (struct pollfd){ vex_io >= 0 ? vex_io : vex_wake[0], POLLIN, 0 };
  while (vex_poll(vex_pollfds, (nfds_t)n + 1, timeout) < 0)
    if (errno != EINTR || vex_stop || vex_signal) return;
  for (size_t i = 0; i < n; i++) {
    short r = vex_pollfds[i].revents;
    if (r) vex_fd_woke(vex_pollfds[i].fd, (r & ~POLLOUT) != 0, (r & ~POLLIN) != 0);
  }
  if (vex_io >= 0 && vex_pollfds[n].revents) vex_io_events(0);
}
/* The tasks woken in this round go to the ready queue, in the order they started
   waiting, those whose limit on a channel is over last. */
static int vex_woken_order(const void *a, const void *b) {
  uint64_t x = ((const __typeof__(*vex_woken.items) *)a)->order, y = ((const __typeof__(*vex_woken.items) *)b)->order;
  return x < y ? -1 : x > y;
}
static void vex_woken_go(void) {
  /* Times of the same length come in that order already. */
  for (size_t i = 1; i < vex_woken.length; i++)
    if (vex_woken.items[i].order < vex_woken.items[i - 1].order) {
      qsort(vex_woken.items, vex_woken.length, sizeof *vex_woken.items, vex_woken_order);
      break;
    }
  for (size_t i = 0; i < vex_woken.length; i++) vex_ready_push(vex_woken.items[i].task);
  vex_woken.length = 0;
}
/* The running task read more from fd than it needed, and the rest is kept for the next: the
   tasks waiting to read fd go on, since the system has nothing more to tell them. */
static void vex_fd_read_ahead(int fd) {
  if (fd >= vex_fds.size || !vex_fds.items[fd].in) return;
  vex_fd_woke(fd, 1, 0);
  vex_woken_go();
}
/* Once every task ended: what the loop kept is given back. */
static void vex_io_end(void) {
  if (vex_io >= 0) close(vex_io);
  vex_io = -1;
  vex_io_opened = 0;
  free(vex_fds.items);
  free(vex_polled.items);
  free(vex_timers.items);
  free(vex_yields.items);
  free(vex_woken.items);
  free(vex_pollfds);
  memset(&vex_fds, 0, sizeof vex_fds);
  memset(&vex_polled, 0, sizeof vex_polled);
  memset(&vex_timers, 0, sizeof vex_timers);
  memset(&vex_yields, 0, sizeof vex_yields);
  memset(&vex_woken, 0, sizeof vex_woken);
  vex_pollfds = 0;
  vex_pollfds_size = 0;
}
