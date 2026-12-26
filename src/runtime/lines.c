/* File.lines(): reading a file a line at a time, with LineReader and Line.
   Needs: files.c (opening one, and whether the program changed any), bytes.c, memory.c,
   out_of_memory.c. */
#include "directories.c"

/* Line by line: a reader is a file's source and where its next line starts. The source is
   shared by every reader and line made from one lines(): the path, and a part of the file
   read ahead, so the file is opened once per part and not once per line. Only the part
   and one line are in memory.
   A line is taken from the part only when it is whole there: at the end of the part, the
   file is read again, which finds the lines added meanwhile. The part is also read again
   once the program overwrote, moved or deleted any file (see vex_files_changed), so what
   it wrote is what it reads. */
#define VEX_LINES_PART 65536
struct vex_LineSource {
  const char *path;
  char *data;             /* the part: length bytes of the file, from its byte at */
  int64_t at;
  size_t length, capacity;
  int64_t changed;        /* vex_files_changed when it was read */
};
static vex_LineReader vex_File_lines(const char *path) {
  vex_LineSource *source = vex_alloc(sizeof *source);
  *source = (vex_LineSource){ vex_share(path), 0, 0, 0, 0, 0 };
  return (vex_LineReader){ source, 0 };
}
static void vex_release_lines(vex_LineSource *source) {
  if (!vex_drop(source)) return;
  vex_release_text(source->path);
  free(source->data);
  vex_free(source);
}
/* Reads the part starting at offset: at least up to the first "\n", or the end of the
   file. */
static VexError vex_lines_fill(vex_LineSource *s, int64_t offset) {
  VexError e;
  s->at = offset;
  s->length = 0;
  s->changed = vex_files_changed;
  int fd = vex_file_open_read(s->path, &e);
  if (fd < 0) return e;
  if (lseek(fd, (off_t)offset, SEEK_SET) < 0) {
    e = vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
    close(fd);
    return e;
  }
  /* The room a long line took is given back. */
  if (s->capacity != VEX_LINES_PART) {
    free(s->data);
    s->capacity = VEX_LINES_PART;
    s->data = vex_malloc(s->capacity);
  }
  for (;;) {
    s->data = vex_grow(s->data, &s->capacity, s->length + 1, VEX_LINES_PART, 1);
    ssize_t n = read(fd, s->data + s->length, s->capacity - s->length);
    if (n < 0) {
      if (errno == EINTR) continue;
      e = vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
      s->length = 0;
      close(fd);
      return e;
    }
    if (n == 0) break;
    s->length += (size_t)n;
    if (memchr(s->data + s->length - n, '\n', (size_t)n)) break;
  }
  close(fd);
  return vex_error_of(0);
}
static Result_Maybe_Line_Error vex_LineReader_next(vex_LineReader r) {
  vex_LineSource *s = r.source;
  const char *from = 0, *end = 0;
  size_t left = 0;
  if (s->changed == vex_files_changed && r.offset >= s->at && r.offset - s->at < (int64_t)s->length) {
    from = s->data + (r.offset - s->at);
    left = s->length - (size_t)(r.offset - s->at);
    end = memchr(from, '\n', left);
  }
  if (!end) {
    VexError e = vex_lines_fill(s, r.offset);
    if (e.kind) return (Result_Maybe_Line_Error){ 0, { 0 }, e };
    from = s->data;
    left = s->length;
    /* At the end of the file: no more lines. */
    if (left == 0) return (Result_Maybe_Line_Error){ 1, { 0 }, vex_error_of(0) };
    end = memchr(from, '\n', left);
  }
  int64_t length = end ? end - from : (int64_t)left;
  Result_String_Error text = vex_Bytes_to_string((vex_Bytes){ length, (unsigned char *)from });
  if (!text.ok) return (Result_Maybe_Line_Error){ 0, { 0 }, vex_error_of(VEX_KIND_NotUtf8TextError) };
  vex_Line *line = vex_alloc(sizeof *line);
  vex_retain(s);
  *line = (vex_Line){ text.value, s, r.offset + length + (end != 0) };
  return (Result_Maybe_Line_Error){ 1, { line }, vex_error_of(0) };
}
static const char *vex_Line_text(vex_Line a) { return vex_share(a.text); }
static vex_LineReader vex_Line_next(vex_Line a) {
  vex_retain(a.source);
  return (vex_LineReader){ a.source, a.offset };
}
