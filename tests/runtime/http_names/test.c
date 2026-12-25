/* Looking names up, with a getaddrinfo(3) of the test's own (names.c): the program of
   main.vex is run here, compiled, then by vexc --run, given names.c as a library. A child
   process is the server. At the end nothing is left: no thread, no descriptor, no address
   found, and no process. */
#define _GNU_SOURCE
#define main vex_program_main
#include "main.c"
#undef main
#include <arpa/inet.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include "names.c"

static void serve(void) {
  int server = socket(AF_INET, SOCK_STREAM, 0), one = 1;
  setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
  struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons(18102), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
  if (bind(server, (struct sockaddr *)&a, sizeof a) != 0 || listen(server, 200) != 0) {
    printf("could not listen\n");
    fflush(stdout);
    _exit(1);
  }
  pid_t child = fork();
  if (child) {
    close(server);
    return;
  }
  prctl(PR_SET_PDEATHSIG, SIGKILL);
  for (;;) {
    char in[1024];
    size_t len = 0;
    int fd = accept(server, 0, 0);
    while (len < sizeof in && !(len >= 4 && memcmp(in + len - 4, "\r\n\r\n", 4) == 0)) {
      ssize_t n = read(fd, in + len, sizeof in - len);
      if (n <= 0) break;
      len += (size_t)n;
    }
    static const char answer[] = "HTTP/1.1 200 OK\r\ncontent-length: 0\r\n\r\n";
    if (write(fd, answer, sizeof answer - 1) < 0) {}
    close(fd);
  }
}
static int descriptors(void) {
  int n = 0;
  DIR *d = opendir("/proc/self/fd");
  while (d && readdir(d)) n++;
  if (d) closedir(d);
  return n;
}
/* How many times each name was looked up, when it is not once. */
static void show_names(void) {
  static char names[200][32];
  int n = 0;
  FILE *f = fopen("names.log", "r");
  while (f && n < 200 && fscanf(f, "%31s", names[n]) == 1) n++;
  if (f) fclose(f);
  printf("%d lookups\n", n);
  for (int i = 0; i < n; i++) {
    int times = 0, first = 1;
    for (int k = 0; k < n; k++)
      if (strcmp(names[k], names[i]) == 0) {
        times++;
        if (k < i) first = 0;
      }
    if (first && times > 1) printf("%s: %d times\n", names[i], times);
  }
  unlink("names.log");
}

int main(void) {
  serve();
  /* What a lookup of vexc --run left would become a child of this process. */
  prctl(PR_SET_CHILD_SUBREAPER, 1);
  printf("== compiled ==\n");
  int before = descriptors();
  int code = vex_program_main();
  /* The names given up are still looked up, by threads that then free them. */
  for (int i = 0; i < 300; i++) {
    pthread_mutex_lock(&vex_lookup_queue.lock);
    int threads = vex_lookup_queue.threads;
    pthread_mutex_unlock(&vex_lookup_queue.lock);
    if (!threads) break;
    usleep(10000);
  }
  /* The two ends of the signals' pipe stay open. */
  printf("exit %d, %d threads, %d lookups and %d descriptors left\n", code, vex_lookup_queue.threads, vex_lookups != 0 || vex_lookup_queue.first != 0, descriptors() - before - 2);
  show_names();
  printf("== vexc --run ==\n");
  fflush(stdout);
  if (system("cc -shared -fPIC -o names.so names.c -ldl") != 0) printf("names.c does not compile\n");
  pid_t client = fork();
  if (client == 0) {
    setenv("LD_PRELOAD", "./names.so", 1);
    execlp("vexc", "vexc", "--run", "main.vex", (char *)0);
    _exit(127);
  }
  int status;
  waitpid(client, &status, 0);
  printf("exit %d\n", WIFEXITED(status) ? WEXITSTATUS(status) : -1);
  /* The server alone is left. */
  int left = 0;
  FILE *f = popen("cat /proc/[0-9]*/stat 2>/dev/null", "r");
  char line[1024];
  while (f && fgets(line, sizeof line, f)) {
    char *end = strrchr(line, ')');
    if (end && atoi(end + 4) == getpid() && !strstr(line, "(sh)") && !strstr(line, "(cat)")) left++;
  }
  if (f) pclose(f);
  printf("%d processes left\n", left - 1);
  show_names();
  return 0;
}
