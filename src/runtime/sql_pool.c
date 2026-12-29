/* The connections to a database that tasks share, for the types of src/library: SqlPool and
   SqlPlace, which programs do not see.
   Needs: tcp.c, channels.c (waiting in order), waiting.c, tasks.c, memory.c. */
#include "tcp.c"


/* A pool has so many places, each for one connection. A task takes a place, and leaves it once
   its query ended, with the connection to keep for the next one. The tasks that find none wait
   in the order they asked, and a place left goes to the first of them at once, so a new one
   cannot take it before.
   A place is a counted block: when its task is cancelled, it is released with what the task
   held, and what was asked on its connection may still go on, so this one is not kept.
   The tasks of a transaction take turns on its connection: turns, made of the place that the
   transaction took, is a pool of this one alone. It gives the connection as it is, open or not,
   and never another one: without it, the transaction ended. */
typedef struct { vex_TcpConnection connection; int64_t limit; } vex_SqlKept;
struct vex_SqlPoolCell {
  int64_t places, taken;  /* a place given to a task that waits stays taken */
  vex_SqlKept *kept;      /* the open connections that no task uses, the last one used at the end */
  int64_t length, room;
  struct vex_F_sql_take *first, *last;  /* the tasks waiting for a place */
  vex_Chan gate;
  enum { VEX_SQL_SHARED, VEX_SQL_TURNS, VEX_SQL_OVER } kind;
  vex_TcpConnection only;  /* the one of a transaction, until it is over */
  int64_t mark;            /* what the library says of a transaction: it only grows */
};
struct vex_SqlPlaceCell { vex_SqlPool pool; vex_TcpConnection connection; int64_t limit; int left; vex_SqlPool turns; };
typedef struct vex_F_sql_take {
  vex_Frame frame;
  Result_SqlPlace_Error result;
  vex_SqlPool pool;  /* 0 once it ended */
  struct vex_F_sql_take *before, *after;
  vex_Task *task;    /* once it waits */
  int given;         /* a place is taken for it */
  int64_t limit, until;
} vex_F_sql_take;
__attribute__((unused)) static vex_SqlPool vex_sql_pool_new(int64_t places) {
  struct vex_SqlPoolCell *pool = vex_alloc(sizeof *pool);
  memset(pool, 0, sizeof *pool);
  pool->places = places;
  return pool;
}
static void vex_sql_pool_release(vex_SqlPool pool) {
  if (!vex_drop(pool)) return;
  for (int64_t i = 0; i < pool->length; i++) vex_tcp_release(pool->kept[i].connection);
  if (pool->only) vex_tcp_release(pool->only);
  if (pool->kept) vex_free(pool->kept);
  vex_free(pool);
}
static void vex_sql_take_leave_line(vex_F_sql_take *F) {
  if (F->before) F->before->after = F->after;
  else F->pool->first = F->after;
  if (F->after) F->after->before = F->before;
  else F->pool->last = F->before;
}
/* A place is free: the first task waiting has it. */
static void vex_sql_place_free(vex_SqlPool pool) {
  vex_F_sql_take *next = pool->first;
  if (!next) {
    pool->taken--;
    return;
  }
  vex_sql_take_leave_line(next);
  next->given = 1;
  vex_go_on(next->task);
}
/* Whether nothing came on a connection that was not asked for: the server ended it, or says
   that it will. It only looks, and waits for nothing. */
static int vex_tcp_quiet(vex_TcpConnection c) {
  unsigned char byte;
  if (c->why || c->over || c->length || c->wire.fd < 0) return 0;
  ssize_t n;
  do n = recv(c->wire.fd, &byte, 1, MSG_PEEK | MSG_DONTWAIT);
  while (n < 0 && errno == EINTR);
  return n < 0 && vex_try_later();
}
/* pool.take(within =): a place, with a connection still open when one was kept. */
static int vex_sql_take_step(vex_Frame *f) {
  vex_F_sql_take *F = (vex_F_sql_take *)f;
  vex_SqlPool pool = F->pool;
  int late = vex_took_too_long();
  if (!F->task && pool->taken < pool->places) {
    pool->taken++;
    F->given = 1;
  }
  if (!F->given) {
    if (late) {
      vex_sql_take_leave_line(F);
      F->pool = 0;
      vex_sql_pool_release(pool);
      F->result = (Result_SqlPlace_Error){ .ok = 0, .error = vex_timeout_error("Every connection to the database stayed in use for", F->limit, ".") };
      return VEX_DONE;
    }
    if (!F->task) {
      F->before = pool->last;
      if (F->before) F->before->after = F;
      else pool->first = F;
      pool->last = F;
      F->task = vex_running;
    }
    return vex_chan_park(&pool->gate, 0, F->until);
  }
  struct vex_SqlPlaceCell *place = vex_alloc(sizeof *place);
  *place = (struct vex_SqlPlaceCell){ pool, 0, 0, 0, 0 };
  while (pool->length && !place->connection) {
    vex_SqlKept kept = pool->kept[--pool->length];
    if (pool->kind != VEX_SQL_SHARED || vex_tcp_quiet(kept.connection)) {
      place->connection = kept.connection;
      place->limit = kept.limit;
    } else vex_tcp_release(kept.connection);
  }
  F->pool = 0;
  F->result = (Result_SqlPlace_Error){ .ok = 1, .value = place };
  return VEX_DONE;
}
static void vex_sql_keep(vex_SqlPool pool, vex_TcpConnection keep, int64_t limit) {
  if (pool->length == pool->room) {
    pool->room = pool->room ? pool->room * 2 : 4;
    pool->kept = pool->kept ? vex_resize(pool->kept, (size_t)pool->room * sizeof *pool->kept) : vex_alloc((size_t)pool->room * sizeof *pool->kept);
  }
  pool->kept[pool->length++] = (vex_SqlKept){ vex_http_share(keep), limit };
}
/* The transaction is over: who still holds it finds no connection there. One that is not kept
   is cut at once, whoever holds it, so the server undoes everything and frees its locks. */
