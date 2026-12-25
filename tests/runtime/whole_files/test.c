/* A file is read straight into the block that its text, or its bytes, keep: a large one is
   in memory once, and never twice. Files of every size around those where the block is made
   or cut differently, then those whose size does not say how much there is to read: a pipe,
   one of /proc, and files that grow or shrink while they are read. The runtime is the one
   vexc wrote for main.vex, in main.c. */
#define _GNU_SOURCE
#include <errno.h>
#include <malloc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
/* What the program holds, in bytes, and the most it held. */
static long held, held_most;
static void *hold(void *p) {
  if (p && (held += (long)malloc_usable_size(p)) > held_most) held_most = held;
  return p;
}
static void let_go(void *p) {
  if (p) held -= (long)malloc_usable_size(p);
}
static void *counted_malloc(size_t n) { return hold(malloc(n)); }
static void *counted_realloc(void *p, size_t n) {
  let_go(p);
  return hold(realloc(p, n));
}
static void counted_free(void *p) {
  let_go(p);
  free(p);
}
/* What happens as a file is read: its first reads are interrupted, or give a few bytes, or
   something writes to it, or cuts it, before the second one. */
static enum { AS_IT_IS, INTERRUPTED, IN_PARTS, GROWING, SHRINKING, FAILING } happens;
static int reads;
static const char *read_path;
static ssize_t tried_read(int fd, void *to, size_t n) {
  reads++;
  if (happens == INTERRUPTED && reads % 2) {
    errno = EINTR;
    return -1;
  }
  if (happens == IN_PARTS && n > 700) n = 700;
  if (happens == GROWING && reads < 5) {
    FILE *f = fopen(read_path, "a");
    for (int i = 0; i < 1000; i++) fputs("more ", f);
    fclose(f);
  }
  if (happens == SHRINKING && reads == 1 && truncate(read_path, 100) != 0) return -1;
  if (happens == FAILING && reads == 2) {
    errno = EIO;
    return -1;
  }
  return read(fd, to, n);
}
#define malloc counted_malloc
#define realloc counted_realloc
#define free counted_free
#define read tried_read
#define main vex_program_main
#include "main.c"
#undef main
#undef malloc
#undef realloc
#undef free
#undef read

static int wrong = 0;
static void check(int ok, const char *what, long size) {
  if (ok) return;
  wrong++;
  printf("wrong: %s, for %ld bytes\n", what, size);
}

static char expected[4000000];
static void write_file(const char *path, long size) {
  FILE *f = fopen(path, "w");
  fwrite(expected, 1, (size_t)size, f);
  fclose(f);
}

/* Reads the file both ways. It holds size bytes, those expected; spare is how much more
   than them may be held, while reading and after. */
static void both(const char *path, long size, long spare) {
  long before = held;
  read_path = path;
  reads = 0;
  held_most = held;
  Result_Bytes_Error b = vex_File_bytes(path);
  check(b.ok && b.value.length == size && memcmp(b.value.items, expected, (size_t)size) == 0, "the bytes", size);
  check(held_most - before <= size + spare, "the memory held while reading bytes", size);
  if (b.ok) vex_free(b.value.items);
  check(held == before, "the memory left by bytes", size);
  if (happens == GROWING || happens == SHRINKING) return;
  reads = 0;
  held_most = held;
  Result_String_Error t = vex_File_content(path);
  check(t.ok && strlen(t.value) == (size_t)size && memcmp(t.value, expected, (size_t)size) == 0, "the text", size);
  check(held_most - before <= size + spare, "the memory held while reading a text", size);
  if (t.ok) vex_release_text(t.value);
  check(held == before, "the memory left by a text", size);
}

static void refused(const char *what, const char *bytes, size_t size) {
  long before = held;
  FILE *f = fopen("wrong.txt", "w");
  fwrite(bytes, 1, size, f);
  fclose(f);
  Result_String_Error t = vex_File_content("wrong.txt");
  check(!t.ok && t.error.kind == VEX_KIND_NotUtf8TextError && held == before, what, (long)size);
  Result_Bytes_Error b = vex_File_bytes("wrong.txt");
  check(b.ok && b.value.length == (int64_t)size && memcmp(b.value.items, bytes, size) == 0, what, (long)size);
  if (b.ok) vex_free(b.value.items);
}

