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
#define VEX_KIND_OutOfBoundError 18
typedef struct { int kind; int code; void *payload; } VexError;
typedef struct { int ok; int value; VexError error; } Result_Nothing_Error;
typedef struct { int ok; int64_t value; VexError error; } Result_Integer_Error;
typedef struct { double f_value; } vex_T_Longitude;
typedef struct { double f_value; } vex_P_OutOfBoundError;
typedef struct { int ok; vex_T_Longitude value; VexError error; } Result_Longitude_Error;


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

static const char * vex_m_OutOfBoundError_message(VexError v_error);
static Result_Longitude_Error vex_new_Longitude(double v_value);
static int vex_m_Longitude_is_east(vex_T_Longitude v_longitude);
static Result_Nothing_Error vex_f_describe(const char * v_name, double v_value);

static const char * vex_m_OutOfBoundError_message(VexError v_error) {
  return vex_concat(3, "The value must be between -180 and 180 (", vex_float_to_text(((vex_P_OutOfBoundError *)(v_error).payload)->f_value), ")."); 
}

static Result_Longitude_Error vex_new_Longitude(double v_value) {
  return ({ int vex_t1 = ({ double vex_t6 = v_value; double vex_t7 = -180.0; double vex_t8 = 180.0; vex_Float_is_between(vex_t6, vex_t7, vex_t8); }); Result_Longitude_Error vex_t2; if (vex_t1) { vex_t2 = ((Result_Longitude_Error){ .ok = 1, .value = ({ double vex_t5 = v_value; (vex_T_Longitude){ .f_value = vex_t5 }; }) }); } else { vex_t2 = ((Result_Longitude_Error){ .ok = 0, .error = ({ double vex_t3 = v_value; vex_P_OutOfBoundError *vex_t4 = malloc(sizeof *vex_t4); if (!vex_t4) vex_out_of_memory(); *vex_t4 = (vex_P_OutOfBoundError){ .f_value = vex_t3 }; (VexError){ VEX_KIND_OutOfBoundError, 0, vex_t4 }; }) }); } vex_t2; }); 
}

static int vex_m_Longitude_is_east(vex_T_Longitude v_longitude) {
  return ({ double vex_t9 = (v_longitude).f_value; double vex_t10 = 0.0; vex_Float_is_greater_than(vex_t9, vex_t10); }); 
}

static Result_Nothing_Error vex_f_describe(const char * v_name, double v_value) {
  vex_T_Longitude v_longitude = ({ Result_Longitude_Error vex_t11 = ({ double vex_t12 = v_value; vex_new_Longitude(vex_t12); }); if (!vex_t11.ok) return (Result_Nothing_Error){ .ok = 0, .error = vex_t11.error }; vex_t11.value; }); 
  const char * v_side = ({ int vex_t13 = ({ vex_T_Longitude vex_t15 = v_longitude; vex_m_Longitude_is_east(vex_t15); }); const char * vex_t14; if (vex_t13) { vex_t14 = "east"; } else { vex_t14 = "west"; } vex_t14; }); 
  (void)(({ Result_Nothing_Error vex_t16 = vex_output_log(vex_concat(6, v_name, " is at ", vex_float_to_text((v_longitude).f_value), ", ", v_side, " of Greenwich")); if (!vex_t16.ok) return (Result_Nothing_Error){ .ok = 0, .error = vex_t16.error }; vex_t16.value; })); 
  return ((Result_Nothing_Error){ .ok = 1, .value = 0 }); 
}

int main(void) {
  /* A closed pipe must become Result.Error, not kill the program. */
  signal(SIGPIPE, SIG_IGN);
  vex_T_Longitude v_greenwich = (({ double vex_t17 = 0.0; vex_new_Longitude(vex_t17); })).value; 
  Result_Nothing_Error v_paris = ({ const char * vex_t18 = "Paris"; double vex_t19 = 2.3521999999999998; vex_f_describe(vex_t18, vex_t19); }); 
  Result_Nothing_Error v_nowhere = ({ const char * vex_t20 = "Nowhere"; double vex_t21 = 200.0; vex_f_describe(vex_t20, vex_t21); }); 
  return ({ Result_Nothing_Error vex_t22 = v_paris; int vex_t23; if (vex_t22.ok) { vex_t23 = ({ Result_Nothing_Error vex_t24 = v_nowhere; int vex_t25; if (vex_t24.ok) { vex_t25 = ({ int vex_t31 = ({ vex_T_Longitude vex_t33 = v_greenwich; vex_m_Longitude_is_east(vex_t33); }); int vex_t32; if (vex_t31) { vex_t32 = 1; } else { vex_t32 = 0; } vex_t32; }); } else { VexError v_error = vex_t24.error; (void)v_error; vex_t25 = ({ VexError vex_t26 = v_error; int vex_t27; if (vex_t26.kind == VEX_KIND_OutOfBoundError) { VexError v_out_of_bound = vex_t26; (void)v_out_of_bound; vex_t27 = ({ Result_Nothing_Error vex_t28 = vex_output_log(({ VexError vex_t30 = v_out_of_bound; vex_m_OutOfBoundError_message(vex_t30); })); int vex_t29; if (vex_t28.ok) { vex_t29 = 3; } else { vex_t29 = 1; } vex_t29; }); } else { vex_t27 = 1; } vex_t27; }); } vex_t25; }); } else { vex_t23 = 1; } vex_t23; }); 
}
