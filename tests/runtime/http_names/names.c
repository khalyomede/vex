/* getaddrinfo(3) as slow as a name server far away, for the names of the test: it writes
   each one it is asked for in names.log. The other names, and the addresses in numbers, go
   to the system's. */
#include <dlfcn.h>
#include <fcntl.h>
#include <netdb.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>
static int names_real(const char *host, struct addrinfo **found) {
  int (*real)(const char *, const char *, const struct addrinfo *, struct addrinfo **) =
    (int (*)(const char *, const char *, const struct addrinfo *, struct addrinfo **))dlsym(RTLD_NEXT, "getaddrinfo");
  struct addrinfo hints;
  memset(&hints, 0, sizeof hints);
  hints.ai_flags = AI_NUMERICHOST;
  hints.ai_socktype = SOCK_STREAM;
  return real(host, 0, &hints, found);
}
int getaddrinfo(const char *host, const char *service, const struct addrinfo *hints, struct addrinfo **found) {
  size_t n = host ? strlen(host) : 0;
  if ((hints && hints->ai_flags & AI_NUMERICHOST) || n < 5 || strcmp(host + n - 5, ".test") != 0) {
    int (*real)(const char *, const char *, const struct addrinfo *, struct addrinfo **) =
      (int (*)(const char *, const char *, const struct addrinfo *, struct addrinfo **))dlsym(RTLD_NEXT, "getaddrinfo");
    return real(host, service, hints, found);
  }
  char line[80];
  int log = open("names.log", O_WRONLY | O_CREAT | O_APPEND, 0644);
  if (write(log, line, (size_t)snprintf(line, sizeof line, "%s\n", host)) < 0) {}
  close(log);
  if (strstr(host, "slow")) usleep(1500000);
  if (strstr(host, "crowd")) usleep(200000);
  if (strstr(host, "none")) return EAI_NONAME;
  if (!strstr(host, "many")) return names_real("127.0.0.1", found);
  /* Nothing listens on the first ones. */
  struct addrinfo **last = found;
  for (int i = 2; i < 14; i++) {
    char address[16];
    snprintf(address, sizeof address, "127.0.0.%d", i == 13 ? 1 : i);
    int failed = names_real(address, last);
    if (failed) return failed;
    last = &(*last)->ai_next;
  }
  return 0;
}
