/* What files hold, and what is left next to them, once a program changed them: when it could,
   and when a file may take 512 bytes at most, so that a part of the text fits, like on a full
   disk. The program is the one of main.vex, compiled, then run again by vexc --run, each time
   in a process of its own, told by its input what to do with folder/notes.txt. */
#define _GNU_SOURCE
#define main vex_program_main
#include "main.c"
#undef main
#include <sys/wait.h>

#define NOBODY 65534
static int run = 0;
static ino_t before;
static void put(const char *path, const char *text, int mode) {
  FILE *f = fopen(path, "w");
  if (!f || fputs(text, f) < 0 || fclose(f) != 0 || chmod(path, (mode_t)mode) != 0) printf("cannot make %s\n", path);
}
/* An empty folder, with a file, and nothing next to it. */
static void prepare(const char *text, int mode) {
  if (system("rm -rf folder other && mkdir folder other && chmod 777 folder other")) printf("cannot prepare\n");
  put("folder/notes.txt", text, mode);
}
/* Runs the program, with at most that many bytes in a file when limit is not 0. */
static void change(const char *how, int limit, int user) {
  struct stat st;
  before = stat("folder/notes.txt", &st) == 0 ? st.st_ino : 0;
  fflush(stdout);
  pid_t pid = fork();
  if (pid == 0) {
    FILE *f = fopen("input", "w");
    fputs(how, f);
    fclose(f);
    if (dup2(open("input", O_RDONLY), STDIN_FILENO) < 0) _exit(1);
    setenv("VEX_LEAKS", "leaks", 1);
    if (limit) {
      struct rlimit r = { (rlim_t)limit, (rlim_t)limit };
      signal(SIGXFSZ, SIG_IGN);
      setrlimit(RLIMIT_FSIZE, &r);
    }
    if (user && (setgid((gid_t)user) != 0 || setuid((uid_t)user) != 0)) _exit(1);
    if (!run) exit(vex_program_main());
    execl("./vexc_here", "vexc", "--run", "main.vex", (char *)0);
    _exit(127);
  }
  int status;
  waitpid(pid, &status, 0);
  long long left = 0;
  FILE *f = run ? 0 : fopen("leaks", "r");
  if (f && fscanf(f, "%lld", &left) != 1) left = -1;
  if (f) fclose(f);
  unlink("leaks");
  if (status || left) printf("exit %d, %lld values alive\n", status, left);
}
/* What a file holds, the long text shortened and each 0 shown, and who may use it; then what
   else is there. */
static void show(const char *path) {
  char text[4096] = "", *p = text;
  struct stat st;
  FILE *f = fopen(path, "r");
  if (!f || stat(path, &st) != 0) {
    printf("  no %s\n", path);
    return;
  }
  const char *end = text + fread(text, 1, sizeof text - 1, f);
  fclose(f);
  printf("  %s, %o, of %d:%d, %s:", path, (unsigned)st.st_mode & 07777, (int)st.st_uid, (int)st.st_gid, st.st_ino == before ? "the same file" : "a new file");
  for (; p < end; p++) {
    int times = 0;
    while (strncmp(p, "0123456789abcde ", 16) == 0) p += 16, times++;
    if (times) printf(" [%d times 16 bytes]", times), p--;
    else if (*p == '.') {
      while (*p == '.') p++, times++;
      printf(" [%d dots]", times), p--;
    } else if (*p == '\n') printf("\\n");
    else if (!*p) printf(" [a 0]");
    else printf("%s%c", p == text ? " " : "", *p);
  }
  printf("\n");
}
static void look(void) {
  show("folder/notes.txt");
  fflush(stdout);
  if (system("ls -A folder | grep -v '^notes.txt$' | sed 's/^/  next to it: /'")) {}
}

