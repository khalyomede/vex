/* File.lines(): reading a file a line at a time, with LineReader and Line; and the lines too
   long for a buffer, which Input reads the same way.
   Needs: files.c (opening one, and whether the program changed any), bytes.c, memory.c,
   out_of_memory.c. */
#include "directories.c"

/* What is read at once of a file or of the console's input, in bytes, and how large the
   buffer of both is. */
#define VEX_LINES_PART 65536
/* A line that does not fit in a buffer, read straight into the block its text will keep, so
   that it is in memory once. Nobody counts the block until the line is taken, since the
   program can stop before its end comes. There is no line when block is 0. */
typedef struct {
  vex_Head *block;
  size_t length, room; /* of the line so far, and of the block, in bytes */
  int ended;           /* whether its "\n" came, which is not in it */
} vex_LongLine;
/* Where to read the next bytes of the line, VEX_LINES_PART at most: one more is left for the
   0 that ends a text. */
static char *vex_long_line_next(vex_LongLine *l) {
  l->block = vex_grow(l->block, &l->room, sizeof *l->block + l->length + VEX_LINES_PART + 1, 2 * VEX_LINES_PART, 1);
  return (char *)(l->block + 1) + l->length;
}
/* A long line starts with the n bytes of the buffer, all of them its own. */
static void vex_long_line_start(vex_LongLine *l, const char *buffer, size_t n) {
  memcpy(vex_long_line_next(l), buffer, n);
  l->length = n;
}
/* n bytes were read there. When the line ends in them, those after it go to the buffer, which
   is empty: it then holds what this gives. */
static size_t vex_long_line_came(vex_LongLine *l, size_t n, char *buffer) {
  char *from = (char *)(l->block + 1) + l->length, *end = memchr(from, '\n', n);
  l->length += end ? (size_t)(end - from) : n;
  if (!end) return 0;
  l->ended = 1;
  n -= (size_t)(end + 1 - from);
  memcpy(buffer, end + 1, n);
  return n;
}
/* Takes the line: its text, in a block made for it, or 0 when it is not UTF-8. */
static const char *vex_long_line_taken(vex_LongLine *l) {
  vex_LongLine line = *l;
  *l = (vex_LongLine){ 0, 0, 0, 0 };
  char *text = (char *)(line.block + 1);
  if (!vex_utf8((const unsigned char *)text, (int64_t)line.length)) {
    free(line.block);
    return 0;
  }
  text[line.length] = '\0';
  return vex_resize(vex_counted(line.block), line.length + 1);
}

/* Line by line: a reader is a file's source and where its next line starts. The source is
   shared by every reader and line made from one lines(): the path, and a part of the file
   read ahead, so the file is opened once per part and not once per line. Only the part
   and one line are in memory.
   A line is taken from the part only when it is whole there: at the end of the part, the
   file is read again, which finds the lines added meanwhile. The part is also read again
   once the program overwrote, moved or deleted any file (see vex_files_changed), so what
   it wrote is what it reads. A line longer than a part is read each time it is asked for,
   and the part is then what follows it. */
struct vex_LineSource {
  const char *path;
  char *data;             /* the part: length bytes of the file, from its byte at */
  int64_t at;
  size_t length;
  int64_t changed;        /* vex_files_changed when it was read */
};
static vex_LineReader vex_File_lines(const char *path) {
  vex_LineSource *source = vex_alloc(sizeof *source);
  *source = (vex_LineSource){ vex_share(path), 0, 0, 0, 0 };
  return (vex_LineReader){ source, 0 };
}
static void vex_release_lines(vex_LineSource *source) {
  if (!vex_drop(source)) return;
  vex_release_text(source->path);
  free(source->data);
  vex_free(source);
}
/* Reads the part starting at offset: at least up to the first "\n", or the end of the file.
   When that is more than a part, the line there goes to l, and the part is what follows. */
static VexError vex_lines_fill(vex_LineSource *s, int64_t offset, vex_LongLine *l) {
  VexError e;
  s->length = 0;
  s->changed = vex_files_changed;
  int fd = vex_file_open_read(s->path, &e);
  if (fd < 0) return e;
  if (lseek(fd, (off_t)offset, SEEK_SET) < 0) {
    e = vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
    close(fd);
    return e;
  }
  if (!s->data) s->data = vex_malloc(VEX_LINES_PART);
  for (int ended = 0; !ended;) {
    if (s->length == VEX_LINES_PART) {
      vex_long_line_start(l, s->data, s->length);
      s->length = 0;
    }
    char *to = l->block ? vex_long_line_next(l) : s->data + s->length;
    ssize_t n = read(fd, to, VEX_LINES_PART - s->length);
    if (n < 0) {
      if (errno == EINTR) continue;
      e = vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
      s->length = 0;
      free(l->block);
      close(fd);
      return e;
    }
    if (n == 0) break;
    if (l->block) {
      s->length = vex_long_line_came(l, (size_t)n, s->data);
      ended = l->ended;
    } else {
      s->length += (size_t)n;
      ended = memchr(to, '\n', (size_t)n) != 0;
    }
  }
  close(fd);
  s->at = l->block ? offset + (int64_t)l->length + l->ended : offset;
  return vex_error_of(0);
}
static Result_Maybe_Line_Error vex_LineReader_next(vex_LineReader r) {
  vex_LineSource *s = r.source;
  vex_LongLine l = { 0, 0, 0, 0 };
  const char *from = 0, *end = 0;
  size_t left = 0;
  if (s->changed == vex_files_changed && r.offset >= s->at && r.offset - s->at < (int64_t)s->length) {
    from = s->data + (r.offset - s->at);
    left = s->length - (size_t)(r.offset - s->at);
    end = memchr(from, '\n', left);
  }
  if (!end) {
    VexError e = vex_lines_fill(s, r.offset, &l);
    if (e.kind) return (Result_Maybe_Line_Error){ 0, { 0 }, e };
    from = s->data;
    left = s->length;
    /* At the end of the file: no more lines. */
    if (!l.block && left == 0) return (Result_Maybe_Line_Error){ 1, { 0 }, vex_error_of(0) };
    if (!l.block) end = memchr(from, '\n', left);
  }
  const char *text;
  int64_t after;
  if (l.block) {
    after = s->at;
    text = vex_long_line_taken(&l);
  } else {
    int64_t length = end ? end - from : (int64_t)left;
    after = r.offset + length + (end != 0);
    Result_String_Error read = vex_Bytes_to_string((vex_Bytes){ length, (unsigned char *)from });
    text = read.ok ? read.value : 0;
  }
  if (!text) return (Result_Maybe_Line_Error){ 0, { 0 }, vex_error_of(VEX_KIND_NotUtf8TextError) };
  vex_Line *line = vex_alloc(sizeof *line);
  vex_retain(s);
  *line = (vex_Line){ text, s, after };
  return (Result_Maybe_Line_Error){ 1, { line }, vex_error_of(0) };
}
static const char *vex_Line_text(vex_Line a) { return vex_share(a.text); }
static vex_LineReader vex_Line_next(vex_Line a) {
  vex_retain(a.source);
  return (vex_LineReader){ a.source, a.offset };
}
