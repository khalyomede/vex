/* SQLite, with the library of the system, in programs that use it: opening a database, then
   running queries on it, one at a time, on a thread of its own. Nothing here waits for one,
   nor knows the values of Vex: a query says which descriptor to wait on. So vexc --run uses
   this file too, through src/sqlite.c, and both do the same; what is only for compiled
   programs is in sqlite_tasks.c.
   Needs: system.h, out_of_memory.c, and SQLite 3.39. */
#ifndef VEX_SQLITE_ALONE
#include "symbols.c"
#endif

#include <pthread.h>
#include <sqlite3.h>
#ifdef __GLIBC__
#include <malloc.h>
#endif

/* What a database is asked: to run a query, to start a transaction, to commit it, to undo
   it, or to undo one that nobody holds any more. */
enum { VEX_SQLITE_RUN, VEX_SQLITE_BEGIN, VEX_SQLITE_COMMIT, VEX_SQLITE_UNDO, VEX_SQLITE_LEAVE };
/* What came of it: 0 when all went well, a code of SQLite, or one of these. The query did not
   start, since others ran all this time; it was stopped, and undone; its transaction is over;
   or an error came before in its transaction, which can only be undone.
   src/library/SqliteRefusal.vex and SqliteStep.vex read them. */
enum { VEX_SQLITE_WAITED = -1, VEX_SQLITE_LATE = -2, VEX_SQLITE_OVER = -3, VEX_SQLITE_SPOILED = -4 };
enum { VEX_SQLITE_WAITS, VEX_SQLITE_RUNS, VEX_SQLITE_ENDED };

/* A value of a row: its type is a number of SQLite, and a text or a blob is in the bytes of
   the answer, from at. */
typedef struct { union { int64_t integer; double real; size_t at; } is; int length, type; } vex_SqliteCell;
typedef struct vex_SqliteDb vex_SqliteDb;
typedef struct vex_SqliteJob vex_SqliteJob;
/* A query, with a copy of its text and of its values, then its answer. The thread has it while
   it runs: only what is under the lock can be read then. */
struct vex_SqliteJob {
  vex_SqliteDb *db;  /* 0 once the answer was taken */
  int what, count, keeps_rows;
  int64_t turn;      /* the number of its transaction, or 0 */
  char *text;
  const char **values;
  int64_t until;
  int wake[2];       /* a pipe: a byte comes once it ended. -1 without one */
  /* Under the lock. */
  vex_SqliteJob *next;
  int state, left, stop, mine, spoiled;
  /* The answer. */
  int code;
  char *reason, **names;
  int64_t changed, rows;
  int columns;
  vex_SqliteCell *cells;
  size_t cell_count, cell_room;
  unsigned char *bytes;
  size_t length, room;
};
/* A database, with one connection to its file. While a transaction goes on, the other queries
   wait: owner is its number, and spoiled says that an error came in it. */
struct vex_SqliteDb {
  sqlite3 *link;
  int users;         /* the values that hold it: nothing here reads it */
  int spare[2];      /* the pipe of a query that ended, for the next one */
  pthread_t thread;
  int has_thread, hurries;
  pthread_mutex_t lock;
  pthread_cond_t changed;
  /* Under the lock. */
  vex_SqliteJob *first, *last, *running;
  int64_t turns, owner;
  int spoiled, closing;
};

static int64_t vex_sqlite_now(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000000 + t.tv_nsec / 1000;
}
static char *vex_sqlite_text(const char *text) {
  size_t n = strlen(text) + 1;
  return memcpy(vex_malloc(n), text, n);
}

/* What SQLite calls while it works, on the thread: seldom enough to cost nothing, it asks
   whether to stop. Undoing never stops. */
static int vex_sqlite_watch(void *given) {
  vex_SqliteDb *db = given;
  return db->running && db->hurries && (__atomic_load_n(&db->running->stop, __ATOMIC_RELAXED) || vex_sqlite_now() >= db->running->until);
}
/* The same while another program holds the file: whether to try again, after a moment. */
static int vex_sqlite_held(void *given, int times) {
  vex_SqliteDb *db = given;
  vex_SqliteJob *job = db->running;
  if (!job) return 0;
  int64_t left = job->until - vex_sqlite_now(), pause = times < 5 ? 1000 << times : 25000;
  if (left <= 0) return 0;
  if (pause > left) pause = left;
  struct timespec at;
  clock_gettime(CLOCK_REALTIME, &at);
  at.tv_nsec += (long)pause * 1000;
  at.tv_sec += at.tv_nsec / 1000000000;
  at.tv_nsec %= 1000000000;
  pthread_mutex_lock(&db->lock);
  if (!job->stop) pthread_cond_timedwait(&db->changed, &db->lock, &at);
  int stop = job->stop;
  pthread_mutex_unlock(&db->lock);
  return !stop;
}