int main(void) {
  struct stat st;
  alarm(100);
  /* From this folder, since who runs it later may not enter those that lead to vexc. */
  if (system("cp \"$(command -v vexc)\" vexc_here && chmod 755 vexc_here") != 0) printf("no vexc\n");
  for (run = 0; run < 2; run++) {
    printf("== %s ==\n", run ? "vexc --run" : "compiled");
    put("input", "", 0666);
    put("leaks", "", 0666);
    chmod(".", 0777);
    umask(0);

    printf("overwritten by a new file, with the same permissions and owner\n");
    prepare("the old text", 0640);
    if (chown("folder/notes.txt", 1234, 4321) != 0) printf("cannot give the file\n");
    change("overwrite", 0, 0);
    look();
    change("empty", 0, 0);
    look();

    printf("a text too long: the old one stays\n");
    prepare("the old text", 0644);
    change("overwrite", 512, 0);
    look();

    printf("through a link\n");
    prepare("the old text", 0644);
    if (rename("folder/notes.txt", "other/shared.txt") != 0 || symlink("../other/shared.txt", "folder/notes.txt") != 0) printf("cannot link\n");
    change("overwrite", 0, 0);
    look();
    printf("  still a link: %s\n", lstat("folder/notes.txt", &st) == 0 && S_ISLNK(st.st_mode) ? "yes" : "no");
    show("other/shared.txt");

    printf("with two names, both lead to the new text\n");
    prepare("the old text", 0644);
    if (link("folder/notes.txt", "other/same.txt") != 0) printf("cannot link\n");
    change("overwrite", 0, 0);
    look();
    show("other/same.txt");

    printf("with two names, a text too long: the old one stays\n");
    prepare("the old text", 0644);
    if (link("folder/notes.txt", "other/same.txt") != 0) printf("cannot link\n");
    change("overwrite", 512, 0);
    look();
    change("empty", 512, 0);
    look();

    printf("in a folder where no file can be made\n");
    prepare("the old text", 0666);
    chmod("folder", 0555);
    change("overwrite", 512, NOBODY);
    look();
    change("overwrite", 0, NOBODY);
    look();

    printf("a file of someone else, who allows it\n");
    prepare("the old text", 0666);
    change("overwrite", 0, NOBODY);
    look();
    printf("a file of someone else, who does not\n");
    prepare("the old text", 0644);
    change("overwrite", 0, NOBODY);
    look();

    printf("while the program has a writer open on it\n");
    prepare("the old text, ", 0644);
    change("lines over", 0, 0);
    look();
    printf("while it has one, a text too long\n");
    prepare("the old text, ", 0644);
    change("lines over", 512, 0);
    look();

    /* 112 bytes fit, then 12. */
    char text[501];
    memset(text, '.', 500);
    text[500] = 0;
    printf("a line of which a part fits, then a short one\n");
    prepare(text + 100, 0644);
    change("lines", 512, 0);
    look();
    printf("a text added, of which a part fits, then a short one\n");
    put("folder/notes.txt", text, 0644);
    change("append", 512, 0);
    look();

    printf("a new file, of which a part fits, then a short one\n");
    prepare("", 0644);
    unlink("folder/notes.txt");
    change("create", 512, 0);
    look();
    printf("a new file, when there is one: it stays\n");
    change("create", 512, 0);
    look();

    printf("the same with bytes, which start with a 0\n");
    prepare("the old text", 0640);
    change("overwrite bytes", 0, 0);
    look();
    prepare("the old text", 0644);
    change("overwrite bytes", 512, 0);
    look();
    if (link("folder/notes.txt", "other/same.txt") != 0) printf("cannot link\n");
    change("overwrite bytes", 512, 0);
    look();
    change("overwrite bytes", 0, 0);
    look();
    prepare(text + 100, 0644);
    change("write bytes", 512, 0);
    look();
    put("folder/notes.txt", text, 0644);
    change("append bytes", 512, 0);
    look();
    prepare("", 0644);
    unlink("folder/notes.txt");
    change("create bytes", 512, 0);
    look();

    printf("copied, with the same permissions\n");
    prepare("a script", 0751);
    change("copy", 0, 0);
    show("other/copy.txt");
    prepare("only to be read", 0444);
    change("copy", 0, 0);
    show("other/copy.txt");
    printf("a copy of which a part fits: none is left\n");
    prepare(text, 0644);
    if (system("cat folder/notes.txt folder/notes.txt > other/both && mv other/both folder/notes.txt")) printf("cannot prepare\n");
    change("copy", 512, 0);
    show("other/copy.txt");

    printf("no disk to fill\n");
    prepare("", 0644);
    if (unlink("folder/notes.txt") != 0 || symlink("/dev/full", "folder/notes.txt") != 0) printf("cannot link\n");
    change("append", 0, 0);
    change("append bytes", 0, 0);
    change("overwrite", 0, 0);
    change("overwrite bytes", 0, 0);
    if (unlink("folder/notes.txt") != 0 || symlink("/dev/null", "folder/notes.txt") != 0) printf("cannot link\n");
    change("overwrite", 0, 0);
    if (stat("/dev/null", &st) != 0 || !S_ISCHR(st.st_mode)) printf("/dev/null was replaced\n");
  }
  return 0;
}
