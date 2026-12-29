/* File: reading and writing a whole one, copying, moving and deleting it.
   Needs: bytes.c (whether a file is a text), memory.c, out_of_memory.c. */
#include "paths.c"


/* An errno as the error of a file or folder: not_found is the error for a path that
   leads nowhere. */
static VexError vex_fs_error(int code, int not_found) {
  int kind = VEX_KIND_UnknownFileSystemError;
  if (code == ENOENT || code == ENOTDIR) kind = not_found;
  else if (code == EACCES || code == EPERM || code == EROFS) kind = VEX_KIND_AccessDeniedError;
  else if (code == EISDIR) kind = VEX_KIND_NotAFileError;
  else if (code == ENOSPC) kind = VEX_KIND_DiskFullError;
#ifdef EDQUOT
  else if (code == EDQUOT) kind = VEX_KIND_DiskFullError;
#endif
  return (VexError){ kind, code, 0 };
}
static Result_Nothing_Error vex_fs_result(VexError e) { return (Result_Nothing_Error){ !e.kind, 0, e }; }
static int vex_is_directory(const char *path) {
  struct stat st;
  return stat(path, &st) == 0 && S_ISDIR(st.st_mode);
}
static int vex_fs_open(const char *path, int flags, int mode) {
  int fd;
  do fd = open(path, flags | O_CLOEXEC, mode); while (fd < 0 && errno == EINTR);
  return fd;
}
/* A file opened to be read, or -1 with the error. */
static int vex_file_open_read(const char *path, VexError *e) {
  int fd = vex_fs_open(path, O_RDONLY, 0);
  if (fd < 0) {
    *e = vex_fs_error(errno, VEX_KIND_FileNotFoundError);
    return -1;
  }
  struct stat st;
  if (fstat(fd, &st) == 0 && S_ISDIR(st.st_mode)) {
    close(fd);
    *e = vex_error_of(VEX_KIND_NotAFileError);
    return -1;
  }
  return fd;
}
/* The error for a new file where something is already. */
static VexError vex_taken_error(const char *path) {
  return vex_error_of(vex_is_directory(path) ? VEX_KIND_NotAFileError : VEX_KIND_FileAlreadyExistsError);
}
/* A new file opened to be written, or -1 with the error: never one that exists. */
static int vex_file_open_new(const char *path, int mode, VexError *e) {
  int fd = vex_fs_open(path, O_WRONLY | O_CREAT | O_EXCL, mode);
  if (fd < 0) {
    int code = errno;
    *e = code == EEXIST ? vex_taken_error(path) : vex_fs_error(code, VEX_KIND_ParentDirectoryNotFoundError);
  }
  return fd;
}
/* A part of at most 1 GB: macOS refuses to write more than 2 GB at once. */
static ssize_t vex_write_part(int fd, const unsigned char *data, size_t length) {
  return write(fd, data, length < 1 << 30 ? length : 1 << 30);
}
static VexError vex_write_all(int fd, const unsigned char *data, size_t length) {
  size_t written = 0;
  while (written < length) {
    ssize_t n = vex_write_part(fd, data + written, length - written);
    if (n >= 0) written += (size_t)n;
    else if (errno != EINTR) return vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
  }
  return vex_error_of(0);
}
/* Closes a written file: some disks report a failed write only then. */
static VexError vex_close_written(int fd, VexError e) {
  if (close(fd) != 0 && !e.kind && errno != EINTR) return vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
  return e;
}
/* A whole file's bytes, or the error, read straight into the block that the program keeps:
   a large file is in memory once. A 0 follows them, so they can be a text as they are. The
   block is made for the size the system gives, and one byte more: reading into it finds the
   end. A file larger than that is read whole too, in a block that grows by half: one that
   something writes to meanwhile, or whose size is not known, like a pipe or those of /proc. */
