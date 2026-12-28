/* Path: what is a valid one, and joining them.
   Needs: memory.c, concat.c, join.c. */
#include "sha256.c"


/* Paths, files and folders: each is its path's text. A function given one only borrows
   it. A relative path starts from the folder the program runs from. */
static int vex_path_valid(const char *p) {
  size_t n = strlen(p);
  return n > 0 && (n == 1 || p[n - 1] != '/') && !strstr(p, "//");
}
static int vex_path_part_valid(const char *p) { return *p && !strchr(p, '/'); }
/* The path, or an InvalidPathError when there is none. */
static Result_Path_Error vex_path_result(const char *p) {
  if (!p) return (Result_Path_Error){ 0, 0, (VexError){ VEX_KIND_InvalidPathError, 0, 0 } };
  return (Result_Path_Error){ 1, p, (VexError){ 0, 0, 0 } };
}
static Result_Path_Error vex_String_to_path(const char *a) { return vex_path_result(vex_path_valid(a) ? vex_share(a) : 0); }
static Result_Path_Error vex_path_from_parts(int64_t length, const char **parts) {
  if (length == 0) return vex_path_result(0);
  for (int64_t i = 0; i < length; i++)
    if (!vex_path_part_valid(parts[i])) return vex_path_result(0);
  return vex_path_result(vex_join(length, parts, "/"));
}
static const char *vex_path_join(const char *base, const char *part) {
  return strcmp(base, "/") == 0 ? vex_concat(2, "/", part) : vex_concat(3, base, "/", part);
}
static Result_Path_Error vex_Path_join(const char *a, const char *part) {
  return vex_path_result(vex_path_part_valid(part) ? vex_path_join(a, part) : 0);
}
static int vex_Path_equals(const char *a, const char *b) { return strcmp(a, b) == 0; }
static const char *vex_Path_to_string(const char *a) { return vex_share(a); }
static const char *vex_File_path(const char *a) { return vex_share(a); }
static const char *vex_Directory_path(const char *a) { return vex_share(a); }
