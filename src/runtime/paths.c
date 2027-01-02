/* Path: what is a valid one, and joining them.
   Needs: memory.c, concat.c, join.c. */
#include "base64.c"


/* Paths, files and folders: each is its path's text. A function given one only borrows
   it. A relative path starts from the folder the program runs from. */
static int vex_path_valid(const char *p) {
  size_t n = strlen(p);
  return n > 0 && (n == 1 || p[n - 1] != '/') && !strstr(p, "//");
}
/* A segment that is not written in the code is the name of a file or a folder, so it does not lead to
   the folder above either. */
static int vex_path_segment_valid(const char *s, int written) {
  return *s && !strchr(s, '/') && (written || (strcmp(s, ".") != 0 && strcmp(s, "..") != 0));
}
/* The path, or an InvalidPathError when there is none. */
static Result_Path_Error vex_path_result(const char *p) {
  if (!p) return (Result_Path_Error){ 0, 0, (VexError){ VEX_KIND_InvalidPathError, 0, 0 } };
  return (Result_Path_Error){ 1, p, (VexError){ 0, 0, 0 } };
}
static Result_Path_Error vex_String_to_path(const char *a) { return vex_path_result(vex_path_valid(a) ? vex_share(a) : 0); }
/* written has a '1' for each segment written in the code, and nothing for a list that is not. start is
   "/" for an absolute path, and "" for another. */
static Result_Path_Error vex_path_of_segments(int64_t length, const char **segments, const char *written, const char *start) {
  size_t known = strlen(written);
  if (length == 0) return vex_path_result(0);
  for (int64_t i = 0; i < length; i++)
    if (!vex_path_segment_valid(segments[i], (size_t)i < known && written[i] == '1')) return vex_path_result(0);
  const char *path = vex_join(length, segments, "/");
  if (!*start) return vex_path_result(path);
  const char *whole = vex_concat(2, start, path);
  vex_release_text(path);
  return vex_path_result(whole);
}
static const char *vex_path_join(const char *base, const char *segment) {
  return strcmp(base, "/") == 0 ? vex_concat(2, "/", segment) : vex_concat(3, base, "/", segment);
}
static Result_Path_Error vex_Path_join(const char *a, const char *segment) {
  return vex_path_result(vex_path_segment_valid(segment, 0) ? vex_path_join(a, segment) : 0);
}
static Result_Path_Error vex_Path_join_written(const char *a, const char *segment) {
  return vex_path_result(vex_path_segment_valid(segment, 1) ? vex_path_join(a, segment) : 0);
}
static int vex_Path_equals(const char *a, const char *b) { return strcmp(a, b) == 0; }
static const char *vex_Path_to_string(const char *a) { return vex_share(a); }
static const char *vex_File_path(const char *a) { return vex_share(a); }
static const char *vex_Directory_path(const char *a) { return vex_share(a); }