static VexError vex_file_read(const char *path, vex_Bytes *out) {
  VexError e;
  int fd = vex_file_open_read(path, &e);
  if (fd < 0) return e;
  struct stat st;
  size_t room = fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size > 0 ? (size_t)st.st_size + 1 : 4096, length = 0;
  unsigned char *items = vex_alloc(room);
  for (;;) {
    if (length == room) {
      room += room / 2 + 4096;
      items = vex_resize(items, room);
    }
    /* At most 1 GB at once: macOS refuses to read more than 2 GB. */
    size_t part = room - length < 1 << 30 ? room - length : 1 << 30;
    ssize_t n = read(fd, items + length, part);
    if (n > 0) length += (size_t)n;
    else if (n == 0) break;
    else if (errno != EINTR) {
      int code = errno;
      vex_free(items);
      close(fd);
      return vex_fs_error(code, VEX_KIND_UnknownFileSystemError);
    }
  }
  close(fd);
  items[length] = 0;
  *out = (vex_Bytes){ (int64_t)length, vex_fit(items, (int64_t)length + 1, (int64_t)room, 1) };
  return vex_error_of(0);
}
static Result_Bytes_Error vex_File_bytes(const char *path) {
  vex_Bytes b = { 0, 0 };
  VexError e = vex_file_read(path, &b);
  return (Result_Bytes_Error){ !e.kind, b, e };
}
/* The text of a file: a NotUtf8TextError when its bytes are not UTF-8, or hold a 0. */
static Result_String_Error vex_File_content(const char *path) {
  vex_Bytes b;
  VexError e = vex_file_read(path, &b);
  if (e.kind) return (Result_String_Error){ 0, 0, e };
  if (vex_utf8(b.items, b.length)) return (Result_String_Error){ 1, (const char *)b.items, e };
  vex_free(b.items);
  return (Result_String_Error){ 0, 0, vex_error_of(VEX_KIND_NotUtf8TextError) };
}
/* The bytes of a text, where they are: only to be written. Each function that writes a text
   gives them to the one that writes Bytes. */
static vex_Bytes vex_text_bytes(const char *text) { return (vex_Bytes){ (int64_t)strlen(text), (unsigned char *)text }; }
/* A new file: one that could not be written whole is removed. */
static Result_Nothing_Error vex_File_create_from_bytes(const char *path, vex_Bytes bytes) {
  VexError e;
  int fd = vex_file_open_new(path, 0666, &e);
  if (fd < 0) return vex_fs_result(e);
  e = vex_close_written(fd, vex_write_all(fd, bytes.items, (size_t)bytes.length));
  if (e.kind) unlink(path);
  return vex_fs_result(e);
}
static Result_Nothing_Error vex_File_create(const char *path, const char *content) { return vex_File_create_from_bytes(path, vex_text_bytes(content)); }
/* How many times the program changed what a file holds or where a path leads. Adding at
   the end of a file does not count: what was read of it before is still there. */
static int64_t vex_files_changed = 0;
/* A file that exists, opened to be written, or -1 with the error. */
static int vex_file_open_write(const char *path, int flags, VexError *e) {
  int fd = vex_fs_open(path, O_WRONLY | flags, 0);
  if (fd < 0) *e = vex_fs_error(errno, VEX_KIND_FileNotFoundError);
  return fd;
}
/* Adds data at the end of a file opened with O_APPEND: all of it, or nothing. When only a
   part fits on the disk, it is taken back, unless another program wrote after it since. */
static VexError vex_write_end(int fd, const unsigned char *data, size_t length) {
  size_t written = 0;
  off_t from = 0, upto = -1;  /* the part written, once one is */
  while (written < length) {
    ssize_t n = vex_write_part(fd, data + written, length - written);
    if (n >= 0) {
      written += (size_t)n;
      if (written == length) break;
      off_t end = lseek(fd, 0, SEEK_CUR);
      if (upto < 0 || end - n != upto) from = end - n;
      upto = end;
    } else if (errno != EINTR) {
      int code = errno;
      struct stat st;
      if (upto > 0 && fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size == upto && ftruncate(fd, from) != 0) {}
      return vex_fs_error(code, VEX_KIND_UnknownFileSystemError);
    }
  }
  return vex_error_of(0);
}
static Result_Nothing_Error vex_File_append_bytes(const char *path, vex_Bytes bytes) {
  VexError e;
  int fd = vex_file_open_write(path, O_APPEND, &e);
  if (fd < 0) return vex_fs_result(e);
  return vex_fs_result(vex_close_written(fd, vex_write_end(fd, bytes.items, (size_t)bytes.length)));
}
static Result_Nothing_Error vex_File_append(const char *path, const char *content) { return vex_File_append_bytes(path, vex_text_bytes(content)); }
/* The writers the program has open (see writers.c). */
struct vex_Writer { int fd; struct vex_Writer *before, *after; };
static struct vex_Writer *vex_writers = 0;
static int vex_has_writer(const struct stat *file) {
  struct stat st;
  for (struct vex_Writer *w = vex_writers; w; w = w->after)
    if (fstat(w->fd, &st) == 0 && st.st_ino == file->st_ino && st.st_dev == file->st_dev) return 1;
  return 0;
}
/* Whether more than the file's permissions says who may use it: a new file would not. */
static int vex_has_acl(int fd) {
#if defined(__linux__)
  return fgetxattr(fd, "system.posix_acl_access", 0, 0) > 0;
#elif defined(__APPLE__)
  acl_t acl = acl_get_fd(fd);
  if (acl) acl_free(acl);
  return acl != 0;
#else
  (void)fd;
  return 0;
#endif
}
/* Replaces a file by a new one, made next to it, which takes its name once it is whole: the
   name leads to one text or the other, whatever happens. The new file has the same owner and
   permissions; through a link, the file it leads to is replaced. Gives 0 where the system
   does not let it, and 1 otherwise, with the error when there is one: nothing is left of
   the new file then. */
