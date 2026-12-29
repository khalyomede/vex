/* SQLite in compiled programs: the values that src/library/Sqlite.vex uses, SqliteFile,
   SqliteTurn and SqliteAnswer, which programs do not see, and a task that waits for a query.
   Needs: sqlite.c, the event loop, files.c, memory.c. */
#include "sqlite.c"


/* A database, for one transaction or, with 0, outside any; a transaction, held by the task
   that started it, and undone if this one leaves it; and what a query gave. */
struct vex_SqliteFileCell { vex_SqliteDb *db; int64_t turn; };
struct vex_SqliteTurnCell { vex_SqliteFile file; };
struct vex_SqliteAnswerCell { vex_SqliteJob *job; };
#define vex_sqlite_share(p) ({ __typeof__(p) vex_sp = (p); vex_apart_retain(vex_sp); vex_sp; })
static vex_SqliteFile vex_sqlite_file(vex_SqliteDb *db, int64_t turn) {
  vex_SqliteFile file = vex_alloc(sizeof *file);
  *file = (struct vex_SqliteFileCell){ db, turn };
  db->users++;
  return file;
}
static void vex_sqlite_file_release(vex_SqliteFile file) {
  if (!vex_drop(file)) return;
  if (!--file->db->users) vex_sqlite_close(file->db);
  vex_free(file);
}
static void vex_sqlite_turn_release(vex_SqliteTurn turn) {
  if (!vex_drop(turn)) return;
  vex_sqlite_over(turn->file->db, turn->file->turn);
  vex_sqlite_file_release(turn->file);
  vex_free(turn);
}
static void vex_sqlite_answer_release(vex_SqliteAnswer answer) {
  if (!vex_drop(answer)) return;
  vex_sqlite_free(answer->job);
  vex_free(answer);
}

/* SqliteFile(): a new database, in memory. */
__attribute__((unused)) static vex_SqliteFile vex_sqlite_in_memory(void) {
  int why;
  vex_SqliteDb *db = vex_sqlite_open(0, &why);
  if (!db) vex_out_of_memory();
  return vex_sqlite_file(db, 0);
}
/* path.open_sqlite(creates =). */
__attribute__((unused)) static Result_SqliteFile_Error vex_Path_open_sqlite(const char *path, int creates) {
  VexError e = { 0 };
  if (creates) {
    int fd = vex_file_open_new(path, 0666, &e);
    if (fd < 0) return (Result_SqliteFile_Error){ .ok = 0, .error = e };
    close(fd);
  }
  int why;
  vex_SqliteDb *db = vex_sqlite_open(path, &why);
  if (db) return (Result_SqliteFile_Error){ .ok = 1, .value = vex_sqlite_file(db, 0) };
  if (creates) unlink(path);
  e = why < 0 ? vex_error_of(VEX_KIND_NotADatabaseError) : vex_fs_error(why, VEX_KIND_FileNotFoundError);
  return (Result_SqliteFile_Error){ .ok = 0, .error = e };
}