static void vex_sqlite_failed(vex_SqliteJob *job, int code, const char *reason) {
  if (job->code) return;
  job->code = code;
  job->reason = vex_sqlite_text(reason);
}
/* Why SQLite did not go on: of its codes for a file that is held, one is enough. */
static void vex_sqlite_refused(vex_SqliteJob *job) {
  sqlite3 *link = job->db->link;
  int code = sqlite3_extended_errcode(link), kind = code & 255;
  vex_sqlite_failed(job, kind == SQLITE_INTERRUPT ? VEX_SQLITE_LATE : kind == SQLITE_BUSY ? SQLITE_BUSY : code, sqlite3_errmsg(link));
}

/* A Decimal: an integer when it is one, or a real, which keeps 15 digits. Whether it fits. */
static int vex_sqlite_bind_decimal(sqlite3_stmt *query, int at, const char *text) {
  const char *dot = strchr(text, '.'), *end = text + strlen(text);
  if (dot) {
    while (end[-1] == '0') end--;
    if (end[-1] == '.') end--;
  }
  if (!dot || end <= dot) {
    errno = 0;
    long long whole = strtoll(text, 0, 10);
    if (!errno) return sqlite3_bind_int64(query, at, whole), 1;
    while (end[-1] == '0') end--;
  }
  int digits = 0;
  for (const char *c = text; c < end; c++) digits += *c >= '0' && *c <= '9' && (digits || *c != '0');
  if (digits > 15) return 0;
  sqlite3_bind_double(query, at, strtod(text, 0));
  return 1;
}
static int vex_sqlite_digit(char c) { return c <= '9' ? c - '0' : (c | 32) - 'a' + 10; }
/* "Integer 150": a value starts with its type, which says how SQLite holds it. Bytes are
   written like PostgreSQL does, "\x68690a", and an Instant always has its 6 digits. */
static void vex_sqlite_bind(vex_SqliteJob *job, sqlite3_stmt *query, int at, const char *value, int number) {
  const char *space = strchr(value, ' '), *text = space ? space + 1 : "";
  size_t named = space ? (size_t)(space - value) : strlen(value), n = strlen(text);
#define VEX_SQLITE_IS(name) (named == sizeof name - 1 && memcmp(value, name, named) == 0)
  int code = SQLITE_OK;
  if (VEX_SQLITE_IS("Null")) code = sqlite3_bind_null(query, at);
  else if (VEX_SQLITE_IS("Integer")) code = sqlite3_bind_int64(query, at, strtoll(text, 0, 10));
  else if (VEX_SQLITE_IS("Float")) code = sqlite3_bind_double(query, at, strtod(text, 0));
  else if (VEX_SQLITE_IS("Boolean")) code = sqlite3_bind_int(query, at, text[0] == 't');
  else if (VEX_SQLITE_IS("Decimal")) {
    if (!vex_sqlite_bind_decimal(query, at, text)) {
      char reason[128];
      snprintf(reason, sizeof reason, "The value of $%d has more than 15 digits, the most that SQLite keeps in a number that is not whole.", number);
      vex_sqlite_failed(job, SQLITE_MISMATCH, reason);
    }
  } else if (VEX_SQLITE_IS("Bytes")) {
    size_t length = n < 2 ? 0 : (n - 2) / 2;
    char *bytes = vex_malloc(length + 1);
    for (size_t i = 0; i < length; i++) bytes[i] = (char)(vex_sqlite_digit(text[2 * i + 2]) * 16 + vex_sqlite_digit(text[2 * i + 3]));
    code = sqlite3_bind_blob64(query, at, bytes, length, free);
  } else if (VEX_SQLITE_IS("Instant") && !strchr(text, '.')) {
    char whole[40];
    snprintf(whole, sizeof whole, "%.*s.000000Z", n ? (int)n - 1 : 0, text);
    code = sqlite3_bind_text(query, at, whole, -1, SQLITE_TRANSIENT);
  } else code = sqlite3_bind_text64(query, at, text, n, SQLITE_STATIC, SQLITE_UTF8);
#undef VEX_SQLITE_IS
  if (code) vex_sqlite_refused(job);
}
/* $1, $2 and the next ones, wherever they are. Another form, like ?, would be a null that
   nobody wrote. */