static int vex_write_aside(const char *path, const struct stat *was, const char *content, size_t length, VexError *e) {
  char *target = realpath(path, 0);
  if (!target) return 0;
  size_t folder = (size_t)(strrchr(target, '/') - target) + 1;
  char *name = vex_malloc(folder + 48);
  memcpy(name, target, folder);
  int fd = -1, done = 0;
  for (int i = 0; fd < 0 && i < 100; i++) {
    snprintf(name + folder, 48, ".vex-%ld-%d.tmp", (long)getpid(), i);
    fd = vex_fs_open(name, O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (fd < 0 && errno != EEXIST) break;
  }
  if (fd < 0) {
    int code = errno;
    *e = vex_fs_error(code, VEX_KIND_UnknownFileSystemError);
    done = code != EACCES && code != EPERM && code != EROFS && code != ENAMETOOLONG && code != EEXIST;
  } else {
    struct stat is;
    *e = vex_write_all(fd, (const unsigned char *)content, length);
    int same = !e->kind && fstat(fd, &is) == 0
      && ((is.st_uid == was->st_uid && is.st_gid == was->st_gid) || fchown(fd, was->st_uid, was->st_gid) == 0)
      && fchmod(fd, was->st_mode & 07777) == 0;
    *e = vex_close_written(fd, *e);
    done = e->kind || (same && rename(name, target) == 0);
    if (e->kind || !done) unlink(name);
  }
  free(name);
  free(target);
  return done;
}
static VexError vex_write_at(int fd, const char *data, size_t length, off_t at) {
  if (length && lseek(fd, at, SEEK_SET) < 0) return vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
  return vex_write_all(fd, (const unsigned char *)data, length);
}
/* Writes over a file, and puts the old text back when that fails. What goes past its end is
   written first: a full disk refuses that part, before the old text is touched. What the new
   text covers of the old one is kept in memory meanwhile, when the file may be read. */
static VexError vex_write_over(const char *path, int fd, const struct stat *was, const char *content, size_t length) {
  if (!S_ISREG(was->st_mode)) return vex_write_all(fd, (const unsigned char *)content, length);
  size_t old = (size_t)was->st_size, covered = length < old ? length : old, kept = 0;
  VexError e = vex_error_of(0);
  char *text = 0;
  int in = covered ? vex_fs_open(path, O_RDONLY, 0) : -1;
  if (covered && in < 0 && errno != EACCES && errno != EPERM) return vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
  if (in >= 0) {
    text = vex_malloc(covered);
    while (kept < covered) {
      ssize_t n = read(in, text + kept, covered - kept);
      if (n > 0) kept += (size_t)n;
      else if (n == 0 || errno != EINTR) break;
    }
    if (kept < covered) e = vex_error_of(VEX_KIND_UnknownFileSystemError);
    close(in);
  }
  if (!e.kind) {
    e = vex_write_at(fd, content + covered, length - covered, was->st_size);
    if (!e.kind) e = vex_write_at(fd, content, covered, 0);
    if (!e.kind && length < old && ftruncate(fd, (off_t)length) != 0) e = vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
    if (e.kind) {
      vex_write_at(fd, text, kept, 0);
      if (ftruncate(fd, was->st_size) != 0) {}
    }
  }
  free(text);
  return e;
}
/* A new file takes the place of the old one. One with several names, with a writer of the
   program open on it, or with permissions that the new one would lose is written over: the
   names and the writer still lead to the same file. */
static Result_Nothing_Error vex_File_overwrite_from_bytes(const char *path, vex_Bytes bytes) {
  VexError e;
  struct stat was;
  const char *content = (const char *)bytes.items;
  size_t length = (size_t)bytes.length;
  vex_files_changed++;
  int fd = vex_file_open_write(path, 0, &e);
  if (fd < 0) return vex_fs_result(e);
  if (fstat(fd, &was) != 0) return vex_fs_result(vex_close_written(fd, vex_fs_error(errno, VEX_KIND_UnknownFileSystemError)));
  int done = 0;
  if (S_ISREG(was.st_mode) && was.st_nlink == 1 && !vex_has_acl(fd) && !vex_has_writer(&was)) {
    /* A second Ctrl-C ends the program at once: it waits, so nothing is left next to the file. */
    sigset_t stops, before;
    vex_stop_signal_set(&stops);
    sigprocmask(SIG_BLOCK, &stops, &before);
    done = vex_write_aside(path, &was, content, length, &e);
    sigprocmask(SIG_SETMASK, &before, 0);
  }
  if (!done) e = vex_write_over(path, fd, &was, content, length);
  return vex_fs_result(vex_close_written(fd, e));
}
static Result_Nothing_Error vex_File_overwrite(const char *path, const char *content) { return vex_File_overwrite_from_bytes(path, vex_text_bytes(content)); }
static int vex_File_exists(const char *path) {
  struct stat st;
  return stat(path, &st) == 0 && !S_ISDIR(st.st_mode);
}
static int vex_Directory_exists(const char *path) { return vex_is_directory(path); }
/* Copies a file to a new one, a part at a time. A copy that failed is removed. */
static VexError vex_file_copy(const char *from, const char *to) {
  VexError e;
  int in = vex_file_open_read(from, &e);
  if (in < 0) return e;
  struct stat st;
  int out = vex_file_open_new(to, fstat(in, &st) == 0 ? (int)(st.st_mode & 0777) : 0666, &e);
  if (out < 0) {
    close(in);
    return e;
  }
  unsigned char *part = vex_malloc(65536);
  e = vex_error_of(0);
  for (;;) {
    ssize_t n = read(in, part, 65536);
    if (n == 0) break;
    if (n < 0) {
      if (errno == EINTR) continue;
      e = vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
      break;
    }
    e = vex_write_all(out, part, (size_t)n);
    if (e.kind) break;
  }
  free(part);
  close(in);
  e = vex_close_written(out, e);
  if (e.kind) unlink(to);
  return e;
}
static Result_Nothing_Error vex_File_copy(const char *from, const char *to) { return vex_fs_result(vex_file_copy(from, to)); }
/* Renames, but never onto something that exists: the system refuses it where it can, and
   it is checked first elsewhere. */
static int vex_rename_new(const char *from, const char *to) {
#if defined(__APPLE__) && defined(RENAME_EXCL)
  if (renamex_np(from, to, RENAME_EXCL) == 0) return 0;
  if (errno != ENOTSUP && errno != EINVAL) return -1;
#elif defined(__linux__) && defined(SYS_renameat2)
  if (syscall(SYS_renameat2, AT_FDCWD, from, AT_FDCWD, to, 1 /* RENAME_NOREPLACE */) == 0) return 0;
  if (errno != ENOSYS && errno != EINVAL) return -1;
#endif
  struct stat st;
  if (lstat(to, &st) == 0) {
    errno = EEXIST;
    return -1;
  }
  return rename(from, to);
}
/* Moves a file: on another disk, it is copied, then the first one is deleted. */
static Result_Nothing_Error vex_File_move(const char *from, const char *to) {
  struct stat st;
  vex_files_changed++;
  if (stat(from, &st) != 0) return vex_fs_result(vex_fs_error(errno, VEX_KIND_FileNotFoundError));
  if (S_ISDIR(st.st_mode)) return vex_fs_result(vex_error_of(VEX_KIND_NotAFileError));
  if (vex_rename_new(from, to) == 0) return vex_fs_result(vex_error_of(0));
  int code = errno;
  if (code == EXDEV) {
    VexError e = vex_file_copy(from, to);
    if (!e.kind && unlink(from) != 0) e = vex_fs_error(errno, VEX_KIND_FileNotFoundError);
    return vex_fs_result(e);
  }
  return vex_fs_result(code == EEXIST ? vex_taken_error(to) : vex_fs_error(code, VEX_KIND_ParentDirectoryNotFoundError));
}
static Result_FileSize_Error vex_File_size(const char *path) {
  struct stat st;
  if (stat(path, &st) != 0) return (Result_FileSize_Error){ .ok = 0, .error = vex_fs_error(errno, VEX_KIND_FileNotFoundError) };
  if (S_ISDIR(st.st_mode)) return (Result_FileSize_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_NotAFileError) };
  return (Result_FileSize_Error){ .ok = 1, .value = { (int64_t)st.st_size, { 1 } } };
}
static Result_Nothing_Error vex_File_delete(const char *path) {
  struct stat st;
  vex_files_changed++;
  if (lstat(path, &st) == 0 && S_ISDIR(st.st_mode)) return vex_fs_result(vex_error_of(VEX_KIND_NotAFileError));
  if (unlink(path) != 0) return vex_fs_result(vex_fs_error(errno, VEX_KIND_FileNotFoundError));
  return vex_fs_result(vex_error_of(0));
}
