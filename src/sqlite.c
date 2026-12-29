/* SQLite for vexc --run: src/runtime/sqlite.c, the file that compiled programs hold too, called
   from OCaml, so that both do the same. src/build.ml puts it in vexc. The playground has no
   SQLite, so it has nothing instead. See SQLite, for vexc --run, in src/vexc.ml. */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/stat.h>
#include <caml/alloc.h>
#include <caml/custom.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>
#include <caml/unixsupport.h>
#define VEX_SQLITE_ALONE
#include "runtime/out_of_memory.c"
#include "runtime/sqlite.c"

/* A database, held by the file of the program and by each of its queries: it closes once OCaml
   freed them all, in any order. Those open are listed, to close them when the program ends:
   db is then 0. OCaml is told that a hundred databases are many, so it frees those no longer
   used soon enough. */
typedef struct opened { vex_SqliteDb *db; int holders; struct opened *newer, *older; } opened;
static opened *all = 0;
/* job is 0 once nobody wants its answer. */
typedef struct { vex_SqliteJob *job; opened *from; } asked;
#define FILE_OF(v) (*(opened **)Data_custom_val(v))
#define ASKED(v) ((asked *)Data_custom_val(v))
#define JOB(v) (ASKED(v)->job)
static void close_one(opened *o) {
  if (!o->db) return;
  if (o->newer) o->newer->older = o->older;
  else all = o->older;
  if (o->older) o->older->newer = o->newer;
  vex_sqlite_close(o->db);
  o->db = 0;
}
static void let_go(opened *o) {
  if (--o->holders) return;
  close_one(o);
  free(o);
}
static void drop_job(asked *a) {
  vex_SqliteJob *job = a->job;
  a->job = 0;
  if (!job) return;
  if (a->from->db) vex_sqlite_drop(job);
  else vex_sqlite_free(job);
}
static void file_free(value v) { let_go(FILE_OF(v)); }
static void job_free(value v) {
  drop_job(ASKED(v));
  let_go(ASKED(v)->from);
}
static struct custom_operations file_kind = {
  "vexc.sqlite.file", file_free, custom_compare_default, custom_hash_default,
  custom_serialize_default, custom_deserialize_default, custom_compare_ext_default, custom_fixed_length_default
};
static struct custom_operations job_kind = {
  "vexc.sqlite.job", job_free, custom_compare_default, custom_hash_default,
  custom_serialize_default, custom_deserialize_default, custom_compare_ext_default, custom_fixed_length_default
};

/* string option -> file option: a database in memory for None, and None for a file that holds
   something else. A Unix_error when the file cannot be opened. */
value vexc_sqlite_open(value path) {
  CAMLparam1(path);
  CAMLlocal1(v);
  int why;
  vex_SqliteDb *db = vex_sqlite_open(Is_some(path) ? String_val(Some_val(path)) : 0, &why);
  if (!db && why < 0) CAMLreturn(Val_none);
  if (!db) caml_unix_error(why, "open", Is_some(path) ? Some_val(path) : Nothing);
  opened *o = vex_malloc(sizeof *o);
  *o = (opened){ db, 1, 0, all };
  if (all) all->newer = o;
  all = o;
  /* Each one has a thread, and more than 1 MB with it, that the collector does not see: it
     looks for those to close after 10 of them. */
  v = caml_alloc_custom(&file_kind, sizeof(opened *), 1, 10);
  FILE_OF(v) = o;
  CAMLreturn(caml_alloc_some(v));
}
/* unit -> unit: once the program ended. */
value vexc_sqlite_close_all(value unit) {
  (void)unit;
  while (all) close_one(all);
  return Val_unit;
}
/* file -> int * int * bool -> string -> string array -> int -> job: what is asked, the number
   of the transaction and whether rows are kept; then the text, the values and the limit, in
   microseconds. */
