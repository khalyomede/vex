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

#define VEX_KIND_OverflowError 1
#define VEX_KIND_DivisionByZeroError 2
#define VEX_KIND_AssertionError 3
#define VEX_KIND_ConversionError 4
#define VEX_KIND_BrokenPipeError 5
#define VEX_KIND_ConnectionResetError 6
#define VEX_KIND_DestinationUnavailableError 7
#define VEX_KIND_DeviceError 8
#define VEX_KIND_DeviceNotFoundError 9
#define VEX_KIND_DiskFullError 10
#define VEX_KIND_FileDescriptorUnavailableError 11
#define VEX_KIND_FileNotDownloadedError 12
#define VEX_KIND_FileTooLargeError 13
#define VEX_KIND_InvalidOutputError 14
#define VEX_KIND_NetworkDownError 15
#define VEX_KIND_NetworkUnreachableError 16
#define VEX_KIND_PermissionDeniedError 17
#define VEX_KIND_QuotaExceededError 18
#define VEX_KIND_SystemBuffersFullError 19
#define VEX_KIND_UnknownOutputError 20
typedef struct { int kind; int code; void *payload; } VexError;
typedef struct { int ok; int value; VexError error; } Result_Nothing_Error;
typedef struct { int ok; int64_t value; VexError error; } Result_Integer_Error;
typedef struct { int64_t length; void *items; } vex_List_Test;
typedef struct { int ok; double value; VexError error; } Result_Float_Error;
typedef struct { int64_t length; void *items; } vex_List_String;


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
static const char *vex_error_message(VexError e);
static const char *vex_integer_to_text(int64_t n);
static const char *vex_float_to_text(double f);
static const char *vex_concat(int count, ...);
static void *vex_alloc(size_t size);

/* A test: its name, and its function with the values that function uses. */
typedef struct { const char *name; Result_Nothing_Error (*run)(void *); void *env; } vex_Test;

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

static Result_Integer_Error vex_integer_error(int kind) {
  return (Result_Integer_Error){ 0, 0, (VexError){ kind, 0, 0 } };
}
static Result_Integer_Error vex_Integer_subtract(int64_t a, int64_t b) {
  Result_Integer_Error r = { 1, 0, { 0, 0, 0 } };
  if (__builtin_sub_overflow(a, b, &r.value)) return vex_integer_error(VEX_KIND_OverflowError);
  return r;
}
static Result_Integer_Error vex_Integer_multiply(int64_t a, int64_t b) {
  Result_Integer_Error r = { 1, 0, { 0, 0, 0 } };
  if (__builtin_mul_overflow(a, b, &r.value)) return vex_integer_error(VEX_KIND_OverflowError);
  return r;
}
static Result_Integer_Error vex_Integer_divide(int64_t a, int64_t b) {
  if (b == 0) return vex_integer_error(VEX_KIND_DivisionByZeroError);
  if (a == INT64_MIN && b == -1) return vex_integer_error(VEX_KIND_OverflowError);
  return (Result_Integer_Error){ 1, a / b, { 0, 0, 0 } };
}
static Result_Integer_Error vex_Integer_remainder(int64_t a, int64_t b) {
  if (b == 0) return vex_integer_error(VEX_KIND_DivisionByZeroError);
  /* INT64_MIN % -1 is undefined in C, and always 0. */
  if (b == -1) return (Result_Integer_Error){ 1, 0, { 0, 0, 0 } };
  return (Result_Integer_Error){ 1, a % b, { 0, 0, 0 } };
}

