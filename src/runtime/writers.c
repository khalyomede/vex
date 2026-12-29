/* File.writer(): adding lines, or Bytes, at the end of a file, with FileWriter.
   Needs: files.c, which holds the list of open writers, output.c, and memory.c. */
#include "input.c"

/* A writer adds lines, or Bytes, at the end of a file that exists. */
static Result_FileWriter_Error vex_File_writer(const char *path) {
  VexError e;
  int fd = vex_file_open_write(path, O_APPEND, &e);
  if (fd < 0) return (Result_FileWriter_Error){ 0, { 0 }, e };
  struct vex_Writer *w = vex_alloc(sizeof *w);
  *w = (struct vex_Writer){ fd, 0, vex_writers };
  if (vex_writers) vex_writers->before = w;
  vex_writers = w;
  return (Result_FileWriter_Error){ 1, { w }, vex_error_of(0) };
}
/* Nothing uses the writer any more. */
__attribute__((unused)) static void vex_writer_end(struct vex_Writer *w) {
  if (w->before) w->before->after = w->after;
  else vex_writers = w->after;
  if (w->after) w->after->before = w->before;
  close(w->fd);
  vex_free(w);
}
/* The line and its "\n", in one write. */
static Result_Nothing_Error vex_FileWriter_append_line(vex_FileWriter w, const char *line) {
  size_t length;
  char *data = vex_with_newline(line, &length);
  VexError e = vex_write_end(w.handle->fd, (const unsigned char *)data, length);
  free(data);
  return vex_fs_result(e);
}
/* The bytes as they are: no "\n" after them. */
static Result_Nothing_Error vex_FileWriter_append_bytes(vex_FileWriter w, vex_Bytes bytes) {
  return vex_fs_result(vex_write_end(w.handle->fd, bytes.items, (size_t)bytes.length));
}