value vexc_sqlite_ask(value file, value how, value text, value values, value within) {
  CAMLparam5(file, how, text, values, within);
  CAMLlocal1(v);
  v = caml_alloc_custom_mem(&job_kind, sizeof(asked), 1000);
  *ASKED(v) = (asked){ 0, FILE_OF(file) };
  FILE_OF(file)->holders++;
  size_t count = Wosize_val(values);
  const char **texts = vex_malloc((count + 1) * sizeof *texts);
  for (size_t i = 0; i < count; i++) texts[i] = String_val(Field(values, i));
  JOB(v) = vex_sqlite_ask(FILE_OF(file)->db, Int_val(Field(how, 0)), Long_val(Field(how, 1)), String_val(text), texts, (int64_t)count, Bool_val(Field(how, 2)), Long_val(within));
  free(texts);
  CAMLreturn(v);
}
/* job -> bool: whether the system had nothing left to run it, right after it was asked. */
value vexc_sqlite_unasked(value job) { return Val_bool(JOB(job)->wake[0] < 0 || !ASKED(job)->from->db->has_thread); }
/* job -> descriptor. */
value vexc_sqlite_wake(value job) { return Val_int(JOB(job)->wake[0]); }
value vexc_sqlite_ended(value job) { return Val_bool(vex_sqlite_ended(JOB(job))); }
value vexc_sqlite_late(value job) {
  vex_sqlite_late(JOB(job));
  return Val_unit;
}
/* job -> unit: nobody wants its answer. */
value vexc_sqlite_drop(value job) {
  drop_job(ASKED(job));
  return Val_unit;
}
value vexc_sqlite_turn(value file) { return Val_long(vex_sqlite_turn(FILE_OF(file)->db)); }
value vexc_sqlite_over(value file, value turn) {
  if (FILE_OF(file)->db) vex_sqlite_over(FILE_OF(file)->db, Long_val(turn));
  return Val_unit;
}
value vexc_sqlite_spoil(value file, value turn) {
  vex_sqlite_spoil(FILE_OF(file)->db, Long_val(turn));
  return Val_unit;
}

/* job -> int * string * int * int * string array: its code, why, how many rows changed, how
   many there are, and the names of their columns. */
value vexc_sqlite_said(value job) {
  CAMLparam1(job);
  CAMLlocal3(said, names, text);
  const vex_SqliteJob *j = JOB(job);
  said = caml_alloc_tuple(5);
  Store_field(said, 0, Val_int(j->code));
  text = caml_copy_string(j->reason ? j->reason : "");
  Store_field(said, 1, text);
  Store_field(said, 2, Val_long(j->changed));
  Store_field(said, 3, Val_long(j->rows));
  names = caml_alloc(j->columns, 0);
  for (int i = 0; i < j->columns; i++) {
    text = caml_copy_string(j->names[i]);
    Store_field(names, i, text);
  }
  Store_field(said, 4, names);
  CAMLreturn(said);
}
/* job -> row -> column -> ...: the type of a value, then the value. */
value vexc_sqlite_type(value job, value row, value column) {
  const vex_SqliteCell *cell = vex_sqlite_cell(JOB(job), Long_val(row), Long_val(column));
  return Val_int(cell ? cell->type : SQLITE_NULL);
}
value vexc_sqlite_integer(value job, value row, value column) {
  const vex_SqliteCell *cell = vex_sqlite_cell(JOB(job), Long_val(row), Long_val(column));
  return caml_copy_int64(cell && cell->type == SQLITE_INTEGER ? cell->is.integer : 0);
}
value vexc_sqlite_float(value job, value row, value column) {
  const vex_SqliteCell *cell = vex_sqlite_cell(JOB(job), Long_val(row), Long_val(column));
  return caml_copy_double(cell && cell->type == SQLITE_FLOAT ? cell->is.real : 0);
}
value vexc_sqlite_bytes(value job, value row, value column) {
  const vex_SqliteCell *cell = vex_sqlite_cell(JOB(job), Long_val(row), Long_val(column));
  if (!cell || cell->type == SQLITE_NULL) return caml_alloc_string(0);
  if (cell->type == SQLITE_TEXT || cell->type == SQLITE_BLOB)
    return caml_alloc_initialized_string((mlsize_t)cell->length, cell->length ? (const char *)JOB(job)->bytes + cell->is.at : "");
  char digits[352];
  int n = vex_sqlite_digits(digits, cell);
  return caml_alloc_initialized_string((mlsize_t)n, digits);
}
