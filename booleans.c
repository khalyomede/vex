#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define VEX_KIND_OverflowError 1
#define VEX_KIND_BrokenPipeError 2
#define VEX_KIND_ConnectionResetError 3
#define VEX_KIND_DestinationUnavailableError 4
#define VEX_KIND_DeviceError 5
#define VEX_KIND_DeviceNotFoundError 6
#define VEX_KIND_DiskFullError 7
#define VEX_KIND_FileDescriptorUnavailableError 8
#define VEX_KIND_FileNotDownloadedError 9
#define VEX_KIND_FileTooLargeError 10
#define VEX_KIND_InvalidOutputError 11
#define VEX_KIND_NetworkDownError 12
#define VEX_KIND_NetworkUnreachableError 13
#define VEX_KIND_PermissionDeniedError 14
#define VEX_KIND_QuotaExceededError 15
#define VEX_KIND_SystemBuffersFullError 16
#define VEX_KIND_UnknownOutputError 17
typedef struct { int kind; int code; void *payload; } VexError;
typedef struct { int ok; int value; VexError error; } Result_Nothing_Error;
typedef struct { int ok; int64_t value; VexError error; } Result_Integer_Error;


static int vex_output_error_kind(int code) {
#ifdef EPIPE
  if (code == EPIPE) return VEX_KIND_BrokenPipeError;
#endif
#ifdef ECONNRESET
  if (code == ECONNRESET) return VEX_KIND_ConnectionResetError;
#endif
#ifdef EDESTADDRREQ
  if (code == EDESTADDRREQ) return VEX_KIND_DestinationUnavailableError;
#endif
#ifdef EIO
  if (code == EIO) return VEX_KIND_DeviceError;
#endif
#ifdef ENXIO
  if (code == ENXIO) return VEX_KIND_DeviceNotFoundError;
#endif
#ifdef ENOSPC
  if (code == ENOSPC) return VEX_KIND_DiskFullError;
#endif
#ifdef EBADF
  if (code == EBADF) return VEX_KIND_FileDescriptorUnavailableError;
#endif
#ifdef EDEADLK
  if (code == EDEADLK) return VEX_KIND_FileNotDownloadedError;
#endif
#ifdef EFBIG
  if (code == EFBIG) return VEX_KIND_FileTooLargeError;
#endif
#ifdef EINVAL
  if (code == EINVAL) return VEX_KIND_InvalidOutputError;
#endif
#ifdef ENETDOWN
  if (code == ENETDOWN) return VEX_KIND_NetworkDownError;
#endif
#ifdef ENETUNREACH
  if (code == ENETUNREACH) return VEX_KIND_NetworkUnreachableError;
#endif
#ifdef EPERM
  if (code == EPERM) return VEX_KIND_PermissionDeniedError;
#endif
#ifdef EACCES
  if (code == EACCES) return VEX_KIND_PermissionDeniedError;
#endif
#ifdef EDQUOT
  if (code == EDQUOT) return VEX_KIND_QuotaExceededError;
#endif
#ifdef ENOBUFS
  if (code == ENOBUFS) return VEX_KIND_SystemBuffersFullError;
#endif
  return VEX_KIND_UnknownOutputError;
}

static void vex_out_of_memory(void);

/* Output.log succeeds once the text and its newline are fully written. It writes with
   write(2), not stdio, so every failure is seen with its errno. An interrupted write
   is retried, and a full non-blocking output is waited for, as await promises. */
static Result_Nothing_Error vex_output_log(const char *message) {
  Result_Nothing_Error r = { 1, 0, { 0, 0 } };
  size_t length = strlen(message) + 1;
  char *line = malloc(length);
  if (!line) vex_out_of_memory();
  memcpy(line, message, length - 1);
  line[length - 1] = '\n';
  size_t written = 0;
  while (written < length) {
    ssize_t n = write(STDOUT_FILENO, line + written, length - written);
    if (n >= 0) {
      written += (size_t)n;
    } else if (errno == EINTR) {
      continue;
    } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
      struct pollfd ready = { STDOUT_FILENO, POLLOUT, 0 };
      poll(&ready, 1, -1);
    } else {
      r.ok = 0;
      r.error = (VexError){ vex_output_error_kind(errno), errno };
      break;
    }
  }
  free(line);
  return r;
}

static Result_Integer_Error vex_Integer_add(int64_t a, int64_t b) {
  Result_Integer_Error r = { 1, 0, { 0, 0 } };
  if (__builtin_add_overflow(a, b, &r.value)) {
    r.ok = 0;
    r.value = 0;
    r.error = (VexError){ VEX_KIND_OverflowError, 0 };
  }
  return r;
}