static void vex_sqlite_bind_all(vex_SqliteJob *job, sqlite3_stmt *query) {
  int count = sqlite3_bind_parameter_count(query);
  for (int at = 1; at <= count && !job->code; at++) {
    const char *name = sqlite3_bind_parameter_name(query, at);
    size_t digits = name && name[0] == '$' ? strspn(name + 1, "0123456789") : 0;
    int number = digits && digits < 10 && !name[1 + digits] ? atoi(name + 1) : 0;
    if (number >= 1 && number <= job->count) vex_sqlite_bind(job, query, at, job->values[number - 1], number);
    else {
      char reason[160];
      snprintf(reason, sizeof reason, "The query asks for a value with %.40s, but only $1, $2 and the next ones are given.", name ? name : "?");
      vex_sqlite_failed(job, SQLITE_RANGE, reason);
    }
  }
}
static void vex_sqlite_keep_row(vex_SqliteJob *job, sqlite3_stmt *query) {
  int columns = sqlite3_column_count(query);
  job->cells = vex_grow(job->cells, &job->cell_room, job->cell_count + (size_t)columns, 16, sizeof *job->cells);
  for (int i = 0; i < columns; i++) {
    vex_SqliteCell cell = { .type = sqlite3_column_type(query, i) };
    if (cell.type == SQLITE_INTEGER) cell.is.integer = sqlite3_column_int64(query, i);
    else if (cell.type == SQLITE_FLOAT) cell.is.real = sqlite3_column_double(query, i);
    else if (cell.type != SQLITE_NULL) {
      const void *from = cell.type == SQLITE_TEXT ? (const void *)sqlite3_column_text(query, i) : sqlite3_column_blob(query, i);
      cell.length = sqlite3_column_bytes(query, i);
      if (!from && cell.length) vex_out_of_memory();
      job->bytes = vex_grow(job->bytes, &job->room, job->length + (size_t)cell.length, 256, 1);
      if (cell.length) memcpy(job->bytes + job->length, from, (size_t)cell.length);
      cell.is.at = job->length;
      job->length += (size_t)cell.length;
    }
    job->cells[job->cell_count++] = cell;
  }
  job->rows++;
}
/* One query, up to its end. SQLite reads the first one of a text, and leaves the others. */
static void vex_sqlite_run(vex_SqliteJob *job, const char *text) {
  sqlite3 *link = job->db->link;
  sqlite3_stmt *query = 0, *more = 0;
  const char *rest = text;
  int64_t before = sqlite3_total_changes64(link);
  /* Set each time: a query can take it away, with "pragma busy_timeout". */
  sqlite3_busy_handler(link, vex_sqlite_held, job->db);
  int code = sqlite3_prepare_v2(link, text, -1, &query, &rest);
  if (code) vex_sqlite_refused(job);
  else if (!query) vex_sqlite_failed(job, SQLITE_MISUSE, "The text holds no query.");
  while (!job->code && *rest) {
    const char *from = rest;
    if (sqlite3_prepare_v2(link, from, -1, &more, &rest) || more) vex_sqlite_failed(job, SQLITE_MISUSE, "The text holds several queries, and one is run at a time.");
    sqlite3_finalize(more);
    if (rest == from) break;
  }
  if (!job->code) vex_sqlite_bind_all(job, query);
  if (!job->code) {
    while ((code = sqlite3_step(query)) == SQLITE_ROW)
      if (job->keeps_rows) vex_sqlite_keep_row(job, query);
    if (code != SQLITE_DONE) vex_sqlite_refused(job);
    /* It says how many rows the last insert, update or delete changed, even when it was not
       this query. */
    else if (sqlite3_total_changes64(link) != before) job->changed = sqlite3_changes64(link);
  }
  if (!job->code && job->keeps_rows) {
    job->columns = sqlite3_column_count(query);
    job->names = vex_malloc(((size_t)job->columns + 1) * sizeof *job->names);
    for (int i = 0; i < job->columns; i++) {
      const char *name = sqlite3_column_name(query, i);
      job->names[i] = vex_sqlite_text(name ? name : "");
    }
  }
  sqlite3_finalize(query);
}
/* Undoes the transaction that is open, if there is one: some errors end it by themselves. */
static void vex_sqlite_undo(vex_SqliteDb *db) {
  db->hurries = 0;
  if (!sqlite3_get_autocommit(db->link)) sqlite3_exec(db->link, "rollback", 0, 0, 0);
  db->hurries = 1;
}
static void vex_sqlite_do(vex_SqliteJob *job) {
  vex_SqliteDb *db = job->db;
  if (job->what == VEX_SQLITE_RUN) {
    if (job->turn && !job->mine) vex_sqlite_failed(job, VEX_SQLITE_OVER, "");
    else if (job->turn && job->spoiled) vex_sqlite_failed(job, VEX_SQLITE_SPOILED, "");
    else {
      /* Nothing is open there but after a rollback that a broken disk refused. */
      if (!job->turn) vex_sqlite_undo(db);
      vex_sqlite_run(job, job->text);
    }
  } else if (job->what == VEX_SQLITE_BEGIN) {
    vex_sqlite_undo(db);
    vex_sqlite_run(job, "begin immediate");
  } else if (job->mine) {
    if (job->what == VEX_SQLITE_COMMIT) {
      if (job->spoiled) vex_sqlite_failed(job, VEX_SQLITE_SPOILED, "");
      else if (vex_sqlite_now() >= job->until) vex_sqlite_failed(job, VEX_SQLITE_LATE, "");
      else vex_sqlite_run(job, "commit");
    }
    vex_sqlite_undo(db);
  } else if (job->what == VEX_SQLITE_COMMIT) vex_sqlite_failed(job, VEX_SQLITE_OVER, "");
}