typedef struct {
  vex_Frame frame;
  vex_SqliteAnswer result;
  vex_SqliteFile file;
  vex_SqliteJob *job;  /* 0 once it ended */
  int64_t until;
} vex_F_sqlite;
static int vex_sqlite_step(vex_Frame *f) {
  vex_F_sqlite *F = (vex_F_sqlite *)f;
  int late = vex_took_too_long();
  if (late) vex_sqlite_late(F->job);
  if (!vex_sqlite_ended(F->job)) {
    if (late) F->until = INT64_MAX;
    return vex_wait_fd_until(F->job->wake[0], POLLIN, F->until);
  }
  F->result = vex_alloc(sizeof *F->result);
  F->result->job = F->job;
  F->job = 0;
  vex_sqlite_file_release(F->file);
  return VEX_DONE;
}
static void vex_sqlite_cancel(vex_Frame *f) {
  vex_F_sqlite *F = (vex_F_sqlite *)f;
  if (F->job) {
    vex_sqlite_drop(F->job);
    vex_sqlite_file_release(F->file);
  } else vex_sqlite_answer_release(F->result);
}
static vex_Frame *vex_sqlite_asked(vex_SqliteFile file, int what, const char *text, vex_List_String values, int keeps_rows, vex_Duration within) {
  vex_F_sqlite *F = vex_frame_new(sizeof *F, vex_sqlite_step, vex_sqlite_cancel);
  int64_t limit = vex_Duration_total(within);
  F->file = vex_sqlite_share(file);
  F->until = vex_sleep_until(limit);
  F->job = vex_sqlite_ask(file->db, what, file->turn, text, values.items, values.length, keeps_rows, limit);
  return &F->frame;
}
__attribute__((unused)) static vex_Frame *vex_SqliteFile_run(vex_SqliteFile file, const char *text, vex_List_String values, int keeps_rows, vex_Duration within) {
  return vex_sqlite_asked(file, VEX_SQLITE_RUN, text, values, keeps_rows, within);
}
__attribute__((unused)) static int vex_SqliteFile_spoil(vex_SqliteFile file) {
  vex_sqlite_spoil(file->db, file->turn);
  return 0;
}
/* file.turn(): a transaction, which begin starts and end ends. */
__attribute__((unused)) static vex_SqliteTurn vex_SqliteFile_turn(vex_SqliteFile file) {
  vex_SqliteTurn turn = vex_alloc(sizeof *turn);
  turn->file = vex_sqlite_file(file->db, vex_sqlite_turn(file->db));
  return turn;
}
__attribute__((unused)) static vex_SqliteFile vex_SqliteTurn_file(vex_SqliteTurn turn) { return vex_sqlite_share(turn->file); }
__attribute__((unused)) static vex_Frame *vex_SqliteTurn_begin(vex_SqliteTurn turn, vex_Duration within) {
  return vex_sqlite_asked(turn->file, VEX_SQLITE_BEGIN, "", (vex_List_String){ 0 }, 0, within);
}
__attribute__((unused)) static vex_Frame *vex_SqliteTurn_end(vex_SqliteTurn turn, int commits, vex_Duration within) {
  return vex_sqlite_asked(turn->file, commits ? VEX_SQLITE_COMMIT : VEX_SQLITE_UNDO, "", (vex_List_String){ 0 }, 0, within);
}

__attribute__((unused)) static int64_t vex_SqliteAnswer_code(vex_SqliteAnswer a) { return a->job->code; }
__attribute__((unused)) static const char *vex_SqliteAnswer_reason(vex_SqliteAnswer a) {
  const char *reason = a->job->reason ? a->job->reason : "";
  return vex_string_part(reason, strlen(reason));
}
__attribute__((unused)) static VexError vex_SqliteAnswer_disk_full(vex_SqliteAnswer a) { return vex_error_of(VEX_KIND_DiskFullError); }
__attribute__((unused)) static int64_t vex_SqliteAnswer_changed(vex_SqliteAnswer a) { return a->job->changed; }
__attribute__((unused)) static int64_t vex_SqliteAnswer_length(vex_SqliteAnswer a) { return a->job->rows; }
__attribute__((unused)) static vex_List_String vex_SqliteAnswer_names(vex_SqliteAnswer a) {
  const char **names = vex_alloc((size_t)a->job->columns * sizeof *names);
  for (int i = 0; i < a->job->columns; i++) names[i] = vex_string_part(a->job->names[i], strlen(a->job->names[i]));
  return (vex_List_String){ a->job->columns, names };
}
__attribute__((unused)) static int64_t vex_SqliteAnswer_kind(vex_SqliteAnswer a, int64_t row, int64_t column) {
  const vex_SqliteCell *cell = vex_sqlite_cell(a->job, row, column);
  return cell ? cell->type : SQLITE_NULL;
}
__attribute__((unused)) static int64_t vex_SqliteAnswer_integer(vex_SqliteAnswer a, int64_t row, int64_t column) {
  const vex_SqliteCell *cell = vex_sqlite_cell(a->job, row, column);
  return cell && cell->type == SQLITE_INTEGER ? cell->is.integer : 0;
}
__attribute__((unused)) static double vex_SqliteAnswer_float(vex_SqliteAnswer a, int64_t row, int64_t column) {
  const vex_SqliteCell *cell = vex_sqlite_cell(a->job, row, column);
  return cell && cell->type == SQLITE_FLOAT ? cell->is.real : 0;
}
/* A text or a blob as it is, and a number as a text. */
__attribute__((unused)) static vex_Bytes vex_SqliteAnswer_bytes(vex_SqliteAnswer a, int64_t row, int64_t column) {
  const vex_SqliteCell *cell = vex_sqlite_cell(a->job, row, column);
  if (!cell || cell->type == SQLITE_NULL) return vex_bytes_of(0, "");
  if (cell->type == SQLITE_TEXT || cell->type == SQLITE_BLOB) return vex_bytes_of(cell->length, cell->length ? (const char *)a->job->bytes + cell->is.at : "");
  char digits[352];
  return vex_bytes_of(vex_sqlite_digits(digits, cell), digits);
}
