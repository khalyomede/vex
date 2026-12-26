/* Directory: listing its files, making and deleting it.
   Needs: files.c (the errors of a path), paths.c, memory.c, out_of_memory.c. */
#include "files.c"

/* The error for a folder that cannot be opened: a file there is not a folder. */
static VexError vex_directory_error(const char *path, int code) {
  struct stat st;
  if (stat(path, &st) == 0 && !S_ISDIR(st.st_mode)) return vex_error_of(VEX_KIND_NotADirectoryError);
  return vex_fs_error(code, VEX_KIND_DirectoryNotFoundError);
}
/* One more path in a list with one user, which owns the path. */
static void vex_paths_add(vex_List_File *l, const char *path) {
  const char **items = l->items = vex_room(l->items, l->length, sizeof *items);
  items[l->length++] = path;
}
static void vex_paths_release(vex_List_File l) {
  for (int64_t i = 0; i < l.length; i++) vex_release_text(((const char **)l.items)[i]);
  vex_free(l.items);
}
static int vex_path_order(const void *a, const void *b) { return strcmp(*(const char *const *)a, *(const char *const *)b); }
/* The files of a folder, and with recursive those of the folders inside it. Each folder is
   read whole, then closed, before those found in it: one is open at a time, however deep
   they are. A link to a file is a file, and so is one that leads nowhere; a link to a
   folder is left out and never entered, so one to a folder around it is no endless loop.
   readdir says what most entries are, so the system is asked only when it does not, about
   what a link leads to, about a path so long that it may not open, and about the first
   entry of each folder: this fails when the folder can be read but not entered. */
static VexError vex_directory_list(const char *path, int recursive, vex_List_File *out) {
  vex_List_File folders = { 0, vex_alloc(0) };
  VexError e = vex_error_of(0);
  vex_paths_add(&folders, vex_share(path));
  while (folders.length && !e.kind) {
    const char *folder = ((const char **)folders.items)[--folders.length];
    DIR *d = opendir(folder);
    if (!d) e = vex_directory_error(folder, errno);
    int entered = 0;
    while (d && !e.kind) {
      errno = 0;
      struct dirent *entry = readdir(d);
      if (!entry) {
        if (errno) e = vex_fs_error(errno, VEX_KIND_DirectoryNotFoundError);
        break;
      }
      if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
      const char *child = vex_path_join(folder, entry->d_name);
      int kind = entry->d_type;
      if (kind == DT_UNKNOWN || !entered || strlen(child) >= 1024) {
        struct stat st;
        if (lstat(child, &st) == 0) kind = S_ISDIR(st.st_mode) ? DT_DIR : S_ISLNK(st.st_mode) ? DT_LNK : DT_REG;
        else if (errno == ENOENT) kind = DT_REG;
        else e = vex_fs_error(errno, VEX_KIND_DirectoryNotFoundError);
        entered = 1;
      }
      if (!e.kind && kind == DT_DIR && recursive) vex_paths_add(&folders, child);
      else if (e.kind || kind == DT_DIR || (kind == DT_LNK && vex_is_directory(child))) vex_release_text(child);
      else vex_paths_add(out, child);
    }
    if (d) closedir(d);
    vex_release_text(folder);
  }
  vex_paths_release(folders);
  return e;
}
static Result_List_File_Error vex_Directory_files(const char *path, int recursive) {
  /* The paths are gathered where the list keeps them, and the room left at the end is given
     back: a list of files holds nothing it does not use. */
  vex_List_File l = { 0, vex_alloc(0) };
  VexError e = vex_directory_list(path, recursive, &l);
  if (e.kind) {
    vex_paths_release(l);
    return (Result_List_File_Error){ 0, { 0, 0 }, e };
  }
  l.items = vex_resize(l.items, (size_t)l.length * sizeof(const char *));
  vex_head(l.items)->room = 0;
  qsort(l.items, (size_t)l.length, sizeof(const char *), vex_path_order);
  return (Result_List_File_Error){ 1, l, vex_error_of(0) };
}
/* Makes one folder: a folder already there is a DirectoryAlreadyExistsError. */
static VexError vex_make_directory(const char *path) {
  if (mkdir(path, 0777) == 0) return vex_error_of(0);
  int code = errno;
  if (code == EEXIST) return vex_error_of(vex_is_directory(path) ? VEX_KIND_DirectoryAlreadyExistsError : VEX_KIND_NotADirectoryError);
  return vex_fs_error(code, VEX_KIND_ParentDirectoryNotFoundError);
}
/* With parents, each missing folder that holds it is made first, from the outside in. */
static Result_Nothing_Error vex_Directory_create(const char *path, int parents) {
  if (parents) {
    size_t n = strlen(path);
    char *prefix = vex_malloc(n + 1);
    for (size_t i = 1; i < n; i++) {
      if (path[i] != '/') continue;
      memcpy(prefix, path, i);
      prefix[i] = '\0';
      VexError e = vex_make_directory(prefix);
      if (e.kind && e.kind != VEX_KIND_DirectoryAlreadyExistsError) {
        free(prefix);
        return vex_fs_result(e.kind == VEX_KIND_ParentDirectoryNotFoundError ? vex_error_of(VEX_KIND_UnknownFileSystemError) : e);
      }
    }
    free(prefix);
  }
  return vex_fs_result(vex_make_directory(path));
}
/* Deletes a folder, only when it is empty. */
static Result_Nothing_Error vex_Directory_delete(const char *path) {
  if (rmdir(path) == 0) return vex_fs_result(vex_error_of(0));
  int code = errno;
  if (code == ENOTEMPTY || code == EEXIST) return vex_fs_result(vex_error_of(VEX_KIND_DirectoryNotEmptyError));
  return vex_fs_result(vex_directory_error(path, code));
}