/* A Float is always finite, and -0.0 is 0.0. */
static Result_Float_Error vex_float_result(double x) {
  if (!isfinite(x)) return (Result_Float_Error){ 0, 0.0, (VexError){ VEX_KIND_OverflowError, 0, 0 } };
  return (Result_Float_Error){ 1, x == 0.0 ? 0.0 : x, { 0, 0, 0 } };
}
static Result_Float_Error vex_Float_add(double a, double b) { return vex_float_result(a + b); }
static Result_Float_Error vex_Float_subtract(double a, double b) { return vex_float_result(a - b); }
static Result_Float_Error vex_Float_multiply(double a, double b) { return vex_float_result(a * b); }
static Result_Float_Error vex_Float_divide(double a, double b) {
  if (b == 0.0) return (Result_Float_Error){ 0, 0.0, (VexError){ VEX_KIND_DivisionByZeroError, 0, 0 } };
  return vex_float_result(a / b);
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
/* Characters, not bytes: every byte that does not continue a UTF-8 character starts one. */
static int64_t vex_String_length(const char *a) {
  int64_t n = 0;
  for (; *a; a++) if ((*a & 0xC0) != 0x80) n++;
  return n;
}
static int vex_String_is_empty(const char *a) { return a[0] == '\0'; }
static int vex_String_contains(const char *a, const char *b) { return strstr(a, b) != 0; }
static int vex_String_starts_with(const char *a, const char *b) { return strncmp(a, b, strlen(b)) == 0; }
static int vex_String_ends_with(const char *a, const char *b) {
  size_t la = strlen(a), lb = strlen(b);
  return lb <= la && strcmp(a + la - lb, b) == 0;
}
static char *vex_string_part(const char *from, size_t length) {
  char *s = malloc(length + 1);
  if (!s) vex_out_of_memory();
  memcpy(s, from, length);
  s[length] = '\0';
  return s;
}
static vex_List_String vex_String_split(const char *a, const char *separator) {
  size_t ls = strlen(separator), count = 1;
  if (ls == 0) {
    count = 0;
    for (const char *p = a; *p; p++) if ((*p & 0xC0) != 0x80) count++;
  } else {
    for (const char *p = strstr(a, separator); p; p = strstr(p + ls, separator)) count++;
  }
  const char **items = malloc((count ? count : 1) * sizeof *items);
  if (!items) vex_out_of_memory();
  size_t i = 0;
  if (ls == 0) {
    for (const char *p = a; *p;) {
      const char *q = p + 1;
      while ((*q & 0xC0) == 0x80) q++;
      items[i++] = vex_string_part(p, q - p);
      p = q;
    }
  } else {
    const char *start = a;
    for (const char *p = strstr(a, separator); p; p = strstr(start, separator)) {
      items[i++] = vex_string_part(start, p - start);
      start = p + ls;
    }
    items[i++] = vex_string_part(start, strlen(start));
  }
  return (vex_List_String){ (int64_t)count, items };
}
static int vex_Boolean_equals(int a, int b) { return (!a) == (!b); }
static const char *vex_Integer_to_string(int64_t a) { return vex_integer_to_text(a); }
static const char *vex_Float_to_string(double a) { return vex_float_to_text(a); }
static double vex_Integer_to_float(int64_t a) { return (double)a; }
/* A number written the way Vex writes one: -12, or 2.5 when decimals are allowed. */
static int vex_number_text(const char *s, int decimals) {
  const char *p = s + (*s == '-');
  const char *q = p;
  while (*q >= '0' && *q <= '9') q++;
  if (q == p) return 0;
  if (*q == '\0') return 1;
  if (!decimals || *q != '.') return 0;
  const char *r = ++q;
  while (*r >= '0' && *r <= '9') r++;
  return r > q && *r == '\0';
}
static Result_Integer_Error vex_String_to_integer(const char *a) {
  if (!vex_number_text(a, 0)) return vex_integer_error(VEX_KIND_ConversionError);
  errno = 0;
  long long n = strtoll(a, 0, 10);
  if (errno == ERANGE) return vex_integer_error(VEX_KIND_ConversionError);
  return (Result_Integer_Error){ 1, (int64_t)n, { 0, 0, 0 } };
}
static Result_Float_Error vex_String_to_float(const char *a) {
  double f = vex_number_text(a, 1) ? strtod(a, 0) : NAN;
  if (!isfinite(f)) return (Result_Float_Error){ 0, 0.0, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
  return (Result_Float_Error){ 1, f == 0.0 ? 0.0 : f, { 0, 0, 0 } };
}
/* An Integer holds -2^63 up to 2^63 - 1. */
static Result_Integer_Error vex_float_to_integer(double r) {
  if (!(r >= -9223372036854775808.0 && r < 9223372036854775808.0)) return vex_integer_error(VEX_KIND_OverflowError);
  return (Result_Integer_Error){ 1, (int64_t)r, { 0, 0, 0 } };
}
static Result_Integer_Error vex_Float_round(double a) { return vex_float_to_integer(round(a)); }
static Result_Integer_Error vex_Float_floor(double a) { return vex_float_to_integer(floor(a)); }
static Result_Integer_Error vex_Float_ceil(double a) { return vex_float_to_integer(ceil(a)); }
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

/* Every list's items are allocated here; an empty list still gets a valid pointer. */
static void *vex_alloc(size_t size) {
  void *p = malloc(size ? size : 1);
  if (!p) vex_out_of_memory();
  return p;
}

static const char *vex_join(int64_t length, const char **items, const char *separator) {
  size_t total = 1, gap = strlen(separator);
  for (int64_t i = 0; i < length; i++) total += strlen(items[i]) + (i ? gap : 0);
  char *s = vex_alloc(total), *end = s;
  for (int64_t i = 0; i < length; i++) {
    if (i) { memcpy(end, separator, gap); end += gap; }
    size_t n = strlen(items[i]);
    memcpy(end, items[i], n);
    end += n;
  }
  *end = '\0';
  return s;
}

/* Assertions: Result.Ok, or an AssertionError whose payload is the message. */
static Result_Nothing_Error vex_assertion(int passed, const char *message) {
  if (passed) return (Result_Nothing_Error){ 1, 0, { 0, 0, 0 } };
  return (Result_Nothing_Error){ 0, 0, (VexError){ VEX_KIND_AssertionError, 0, (void *)message } };
}
static const char *vex_boolean_text(int b) { return b ? "Boolean.True" : "Boolean.False"; }
static const char *vex_quoted(const char *s) { return vex_concat(3, "\"", s, "\""); }
static Result_Nothing_Error vex_assert_true(int value) {
  return vex_assertion(value, "Expected Boolean.True, but got Boolean.False.");
}
static Result_Nothing_Error vex_assert_fail(const char *message) { return vex_assertion(0, message); }
static Result_Nothing_Error vex_assert_false(int value) {
  return vex_assertion(!value, "Expected Boolean.False, but got Boolean.True.");
}
#define VEX_ASSERT_EQUAL(Name, CType, Same, Text) \
  static Result_Nothing_Error vex_assert_equal_##Name(CType actual, CType expected) { \
    if (Same) return vex_assertion(1, 0); \
    return vex_assertion(0, vex_concat(5, "Expected ", Text(expected), ", but got ", Text(actual), ".")); \
  }
VEX_ASSERT_EQUAL(Integer, int64_t, actual == expected, vex_integer_to_text)
VEX_ASSERT_EQUAL(Float, double, actual == expected, vex_float_to_text)
VEX_ASSERT_EQUAL(String, const char *, strcmp(actual, expected) == 0, vex_quoted)
VEX_ASSERT_EQUAL(Boolean, int, (!actual) == (!expected), vex_boolean_text)

/* Test.run: runs each test in order, prints one line for it, then a summary. The exit
   code is 0 when every test passed, 1 otherwise, or when the output failed. */
static int vex_test_run(int64_t length, void *items) {
  vex_Test *tests = items;
  int64_t passed = 0, failed = 0;
  int output_ok = 1;
  for (int64_t i = 0; i < length; i++) {
    Result_Nothing_Error r = tests[i].run(tests[i].env);
    const char *line;
    if (r.ok) { passed++; line = vex_concat(2, "\xe2\x9c\x93 ", tests[i].name); }
    else { failed++; line = vex_concat(4, "\xe2\x9c\x97 ", tests[i].name, ": ", vex_error_message(r.error)); }
    if (!vex_output_log(line).ok) output_ok = 0;
  }
  const char *summary = vex_concat(4, vex_integer_to_text(passed), " passed, ", vex_integer_to_text(failed), " failed");
  if (!vex_output_log(summary).ok) output_ok = 0;
  return failed == 0 && output_ok ? 0 : 1;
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


static const char *vex_error_message(VexError e) {
  switch (e.kind) {
  case VEX_KIND_OverflowError: return "The result is too large for its type.";
  case VEX_KIND_DivisionByZeroError: return "A number was divided by zero.";
  case VEX_KIND_AssertionError: return e.payload ? (const char *)e.payload : "An assertion failed.";
  case VEX_KIND_ConversionError: return "The text is not a number, or the number does not fit.";
  case VEX_KIND_BrokenPipeError: return "The output was closed before everything was written.";
  case VEX_KIND_ConnectionResetError: return "The connection was reset.";
  case VEX_KIND_DestinationUnavailableError: return "The output has no destination.";
  case VEX_KIND_DeviceError: return "The device failed to write.";
  case VEX_KIND_DeviceNotFoundError: return "The output device does not exist.";
  case VEX_KIND_DiskFullError: return "The disk is full.";
  case VEX_KIND_FileDescriptorUnavailableError: return "The output is not open.";
  case VEX_KIND_FileNotDownloadedError: return "The file is not downloaded yet.";
  case VEX_KIND_FileTooLargeError: return "The file is too large.";
  case VEX_KIND_InvalidOutputError: return "This output cannot be written to.";
  case VEX_KIND_NetworkDownError: return "The network is down.";
  case VEX_KIND_NetworkUnreachableError: return "The network cannot be reached.";
  case VEX_KIND_PermissionDeniedError: return "Writing was not permitted.";
  case VEX_KIND_QuotaExceededError: return "The disk quota is exceeded.";
  case VEX_KIND_SystemBuffersFullError: return "The system has no buffer space left.";
  case VEX_KIND_UnknownOutputError: return "Writing to the output failed.";
  }
  return "An error occurred.";
}

int main(void) {
  /* A closed pipe must become Result.Error, not kill the program. */
  signal(SIGPIPE, SIG_IGN);
  return ({ Result_Nothing_Error vex_t1 = vex_output_log("This is awesome"); int vex_t2; if (vex_t1.ok) { vex_t2 = 0; } else { vex_t2 = 1; } vex_t2; }); 
}
