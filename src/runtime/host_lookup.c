/* HTTP: finding the addresses of a host by its name, on threads.
   Needs: system.h, out_of_memory.c. */
#include "http_server.c"


/* Looking a name up: getaddrinfo(3) only gives back once the name servers answered, or took
   too long, so threads call it, the only ones of a program, and only for a name: an address
   written in numbers needs none. Such a thread touches no Vex value, whose counters have no
   locks, nor anything of the loop: only lookups, blocks of malloc(3) with their own copy of
   the name, under the lock of their queue. It takes the first one, looks it up, leaves what
   it found in it, then closes its end of the lookup's pipe, which wakes the tasks waiting
   on the other end; it ends once the queue is empty. Tasks wanting the same name at the same
   time share its lookup, but nothing is kept for later: the next one looks it up again.
   The last task to leave a lookup frees it, whether it connected, its limit is over or it
   was cancelled. Nothing can stop a thread inside getaddrinfo(3), so a lookup left while a
   thread has it is freed by that thread. */
#include <pthread.h>
#ifdef __GLIBC__
#include <malloc.h>
#endif
typedef struct vex_Lookup vex_Lookup;
struct vex_Lookup {
  /* The loop's own: its place in vex_lookups, how many tasks use it, and the end of the
     pipe they wait on, -1 until it is in the queue. */
  vex_Lookup *newer, *older;
  int users, fd;
  /* Under the queue's lock, once it is there. */
  int state, wake;
  vex_Lookup *before, *after;
  struct addrinfo *found;
  char host[];
};
enum { VEX_LOOKUP_WAITS, VEX_LOOKUP_RUNS, VEX_LOOKUP_ENDED, VEX_LOOKUP_LEFT };
/* As many names are looked up at once, at most: the others wait for their turn. */
#define VEX_LOOKUP_THREADS 64
static struct { pthread_mutex_t lock; vex_Lookup *first, *last; int threads; } vex_lookup_queue = { .lock = PTHREAD_MUTEX_INITIALIZER };
static vex_Lookup *vex_lookups = 0; /* those not known to have ended, the newest first */
/* The addresses of a host, in the order to try them, or 0. */
static struct addrinfo *vex_http_addresses(const char *host, int flags) {
  struct addrinfo hints, *found = 0;
  memset(&hints, 0, sizeof hints);
  hints.ai_family = AF_UNSPEC;
  hints.ai_socktype = SOCK_STREAM;
  hints.ai_flags = flags;
  return getaddrinfo(host, 0, &hints, &found) ? 0 : found;
}
static void vex_lookup_free(vex_Lookup *l) {
  if (l->found) freeaddrinfo(l->found);
  free(l);
}
static void vex_lookup_dequeue(vex_Lookup *l) {
  if (l->before) l->before->after = l->after;
  else vex_lookup_queue.first = l->after;
  if (l->after) l->after->before = l->before;
  else vex_lookup_queue.last = l->before;
}
static void *vex_lookup_run(void *none) {
  (void)none;
  pthread_mutex_lock(&vex_lookup_queue.lock);
  for (vex_Lookup *l; (l = vex_lookup_queue.first);) {
    vex_lookup_dequeue(l);
    l->state = VEX_LOOKUP_RUNS;
    pthread_mutex_unlock(&vex_lookup_queue.lock);
    struct addrinfo *found = vex_http_addresses(l->host, 0);
    pthread_mutex_lock(&vex_lookup_queue.lock);
    l->found = found;
    close(l->wake);
    if (l->state == VEX_LOOKUP_LEFT) vex_lookup_free(l);
    else l->state = VEX_LOOKUP_ENDED;
  }
  vex_lookup_queue.threads--;
  pthread_mutex_unlock(&vex_lookup_queue.lock);
  return 0;
}
/* A thread for the queue: 0 when the system has none left. Every signal is left to the
   loop's thread. The stack is as large as macOS gives, where glibc would reserve 8 MB. */
