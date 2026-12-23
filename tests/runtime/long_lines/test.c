/* Lines read from a file, then from the console's input, a part of 64 KB at a time: most
   parts end in the middle of a line, or of a letter of several bytes, and some lines are
   longer than a part. Each must be read whole, once and in order. The runtime is the one
   vexc wrote for main.vex, in main.c. */
#define main vex_program_main
#include "main.c"
#undef main

#define LINES 6000
#define PATH "long_lines.txt"
static char *line_text[LINES];
static size_t line_length[LINES];

/* Lines of every length up to 300 bytes, and a few around one part, two, and four. */
static size_t length_of(int i) {
  static const size_t around[] = { 65534, 65535, 65536, 65537, 131071, 131072, 131073, 262144 };
  if (i % 700 == 350) return around[i / 700 % 8];
  return (size_t)(i * 7919 % 301);
}
static int write_file(void) {
  FILE *f = fopen(PATH, "wb");
  if (!f) return 0;
  for (int i = 0; i < LINES; i++) {
    size_t n = line_length[i] = length_of(i);
    char *t = line_text[i] = malloc(n + 1);
    size_t k = 0;
    while (k < n) {
      if (k + 3 <= n && (k + i) % 5 == 0) { memcpy(t + k, "\xe2\x82\xac", 3); k += 3; }
      else { t[k] = (char)('a' + (k + i) % 26); k++; }
    }
    t[n] = '\0';
    fwrite(t, 1, n, f);
    /* The last line has no "\n". */
    if (i < LINES - 1) fputc('\n', f);
  }
  return fclose(f) == 0;
}
static int same(int i, const char *text) { return i < LINES && strcmp(text, line_text[i]) == 0; }

int main(void) {
  vex_leaks_start();
  if (!write_file()) return 2;

  const char *path = vex_concat(1, PATH);
  vex_LineReader r = vex_File_lines(path);
  vex_release_text(path);
  int read = 0, right = 0, twice = 0;
  for (;;) {
    Result_Maybe_Line_Error next = vex_LineReader_next(r);
    if (!next.ok) return 3;
    vex_Line *line = next.value.value;
    if (!line) break;
    right += same(read, line->text);
    /* The same reader gives the same line, even once the readers after it went further. */
    vex_LineReader after = vex_Line_next(*line);
    Result_Maybe_Line_Error further = vex_LineReader_next(after), again = vex_LineReader_next(r);
    if (further.ok && again.ok && again.value.value && strcmp(((vex_Line *)again.value.value)->text, line->text) == 0) twice++;
    vex_Line *made[3] = { line, further.value.value, again.value.value };
    for (int i = 0; i < 3; i++) {
      if (!made[i]) continue;
      vex_release_text(made[i]->text);
      vex_release_lines(made[i]->source);
      vex_free(made[i]);
    }
    vex_release_lines(r.source);
    r = after;
    read++;
  }
  printf("file: %d lines of %d, %d right, %d right when read again\n", read, LINES, right, twice);
  printf("room kept by the reader: %zu bytes\n", r.source->capacity);
  vex_release_lines(r.source);

  int fd = open(PATH, O_RDONLY);
  if (fd < 0 || dup2(fd, STDIN_FILENO) < 0) return 4;
  close(fd);
  read = right = 0;
  const char *text;
  VexError e;
  int found;
  while ((found = vex_input_read(&text, &e)) > 0) {
    right += same(read++, text);
    vex_release_text(text);
  }
  printf("input: %d lines of %d, %d right, then %s\n", read, LINES, right, found == 0 ? "the end" : "an error");
  unlink(PATH);
  for (int i = 0; i < LINES; i++) free(line_text[i]);
  return 0;
}
