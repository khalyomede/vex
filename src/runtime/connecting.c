/* HTTP: a client connecting to a host, trying each of its addresses.
   Needs: host_lookup.c, http_server.c (what every connection is set to), clock.c, tasks.c or
   one_task.c. */
#include "host_lookup.c"


/* Connecting: each address of the host is tried in order, the next one once the last one
   was refused, or did not answer within VEX_DIAL_SOON microseconds. Those before it may
   still answer, and the first that does is the connection. The task waits on the last one,
   so it sees that an older one answered after that time at most. */
#define VEX_DIAL_SOON 250000
#define VEX_DIAL_MOST 8
typedef struct {
  vex_Lookup *lookup;              /* what a name comes to, or 0 for an address in numbers */
  struct addrinfo *found, *next;   /* the addresses, its own without a lookup; the next to try */
  int open[VEX_DIAL_MOST], count;  /* the connections started, the oldest first */
  int port;
  int64_t until;
} vex_Dial;
static void vex_dial_start(vex_Dial *d, const char *host, int port, int64_t until) {
  d->port = port;
  d->until = until;
  d->found = d->next = vex_http_addresses(host, AI_NUMERICHOST);
  if (!d->found) d->lookup = vex_lookup_of(host);
}
/* Gives back all that it holds: nothing is left to do for one that ended. */
static void vex_dial_drop(vex_Dial *d) {
  while (d->count) close(d->open[--d->count]);
  if (d->lookup) vex_lookup_leave(d->lookup);
  else if (d->found) freeaddrinfo(d->found);
  d->lookup = 0;
  d->found = d->next = 0;
}
static int vex_dial_ended(vex_Dial *d, int *kind, int why) {
  vex_dial_drop(d);
  *kind = why;
  return VEX_DONE;
}
static int64_t vex_dial_within(vex_Dial *d, int64_t microseconds) {
  int64_t time = vex_now() + microseconds;
  return time < d->until ? time : d->until;
}
/* Starts connecting to an address: the descriptor, writable once connected or refused, or
   -1 when it is refused at once. */
static int vex_dial_try(const struct addrinfo *a, int port) {
  union { struct sockaddr any; struct sockaddr_in v4; struct sockaddr_in6 v6; } to;
  if (a->ai_addrlen > sizeof to || (a->ai_family != AF_INET && a->ai_family != AF_INET6)) return -1;
  memcpy(&to, a->ai_addr, a->ai_addrlen);
  if (a->ai_family == AF_INET) to.v4.sin_port = htons((uint16_t)port);
  else to.v6.sin6_port = htons((uint16_t)port);
  int fd = socket(a->ai_family, SOCK_STREAM, 0);
  if (fd < 0) return -1;
  vex_http_connection(fd);
  if (connect(fd, &to.any, a->ai_addrlen) == 0 || errno == EINPROGRESS || errno == EINTR) return fd;
  close(fd);
  return -1;
}
static void vex_dial_forget(vex_Dial *d, int i) {
  d->count--;
  memmove(d->open + i, d->open + i + 1, (size_t)(d->count - i) * sizeof *d->open);
}
/* Goes on connecting: VEX_WAIT, or VEX_DONE, with the connection in *fd and *kind 0, or
   with the kind of the error in *kind. */
static int vex_dial_step(vex_Dial *d, int *fd, int *kind) {
  int late = vex_took_too_long(), refused = 0;
  if (!d->found) {
    vex_Lookup *l = d->lookup;
    if (l->fd < 0 && !vex_lookup_start(l)) {
      /* Out of descriptors or threads: it tries again a little later, like a server. */
      if (vex_now() >= d->until) return vex_dial_ended(d, kind, VEX_KIND_TimeoutError);
      return vex_wait_until(vex_dial_within(d, 20000));
    }
    if (!vex_lookup_ended(l)) {
      if (late) return vex_dial_ended(d, kind, VEX_KIND_TimeoutError);
      return vex_wait_fd_until(l->fd, POLLIN, d->until);
    }
    if (!l->found) return vex_dial_ended(d, kind, VEX_KIND_HostNotFoundError);
    d->found = d->next = l->found;
    late = 0;
  }
  for (int i = 0; i < d->count;) {
    int s = d->open[i], code = 0;
    socklen_t size = sizeof code;
    if (!vex_fd_ready(s, POLLOUT)) {
      i++;
      continue;
    }
    refused = i == d->count - 1;
    vex_dial_forget(d, i);
    if (getsockopt(s, SOL_SOCKET, SO_ERROR, &code, &size) == 0 && code == 0) {
      *fd = s;
      return vex_dial_ended(d, kind, 0);
    }
    close(s);
  }
  int over = late && vex_clock >= d->until;
  while (d->next && !over && (!d->count || refused || late)) {
    int s = vex_dial_try(d->next, d->port);
    d->next = d->next->ai_next;
    if (s < 0) continue;
    if (d->count == VEX_DIAL_MOST) {
      close(d->open[0]);
      vex_dial_forget(d, 0);
    }
    d->open[d->count++] = s;
    break;
  }
  if (over && (d->count || d->next)) return vex_dial_ended(d, kind, VEX_KIND_TimeoutError);
  if (!d->count) return vex_dial_ended(d, kind, VEX_KIND_ConnectionRefusedError);
  return vex_wait_fd_until(d->open[d->count - 1], POLLOUT, d->next || d->count > 1 ? vex_dial_within(d, VEX_DIAL_SOON) : d->until);
}