static int vex_Integer_equals(int64_t a, int64_t b) { return a == b; }
static int vex_Integer_is_less_than(int64_t a, int64_t b) { return a < b; }
static int vex_Integer_is_greater_than(int64_t a, int64_t b) { return a > b; }
static int vex_Integer_is_between(int64_t a, int64_t minimum, int64_t maximum) {
  return a >= minimum && a <= maximum;
}
static int vex_Float_equals(double a, double b) { return a == b; }
static int vex_Float_is_less_than(double a, double b) { return a < b; }
static int vex_Float_is_greater_than(double a, double b) { return a > b; }
static int vex_Float_is_between(double a, double minimum, double maximum) {
  return a >= minimum && a <= maximum;
}
static int vex_String_equals(const char *a, const char *b) { return strcmp(a, b) == 0; }
static int vex_Boolean_not(int a) { return !a; }
/* Functions, not && and ||: both sides are always evaluated, like any argument. */
static int vex_Boolean_and(int a, int b) { return a && b; }
static int vex_Boolean_or(int a, int b) { return a || b; }

static void vex_out_of_memory(void) {
  fputs("vex: out of memory\n", stderr);
  abort();
}

static const char *vex_integer_to_text(int64_t n) {
  char *s = malloc(21);
  if (!s) vex_out_of_memory();
  snprintf(s, 21, "%lld", (long long)n);
  return s;
}

/* 15 significant digits, and always a dot: 200.0 reads "200.0". The compiler formats
   Floats the same way when it runs a constructor at compile time. */
static const char *vex_float_to_text(double f) {
  char *s = malloc(32);
  if (!s) vex_out_of_memory();
  snprintf(s, 30, "%.15g", f);
  if (!strpbrk(s, ".e")) strcat(s, ".0");
  return s;
}

static const char *vex_concat(int count, ...) {
  va_list ap;
  size_t length = 0;
  va_start(ap, count);
  for (int i = 0; i < count; i++) length += strlen(va_arg(ap, const char *));
  va_end(ap);
  char *s = malloc(length + 1);
  if (!s) vex_out_of_memory();
  s[0] = '\0';
  va_start(ap, count);
  for (int i = 0; i < count; i++) strcat(s, va_arg(ap, const char *));
  va_end(ap);
  return s;
}

static int vex_f_is_adult(int64_t v_age);
static int vex_f_is_valid_longitude(int64_t v_value);
static Result_Nothing_Error vex_f_describe(const char * v_name, int64_t v_age);

static int vex_f_is_adult(int64_t v_age) {
  return ({ int64_t vex_t1 = v_age; int64_t vex_t2 = INT64_C(17); vex_Integer_is_greater_than(vex_t1, vex_t2); }); 
}

static int vex_f_is_valid_longitude(int64_t v_value) {
  int v_too_low = ({ int64_t vex_t3 = v_value; int64_t vex_t4 = INT64_C(-180); vex_Integer_is_less_than(vex_t3, vex_t4); }); 
  int v_too_high = ({ int64_t vex_t5 = v_value; int64_t vex_t6 = INT64_C(180); vex_Integer_is_greater_than(vex_t5, vex_t6); }); 
  return ({ int vex_t7 = ({ int vex_t8 = v_too_low; int vex_t9 = v_too_high; vex_Boolean_or(vex_t8, vex_t9); }); vex_Boolean_not(vex_t7); }); 
}

static Result_Nothing_Error vex_f_describe(const char * v_name, int64_t v_age) {
  const char * v_label = ({ int vex_t10 = ({ int64_t vex_t12 = v_age; vex_f_is_adult(vex_t12); }); const char * vex_t11; if (vex_t10) { vex_t11 = "an adult"; } else { vex_t11 = "a minor"; } vex_t11; }); 
  (void)(({ Result_Nothing_Error vex_t13 = vex_output_log(vex_concat(3, v_name, " is ", v_label)); if (!vex_t13.ok) return (Result_Nothing_Error){ .ok = 0, .error = vex_t13.error }; vex_t13.value; })); 
  return ((Result_Nothing_Error){ .ok = 1, .value = 0 }); 
}

int main(void) {
  /* A closed pipe must become Result.Error, not kill the program. */
  signal(SIGPIPE, SIG_IGN);
  Result_Nothing_Error v_described = ({ const char * vex_t14 = "Anwar"; int64_t vex_t15 = INT64_C(34); vex_f_describe(vex_t14, vex_t15); }); 
  return ({ Result_Nothing_Error vex_t16 = v_described; int vex_t17; if (vex_t16.ok) { vex_t17 = ({ int vex_t18 = ({ int64_t vex_t20 = INT64_C(200); vex_f_is_valid_longitude(vex_t20); }); int vex_t19; if (vex_t18) { vex_t19 = 0; } else { vex_t19 = 3; } vex_t19; }); } else { vex_t17 = 1; } vex_t17; }); 
}
