/* What the runtime asks of the system, and the first lines of every program: the headers it
   includes. VEX_EPOLL or VEX_KQUEUE says what tells the event loop which descriptors are ready
   (see waiting.c); with neither, or with VEX_USE_POLL defined, poll(2) does. The last headers
   are those of sockets, for the HTTP server and client, and of the limit on open files.
   Needs nothing. */

#ifdef __APPLE__
/* select(2) then takes descriptors above 1024 too: see vex_select. */
#define _DARWIN_UNLIMITED_SELECT 1
#endif
#include <errno.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <sys/stat.h>
#include <time.h>
#ifdef __APPLE__
#include <sys/random.h>
#include <sys/acl.h>
#include <sys/select.h>
#endif
#ifdef __linux__
#include <sys/syscall.h>
#include <sys/xattr.h>
#endif
#if defined(__linux__) && !defined(VEX_USE_POLL)
#include <sys/epoll.h>
#define VEX_EPOLL 1
#elif (defined(__APPLE__) || defined(__FreeBSD__) || defined(__OpenBSD__) || defined(__NetBSD__) || defined(__DragonFly__)) && !defined(VEX_USE_POLL)
#include <sys/event.h>
#define VEX_KQUEUE 1
#endif
/* In front of a function with digits on its stack: once they are on the stack of a function of
   the program, clang no longer jumps to the one that function ends with calling, and calls a
   million deep fill the stack. gcc still jumps, and is faster when it inlines. */
#ifdef __clang__
#define VEX_CLANG_APART __attribute__((noinline))
#else
#define VEX_CLANG_APART
#endif
#include <sys/socket.h>
#include <sys/resource.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <netdb.h>