int main(void) {
  /* What a block takes besides its bytes: its header, the 0 after them, and what malloc(3)
     rounds up, which is a page for a large one; or the room worth keeping. */
  const long spare = 8192;
  for (size_t i = 0; i < sizeof expected; i++) expected[i] = "a line of text\n"[i % 15];
  long sizes[] = { 0, 1, 2, 14, 15, 16, 17, 700, 1006, 1007, 1008, 1023, 1024, 1025, 4094, 4095, 4096, 4097, 6144, 65536, 3999999 };
  int count = (int)(sizeof sizes / sizeof *sizes);
  for (happens = AS_IT_IS; happens <= IN_PARTS; happens++)
    for (int i = 0; i < count; i++) {
      write_file("file.txt", sizes[i]);
      both("file.txt", sizes[i], spare);
    }
  printf("files of %d sizes, as they are, interrupted, and in parts: %d wrong\n", count, wrong);

  wrong = 0;
  happens = GROWING;
  for (int i = 0; i < count - 1; i++) {
    /* 5000 bytes come before each of the first 4 reads: all are read, or at least those
       that were there when the file was read up to its size. */
    write_file("file.txt", sizes[i]);
    read_path = "file.txt";
    reads = 0;
    long before = held;
    Result_Bytes_Error b = vex_File_bytes("file.txt");
    struct stat st;
    stat("file.txt", &st);
    int whole = b.ok && b.value.length == st.st_size && memcmp(b.value.items, expected, (size_t)sizes[i]) == 0;
    for (int64_t k = sizes[i]; whole && k < b.value.length; k++) whole = b.value.items[k] == (unsigned char)"more "[(k - sizes[i]) % 5];
    check(whole, "a file that grows", sizes[i]);
    if (b.ok) vex_free(b.value.items);
    check(held == before, "the memory left by a file that grows", sizes[i]);
  }
  happens = SHRINKING;
  write_file("file.txt", 3000000);
  both("file.txt", 100, 3000000 + spare);
  happens = FAILING;
  write_file("file.txt", 3000000);
  reads = 0;
  long before = held;
  Result_String_Error failed = vex_File_content("file.txt");
  check(!failed.ok && failed.error.kind == VEX_KIND_UnknownFileSystemError && held == before, "a file that cannot be read", 3000000);
  happens = AS_IT_IS;
  printf("files that grow, shrink, or fail as they are read: %d wrong\n", wrong);

  wrong = 0;
  mkfifo("pipe", 0600);
  for (int way = 0; way < 2; way++) {
    fflush(stdout);
    pid_t writer = fork();
    if (writer == 0) {
      write_file("pipe", 3000000);
      _exit(0);
    }
    before = held;
    held_most = held;
    if (way == 0) {
      Result_Bytes_Error b = vex_File_bytes("pipe");
      check(b.ok && b.value.length == 3000000 && memcmp(b.value.items, expected, 3000000) == 0, "the bytes of a pipe", 3000000);
      if (b.ok) vex_free(b.value.items);
    } else {
      Result_String_Error t = vex_File_content("pipe");
      check(t.ok && strlen(t.value) == 3000000 && memcmp(t.value, expected, 3000000) == 0, "the text of a pipe", 3000000);
      if (t.ok) vex_release_text(t.value);
    }
    check(held_most - before <= 3000000 + 3000000 / 2 + spare, "the memory held while reading a pipe", 3000000);
    check(held == before, "the memory left by a pipe", 3000000);
    waitpid(writer, 0, 0);
  }
  /* Its size is 0 for the system. */
  char version[4096];
  FILE *f = fopen("/proc/version", "r");
  size_t n = fread(version, 1, sizeof version - 1, f);
  fclose(f);
  version[n] = 0;
  Result_String_Error t = vex_File_content("/proc/version");
  check(n > 0 && t.ok && strcmp(t.value, version) == 0, "a file of /proc", (long)n);
  if (t.ok) vex_release_text(t.value);
  refused("not UTF-8", "caf\xe9", 4);
  refused("a letter cut at the end", "caf\xc3", 4);
  refused("a byte 0", "one\0two", 7);
  refused("a byte 0 at the end", "one\0", 4);
  printf("a pipe, /proc, and bytes that are not a text: %d wrong\n", wrong);

  write_file("large.txt", 3000000);
  fflush(stdout);
  pid_t program = fork();
  if (program == 0) {
    /* The program ends with exit(3). Its text may still be there while it reads the bytes:
       twice the file at most. */
    held = held_most = 0;
    int code = vex_program_main();
    printf("exit %d, it held the text and the bytes at most: %s\n", code, held_most < 6100000 ? "yes" : "no");
    if (held_most >= 6100000) printf("it held up to %ld bytes\n", held_most);
    exit(0);
  }
  waitpid(program, 0, 0);
  return 0;
}