static void vex_sqlite_free(vex_SqliteJob *job) {
  for (int i = 0; i < 2; i++)
    if (job->wake[i] >= 0) close(job->wake[i]);
  if (job->names)
    for (int i = 0; i < job->columns; i++) free(job->names[i]);
  free(job->names);
  free(job->reason);
  free(job->cells);
  free(job->bytes);
  free(job->values);
  free(job->text);
  free(job);
}
/* From here to vex_sqlite_work, under the lock. The end of a query, once: who waits for it is
   told, or it is freed when nobody does. */
static void vex_sqlite_end(vex_SqliteJob *job) {
  job->state = VEX_SQLITE_ENDED;
  if (job->left) vex_sqlite_free(job);
  else if (job->wake[1] >= 0)
    while (write(job->wake[1], "", 1) < 0 && errno == EINTR) {}
}
/* The next one to run, taken from the line: the first that no transaction keeps waiting. */
static vex_SqliteJob *vex_sqlite_next(vex_SqliteDb *db) {
  vex_SqliteJob *before = 0;
  for (vex_SqliteJob *job = db->first; job; before = job, job = job->next) {
    if (db->owner && (!job->turn || job->what == VEX_SQLITE_BEGIN)) continue;
    if (before) before->next = job->next;
    else db->first = job->next;
    if (db->last == job) db->last = before;
    return job;
  }
  return 0;
}
static void vex_sqlite_line_up(vex_SqliteDb *db, vex_SqliteJob *job) {
  if (db->last) db->last->next = job;
  else db->first = job;
  db->last = job;
  pthread_cond_broadcast(&db->changed);
}
static void vex_sqlite_leave_line(vex_SqliteDb *db, vex_SqliteJob *job) {
  vex_SqliteJob *before = 0;
  for (vex_SqliteJob *other = db->first; other != job; other = other->next) before = other;
  if (before) before->next = job->next;
  else db->first = job->next;
  if (db->last == job) db->last = before;
}
/* The thread of a database, the only one that uses its connection. */
static void *vex_sqlite_work(void *given) {
  vex_SqliteDb *db = given;
  pthread_mutex_lock(&db->lock);
  for (;;) {
    vex_SqliteJob *job = vex_sqlite_next(db);
    if (!job) {
      if (db->closing) break;
      pthread_cond_wait(&db->changed, &db->lock);
      continue;
    }
    db->running = job;
    job->state = VEX_SQLITE_RUNS;
    job->mine = job->turn && job->turn == db->owner;
    job->spoiled = db->spoiled;
    pthread_mutex_unlock(&db->lock);
    vex_sqlite_do(job);
    pthread_mutex_lock(&db->lock);
    if (job->what == VEX_SQLITE_RUN) {
      /* The first error ends a transaction, and so does a query that was cancelled. */
      if (job->mine && (job->code || job->left)) db->spoiled = 1;
    } else if (job->what == VEX_SQLITE_BEGIN) {
      if (!job->code && !job->left) {
        db->owner = job->turn;
        db->spoiled = 0;
      } else vex_sqlite_undo(db);
    } else if (job->mine) db->owner = 0;
    db->running = 0;
    vex_sqlite_end(job);
  }
  pthread_mutex_unlock(&db->lock);
  return 0;
}

