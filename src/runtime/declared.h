/* The functions of the runtime used by files that come before their own.
   Needs: the types of values.h and async.h, and those of the program. */
#include "check/program.h"

static void vex_out_of_memory(void);
static void *vex_malloc(size_t size);
static void *vex_realloc(void *p, size_t size);
static void *vex_grow(void *items, size_t *size, size_t n, size_t least, size_t item);
static const char *vex_error_message(VexError e);
static const char *vex_integer_to_text(int64_t n);
static const char *vex_float_to_text(double f);
static char *vex_decimal_digits(char *end, vex_Decimal a);
static inline int vex_float_fifteen(double size, double least, uint64_t *digits);
static const char *vex_concat(int count, ...);
static const char *vex_join(int64_t length, const char **items, const char *separator);
static void *vex_alloc(size_t size);
static void *vex_resize(void *p, size_t size);
static void *vex_counted(vex_Head *h);
static vex_Head *vex_head(const void *p);
static void vex_release_Error(VexError a);
static void *vex_share_env(void *env);
static void vex_release_env(void *env);
static void vex_free(const void *p);
static void vex_retain(const void *p);
static int vex_drop(const void *p);
static int vex_only_user(const void *p);
static void *vex_room(void *p, int64_t length, size_t size);
static void *vex_copy(const void *p, int64_t length, size_t size);
static void *vex_fit(void *p, int64_t length, int64_t room, size_t size);
static int vex_nested_later(const void *p, void (*release)(const void *), const void *a, size_t size);
static void vex_nested_end(void);
static const char *vex_share(const char *p);
static void vex_release_text(const char *p);
static void vex_apart_retain(const void *p);
static const char *vex_apart_share(const char *p);
static void vex_apart_release_text(const char *p);
static int64_t vex_now(void);
static VexError vex_timeout_error(const char *what, int64_t microseconds, const char *end);
static void vex_fd_read_ahead(int fd);