static void vex_sql_turns_over(vex_SqlPool turns, int kept) {
  turns->kind = VEX_SQL_OVER;
  while (turns->length) vex_tcp_release(turns->kept[--turns->length].connection);
  if (!kept) vex_tcp_cut(turns->only, vex_concat(1, "The connection was lost: its transaction ended."));
  vex_tcp_release(turns->only);
  turns->only = 0;
  vex_sql_pool_release(turns);
}
static void vex_sql_place_leave(vex_SqlPlace place, vex_TcpConnection keep, int64_t limit) {
  if (place->left) return;
  vex_SqlPool pool = place->pool;
  place->left = 1;
  if (place->turns) vex_sql_turns_over(place->turns, keep != 0);
  place->turns = 0;
  if (keep && pool->kind != VEX_SQL_OVER) vex_sql_keep(pool, keep, limit);
  if (place->connection) vex_tcp_release(place->connection);
  place->connection = 0;
  vex_sql_place_free(pool);
}
static void vex_sql_place_release(vex_SqlPlace place) {
  if (!vex_drop(place)) return;
  vex_sql_place_leave(place, 0, 0);
  vex_sql_pool_release(place->pool);
  vex_free(place);
}
static void vex_sql_take_cancel(vex_Frame *f) {
  vex_F_sql_take *F = (vex_F_sql_take *)f;
  vex_SqlPool pool = F->pool;
  if (pool) {
    if (F->given) vex_sql_place_free(pool);
    else if (F->task) vex_sql_take_leave_line(F);
    F->pool = 0;
    vex_sql_pool_release(pool);
  } else if (F->result.ok) vex_sql_place_release(F->result.value);
  else if (F->result.error.payload) vex_apart_release_text(F->result.error.payload);
}
__attribute__((unused)) static vex_Frame *vex_SqlPool_take(vex_SqlPool pool, vex_Duration limit) {
  vex_F_sql_take *F = vex_frame_new(sizeof *F, vex_sql_take_step, vex_sql_take_cancel);
  F->pool = vex_http_share(pool);
  F->limit = vex_Duration_total(limit);
  F->until = vex_sleep_until(F->limit);
  return &F->frame;
}
/* place.connection(), and place.limit(), which goes with it: a number that the library keeps. */
__attribute__((unused)) static vex_Maybe_TcpConnection vex_SqlPlace_connection(vex_SqlPlace place) {
  if (!place->connection) return (vex_Maybe_TcpConnection){ 0 };
  vex_TcpConnection *held = vex_alloc(sizeof *held);
  *held = vex_http_share(place->connection);
  return (vex_Maybe_TcpConnection){ held };
}
__attribute__((unused)) static int64_t vex_SqlPlace_limit(vex_SqlPlace place) { return place->limit; }
/* place.leave(connection =, limit =): the connection to keep, if there is one. */
__attribute__((unused)) static int vex_SqlPlace_leave(vex_SqlPlace place, vex_Maybe_TcpConnection connection, int64_t limit) {
  vex_sql_place_leave(place, connection.value ? *(vex_TcpConnection *)connection.value : 0, limit);
  return 0;
}
/* place.turns(connection =, limit =): the turns of a transaction on this connection, which are
   over when the place is left. */
__attribute__((unused)) static vex_SqlPool vex_SqlPlace_turns(vex_SqlPlace place, vex_TcpConnection connection, int64_t limit) {
  vex_SqlPool turns = vex_sql_pool_new(1);
  turns->kind = VEX_SQL_TURNS;
  turns->only = vex_http_share(connection);
  vex_sql_keep(turns, connection, limit);
  if (place->turns) vex_sql_turns_over(place->turns, 0);
  place->turns = vex_http_share(turns);
  return turns;
}
/* turns.mark(value =) and turns.marked(): the largest number given, 0 before any. */
__attribute__((unused)) static int vex_SqlPool_mark(vex_SqlPool pool, int64_t value) {
  if (value > pool->mark) pool->mark = value;
  return 0;
}
__attribute__((unused)) static int64_t vex_SqlPool_marked(vex_SqlPool pool) { return pool->mark; }