/* Every signal is left to the other thread. The stack is enough for the longest queries that
   SQLite accepts, where the system could give less. */
static int vex_sqlite_start(vex_SqliteDb *db) {
  if (db->has_thread) return 1;
  pthread_attr_t a;
  sigset_t all, before;
#ifdef __GLIBC__
  /* See host_lookup.c: the threads allocate from the same place as the loop. */
  static int shared = 0;
  if (!shared) mallopt(M_ARENA_MAX, 1);
  shared = 1;
#endif
  if (pthread_attr_init(&a) != 0) return 0;
  pthread_attr_setstacksize(&a, 1024 * 1024);
  sigfillset(&all);
  pthread_sigmask(SIG_SETMASK, &all, &before);
  db->has_thread = pthread_create(&db->thread, &a, vex_sqlite_work, db) == 0;
  pthread_sigmask(SIG_SETMASK, &before, 0);
  pthread_attr_destroy(&a);
  return db->has_thread;
}
/* The pipe of a query that nobody waits on any more: the next one takes it. */
static void vex_sqlite_spare(vex_SqliteDb *db, vex_SqliteJob *job) {
  if (job->wake[0] < 0 || db->spare[0] >= 0) return;
  memcpy(db->spare, job->wake, sizeof db->spare);
  job->wake[0] = job->wake[1] = -1;
}
static int vex_sqlite_wake(vex_SqliteDb *db, vex_SqliteJob *job) {
  if (db->spare[0] >= 0) {
    memcpy(job->wake, db->spare, sizeof db->spare);
    db->spare[0] = db->spare[1] = -1;
    return 1;
  }
  if (pipe(job->wake) < 0) {
    job->wake[0] = job->wake[1] = -1;
    return 0;
  }
  for (int i = 0; i < 2; i++) fcntl(job->wake[i], F_SETFD, FD_CLOEXEC);
  return 1;
}

/* What the rest of a program calls: none of it waits, but closing. */

/* Asks for a query, within so many microseconds: its answer is there once vex_sqlite_ended
   says so, after its descriptor wake[0] could be read. */
static vex_SqliteJob *vex_sqlite_ask(vex_SqliteDb *db, int what, int64_t turn, const char *text, const char *const *values, int64_t count, int keeps_rows, int64_t within) {
  vex_SqliteJob *job = vex_malloc(sizeof *job);
  memset(job, 0, sizeof *job);
  job->db = db;
  job->what = what;
  job->turn = turn;
  job->keeps_rows = keeps_rows;
  job->text = vex_sqlite_text(text);
  job->count = (int)count;
  /* The values, then their texts, in one block. */
  size_t size = ((size_t)count + 1) * sizeof *job->values;
  for (int64_t i = 0; i < count; i++) size += strlen(values[i]) + 1;
  job->values = vex_malloc(size);
  char *at = (char *)(job->values + count + 1);
  for (int64_t i = 0; i < count; i++) {
    size_t n = strlen(values[i]) + 1;
    job->values[i] = memcpy(at, values[i], n);
    at += n;
  }
  int64_t now = vex_sqlite_now();
  job->until = within > INT64_MAX - now ? INT64_MAX : now + within;
  job->wake[0] = job->wake[1] = -1;
  if ((what != VEX_SQLITE_LEAVE && !vex_sqlite_wake(db, job)) || !vex_sqlite_start(db)) {
    vex_sqlite_failed(job, SQLITE_CANTOPEN, "The system has no descriptor or no thread left for a query.");
    vex_sqlite_end(job);
    return job;
  }
  pthread_mutex_lock(&db->lock);
  job->left = what == VEX_SQLITE_LEAVE;
  vex_sqlite_line_up(db, job);
  pthread_mutex_unlock(&db->lock);
  return job;
}
/* Whether it ended. The answer is then for who asks, and no longer needs the database. */
static int vex_sqlite_ended(vex_SqliteJob *job) {
  vex_SqliteDb *db = job->db;
  if (!db) return 1;
  pthread_mutex_lock(&db->lock);
  int ended = job->state == VEX_SQLITE_ENDED;
  pthread_mutex_unlock(&db->lock);
  if (!ended) return 0;
  char byte;
  if (job->wake[0] >= 0)
    while (read(job->wake[0], &byte, 1) < 0 && errno == EINTR) {}
  vex_sqlite_spare(db, job);
  job->db = 0;
  return 1;
}
/* Its time is over: it ends at once when it did not start. Otherwise the thread sees the time
   too, and it ends soon. A transaction is always ended, late or not. */