static int vex_lookup_thread(void) {
  pthread_t t;
  pthread_attr_t a;
  sigset_t all, before;
#ifdef __GLIBC__
  /* The threads allocate from the same place as the loop: glibc would give each a place of
     its own, of 2 MB where the system has huge pages. */
  static int shared = 0;
  if (!shared) mallopt(M_ARENA_MAX, 1);
  shared = 1;
#endif
  if (pthread_attr_init(&a) != 0) return 0;
  pthread_attr_setdetachstate(&a, PTHREAD_CREATE_DETACHED);
  pthread_attr_setstacksize(&a, 512 * 1024);
  sigfillset(&all);
  pthread_sigmask(SIG_SETMASK, &all, &before);
  int failed = pthread_create(&t, &a, vex_lookup_run, 0);
  pthread_sigmask(SIG_SETMASK, &before, 0);
  pthread_attr_destroy(&a);
  return !failed;
}
/* Puts a lookup in the queue: 0 when the system has no descriptor, or not one thread, for it. */
static int vex_lookup_start(vex_Lookup *l) {
  int ends[2];
  if (pipe(ends) < 0) return 0;
  for (int i = 0; i < 2; i++) fcntl(ends[i], F_SETFD, FD_CLOEXEC);
  pthread_mutex_lock(&vex_lookup_queue.lock);
  if (vex_lookup_queue.threads < VEX_LOOKUP_THREADS && vex_lookup_thread()) vex_lookup_queue.threads++;
  int started = vex_lookup_queue.threads > 0;
  if (started) {
    l->fd = ends[0];
    l->wake = ends[1];
    l->before = vex_lookup_queue.last;
    if (l->before) l->before->after = l;
    else vex_lookup_queue.first = l;
    vex_lookup_queue.last = l;
  }
  pthread_mutex_unlock(&vex_lookup_queue.lock);
  if (!started) {
    close(ends[0]);
    close(ends[1]);
  }
  return started;
}
/* The lookup of a host for one more task: the one others wait for, when it is among the
   last ones, which is enough for a crowd of requests to one host; or a new one. */
static vex_Lookup *vex_lookup_of(const char *host) {
  vex_Lookup *l = vex_lookups;
  for (int i = 0; l && i < 64; i++, l = l->older)
    if (strcmp(l->host, host) == 0) {
      l->users++;
      return l;
    }
  size_t n = strlen(host) + 1;
  l = vex_malloc(sizeof *l + n);
  memset(l, 0, sizeof *l);
  memcpy(l->host, host, n);
  l->users = 1;
  l->fd = -1;
  l->older = vex_lookups;
  if (l->older) l->older->newer = l;
  vex_lookups = l;
  return l;
}
/* No other task joins it from now on. */
static void vex_lookup_unlist(vex_Lookup *l) {
  if (l->newer) l->newer->older = l->older;
  else if (vex_lookups == l) vex_lookups = l->older;
  else return;
  if (l->older) l->older->newer = l->newer;
  l->newer = l->older = 0;
}
static int vex_lookup_ended(vex_Lookup *l) {
  pthread_mutex_lock(&vex_lookup_queue.lock);
  int ended = l->state == VEX_LOOKUP_ENDED;
  pthread_mutex_unlock(&vex_lookup_queue.lock);
  if (ended) vex_lookup_unlist(l);
  return ended;
}
static void vex_lookup_leave(vex_Lookup *l) {
  if (--l->users) return;
  vex_lookup_unlist(l);
  if (l->fd >= 0) {
    close(l->fd);
    pthread_mutex_lock(&vex_lookup_queue.lock);
    int state = l->state;
    if (state == VEX_LOOKUP_RUNS) l->state = VEX_LOOKUP_LEFT;
    else if (state == VEX_LOOKUP_WAITS) {
      vex_lookup_dequeue(l);
      close(l->wake);
    }
    pthread_mutex_unlock(&vex_lookup_queue.lock);
    if (state == VEX_LOOKUP_RUNS) return;
  }
  vex_lookup_free(l);
}