static void vex_sqlite_late(vex_SqliteJob *job) {
  vex_SqliteDb *db = job->db;
  pthread_mutex_lock(&db->lock);
  if (job->state == VEX_SQLITE_WAITS && (job->what == VEX_SQLITE_RUN || job->what == VEX_SQLITE_BEGIN)) {
    vex_sqlite_leave_line(db, job);
    vex_sqlite_failed(job, VEX_SQLITE_WAITED, "");
    if (job->turn && job->turn == db->owner) db->spoiled = 1;
    vex_sqlite_end(job);
  }
  pthread_mutex_unlock(&db->lock);
}
/* The transaction with this number has nobody left to end it. */
static void vex_sqlite_over(vex_SqliteDb *db, int64_t turn) {
  pthread_mutex_lock(&db->lock);
  int mine = db->owner == turn;
  pthread_mutex_unlock(&db->lock);
  if (mine) vex_sqlite_ask(db, VEX_SQLITE_LEAVE, turn, "", 0, 0, 0, 0);
}
/* Nobody wants its answer any more: it is stopped, and undone, and so is its transaction,
   which would otherwise be committed without it. */
static void vex_sqlite_drop(vex_SqliteJob *job) {
  vex_SqliteDb *db = job->db;
  if (!db) {
    vex_sqlite_free(job);
    return;
  }
  pthread_mutex_lock(&db->lock);
  int state = job->state;
  if (job->what == VEX_SQLITE_RUN && job->turn && job->turn == db->owner) db->spoiled = 1;
  if (state == VEX_SQLITE_WAITS) vex_sqlite_leave_line(db, job);
  else if (state == VEX_SQLITE_RUNS) {
    job->left = 1;
    __atomic_store_n(&job->stop, 1, __ATOMIC_RELAXED);
    pthread_cond_broadcast(&db->changed);
  }
  pthread_mutex_unlock(&db->lock);
  if (state == VEX_SQLITE_RUNS) return;
  if (state == VEX_SQLITE_ENDED && job->what == VEX_SQLITE_BEGIN) vex_sqlite_over(db, job->turn);
  if (state == VEX_SQLITE_WAITS) vex_sqlite_spare(db, job);
  vex_sqlite_free(job);
}
/* The number of a new transaction. */
static int64_t vex_sqlite_turn(vex_SqliteDb *db) { return ++db->turns; }
/* This transaction can only be undone from now on. */
static void vex_sqlite_spoil(vex_SqliteDb *db, int64_t turn) {
  pthread_mutex_lock(&db->lock);
  if (turn && turn == db->owner) db->spoiled = 1;
  pthread_mutex_unlock(&db->lock);
}

/* Closes a database that no value holds, or when the program ends: what waits never runs, what
   runs is stopped, and a transaction that is open is undone by SQLite. */
static void vex_sqlite_close(vex_SqliteDb *db) {
  if (db->has_thread) {
    pthread_mutex_lock(&db->lock);
    db->closing = 1;
    while (db->first) {
      vex_SqliteJob *job = db->first;
      vex_sqlite_leave_line(db, job);
      vex_sqlite_failed(job, VEX_SQLITE_WAITED, "");
      vex_sqlite_end(job);
    }
    if (db->running) __atomic_store_n(&db->running->stop, 1, __ATOMIC_RELAXED);
    pthread_cond_broadcast(&db->changed);
    pthread_mutex_unlock(&db->lock);
    pthread_join(db->thread, 0);
  }
  sqlite3_close_v2(db->link);
  for (int i = 0; i < 2; i++)
    if (db->spare[i] >= 0) close(db->spare[i]);
  pthread_cond_destroy(&db->changed);
  pthread_mutex_destroy(&db->lock);
  free(db);
}
/* Opens the database of a file that exists, or a new one in memory without a path. When it is
   not opened, why is the errno that says so, or -1 for a file that holds something else. */
static vex_SqliteDb *vex_sqlite_open(const char *path, int *why) {
  struct stat st;
  *why = 0;
  if (path && stat(path, &st) != 0) *why = errno;
  else if (path && S_ISDIR(st.st_mode)) *why = EISDIR;
  else if (!sqlite3_threadsafe()) *why = ENOTSUP;
  if (*why) return 0;
  /* Some names are not those of files for SQLite, like ":memory:": none starts so. */
  size_t n = path ? strlen(path) : 0;
  char *name = vex_malloc(n + 3);
  if (path) memcpy(name, "./", 2), memcpy(name + (path[0] == '/' ? 0 : 2), path, n + 1);
  sqlite3 *link = 0;
  int code = sqlite3_open_v2(path ? name : ":memory:", &link, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOMUTEX | (path ? 0 : SQLITE_OPEN_MEMORY), 0);
  free(name);
  if (!link || (code & 255) == SQLITE_NOMEM) vex_out_of_memory();
  if (code) *why = access(path, R_OK) != 0 ? errno : EIO;
  else if (path) {
    /* Read as SQLite does, without its locks: another program may hold the file. Closing the
       file ourselves would take away the locks of our other connections to it. */
    sqlite3_file *file = 0;
    sqlite3_int64 size = 0;
    char start[16];
    sqlite3_file_control(link, "main", SQLITE_FCNTL_FILE_POINTER, &file);
    if (!file || !file->pMethods || file->pMethods->xFileSize(file, &size)) *why = EIO;
    else if (size > 0 && (file->pMethods->xRead(file, start, sizeof start, 0) || memcmp(start, "SQLite format 3", sizeof start) != 0)) *why = -1;
  }
  if (*why) {
    sqlite3_close_v2(link);
    return 0;
  }
  vex_SqliteDb *db = vex_malloc(sizeof *db);
  memset(db, 0, sizeof *db);
  db->link = link;
  db->spare[0] = db->spare[1] = -1;
  db->hurries = 1;
  pthread_mutex_init(&db->lock, 0);
  pthread_cond_init(&db->changed, 0);
  sqlite3_extended_result_codes(link, 1);
  sqlite3_db_config(link, SQLITE_DBCONFIG_ENABLE_FKEY, 1, 0);
  /* A name between " is always a column: a misspelled one would be a text. */
  sqlite3_db_config(link, SQLITE_DBCONFIG_DQS_DML, 0, 0);
  sqlite3_db_config(link, SQLITE_DBCONFIG_DQS_DDL, 0, 0);
  sqlite3_exec(link, "pragma case_sensitive_like = on", 0, 0, 0);
  sqlite3_progress_handler(link, 1000, vex_sqlite_watch, db);
  return db;
}

/* The value of an answer, or 0 where there is none. */
static const vex_SqliteCell *vex_sqlite_cell(const vex_SqliteJob *job, int64_t row, int64_t column) {
  if (row < 0 || row >= job->rows || column < 0 || column >= job->columns) return 0;
  return &job->cells[row * job->columns + column];
}
/* A number as a text with its digits only, 15 at most: 0.00001, where printf gives 1e-05. It
   needs room for 340 characters: how many it takes. */
static int vex_sqlite_digits(char *into, const vex_SqliteCell *cell) {
  if (cell->type == SQLITE_INTEGER) return sprintf(into, "%lld", (long long)cell->is.integer);
  char all[32];
  int n = snprintf(all, sizeof all, "%.14e", cell->is.real);
  char *e = strchr(all, 'e'), *to = into;
  if (!e) return sprintf(into, "%.*s", n, all);
  int exponent = atoi(e + 1), count = 0;
  char digits[16];
  for (char *c = all; c < e; c++)
    if (*c >= '0' && *c <= '9') digits[count++] = *c;
  while (count > 1 && digits[count - 1] == '0') count--;
  if (all[0] == '-') *to++ = '-';
  if (exponent < 0) {
    *to++ = '0';
    *to++ = '.';
    for (int i = -1; i > exponent; i--) *to++ = '0';
  }
  for (int i = 0; i < count || i <= exponent; i++) {
    if (i && i == exponent + 1) *to++ = '.';
    *to++ = i < count ? digits[i] : '0';
  }
  *to = 0;
  return (int)(to - into);
}
