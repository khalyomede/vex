/* What generate writes of its own before the runtime, from the types of the program and from
   the tables of vexc.ml: an example of it, no part of any program, so that an editor or a C
   compiler can read a file of the runtime alone, with those it includes. These two include
   all the others, so this reads the whole runtime, from its folder:

     cc @compile_flags.txt -fsyntax-only main_several_tasks.c main_one_task.c

   tests/run.sh does it. When it misses a name, the runtime uses more of what generate
   writes, to add here. */
#include "../async.h"

/* The errors, by number: every one of all_kinds in a program. */
enum {
  VEX_KIND_AccessDeniedError, VEX_KIND_AddressError, VEX_KIND_AssertionError,
  VEX_KIND_ConnectionLostError, VEX_KIND_ConnectionRefusedError, VEX_KIND_ConnectionResetError,
  VEX_KIND_ConversionError, VEX_KIND_DirectoryAlreadyExistsError,
  VEX_KIND_DirectoryNotEmptyError, VEX_KIND_DirectoryNotFoundError, VEX_KIND_DiskFullError,
  VEX_KIND_DivisionByZeroError, VEX_KIND_EmptyRangeError, VEX_KIND_FileAlreadyExistsError,
  VEX_KIND_FileNotFoundError, VEX_KIND_HostNotFoundError, VEX_KIND_InvalidHeaderError,
  VEX_KIND_InvalidPathError, VEX_KIND_InvalidResponseError, VEX_KIND_InvalidUrlError,
  VEX_KIND_UrlSchemeError, VEX_KIND_DuplicateKeyError, VEX_KIND_JsonContentTypeError,
  VEX_KIND_JsonDuplicateKeyError, VEX_KIND_JsonMissingFieldError, VEX_KIND_JsonNotUtf8Error,
  VEX_KIND_JsonNumberError, VEX_KIND_JsonSyntaxError, VEX_KIND_JsonTypeError,
  VEX_KIND_JsonVariantError, VEX_KIND_NegativeDurationError, VEX_KIND_NegativeFileSizeError,
  VEX_KIND_NegativeLengthError, VEX_KIND_NotADirectoryError, VEX_KIND_NotAFileError,
  VEX_KIND_NotUtf8TextError, VEX_KIND_OverflowError, VEX_KIND_ParentDirectoryNotFoundError,
  VEX_KIND_PortInUseError, VEX_KIND_PortPermissionError, VEX_KIND_ResponseTooLargeError,
  VEX_KIND_TimeoutError, VEX_KIND_UnknownFileSystemError, VEX_KIND_UnknownInputError,
  VEX_KIND_WebSocketClosedError, VEX_KIND_WebSocketProtocolError,
  VEX_KIND_WebSocketRefusedError, VEX_KIND_InvalidDateError, VEX_KIND_InvalidTimeError,
  VEX_KIND_NegativePeriodError, VEX_KIND_InvalidPortError, VEX_KIND_MissingDayError, VEX_KIND_SkippedTimeError,
  VEX_KIND_RepeatedTimeError, VEX_KIND_InvalidCertificateError, VEX_KIND_CertificateError,
  VEX_KIND_TlsProtocolError, VEX_KIND_RedirectError, VEX_KIND_ConnectionBusyError,
  VEX_KIND_DifferentLengthsError, VEX_KIND_NotADatabaseError,
};
static int vex_output_error_kind(int code) { return code; }
static const char *vex_error_message(VexError e) { return e.payload; }
static void vex_release_Error(VexError a) { (void)a; }

/* Results, lists and Maybes. */
#define RESULT(Name, Type) typedef struct { int ok; Type value; VexError error; } Result_##Name##_Error
#define LIST(Name) typedef struct { int64_t length; void *items; } vex_List_##Name
#define MAYBE(Name) typedef struct { void *value; } vex_Maybe_##Name
#define TAG(Name) typedef struct { int tag; } vex_E_##Name
RESULT(Nothing, int);
RESULT(Integer, int64_t);
RESULT(Float, double);
RESULT(Decimal, vex_Decimal);
RESULT(String, const char *);
RESULT(Symbol, const char *);
RESULT(Bytes, vex_Bytes);
RESULT(Path, const char *);
RESULT(FileWriter, vex_FileWriter);
RESULT(Tls, vex_Tls);
LIST(String);
LIST(Symbol);
LIST(Integer);
LIST(File);
RESULT(List_File, vex_List_File);
MAYBE(String);
MAYBE(Integer);
MAYBE(Line);
MAYBE(InputLine);
RESULT(Maybe_String, vex_Maybe_String);
RESULT(Maybe_Line, vex_Maybe_Line);
RESULT(Maybe_InputLine, vex_Maybe_InputLine);
TAG(Rounding);
TAG(IntegerFormat);
TAG(ByteOrder);
TAG(Base64Format);

/* Quantities (see quantities in vexc.ml): their units are counted from 1. */
#define QUANTITY(Name) \
  TAG(Name##Unit); \
  typedef struct { int64_t f_value; vex_E_##Name##Unit f_unit; } vex_##Name; \
  RESULT(Name, vex_##Name); \
  static const int64_t vex_##Name##_units[] = { 0, 1, 1000 }; \
  static int64_t vex_##Name##_total(vex_##Name a) { return a.f_value; }
QUANTITY(Duration)
QUANTITY(FileSize)

/* Dates and times: see date_types and timezones_c. */
TAG(Month);
TAG(Weekday);
TAG(PeriodUnit);
TAG(Timezone);
TAG(UrlScheme);
TAG(Domain);
MAYBE(Domain);
static const char *const vex_domains[] = { 0, "com" };
typedef struct { int64_t f_year; vex_E_Month f_month; int64_t f_day; } vex_T_Date;
typedef struct { int64_t f_hour, f_minute, f_second, f_microsecond; } vex_T_Time;
typedef struct { vex_T_Date f_date; vex_T_Time f_time; } vex_T_DateTime;
typedef struct { int64_t f_value; vex_E_PeriodUnit f_unit; } vex_T_Period;
typedef struct { int64_t f_value; } vex_T_Port;
typedef struct { const char *f_value; } vex_T_Url;
typedef struct { const char *f_value; } vex_T_UrlPath;
typedef struct { vex_T_Date f_last_of_month, f_first_of_next_month; } vex_P_MissingDayError;
typedef struct { int64_t f_clock_change; } vex_P_SkippedTimeError;
typedef struct { int64_t f_first, f_second; } vex_P_RepeatedTimeError;
RESULT(Month, vex_E_Month);
RESULT(Timezone, vex_E_Timezone);
RESULT(Date, vex_T_Date);
RESULT(Time, vex_T_Time);
RESULT(DateTime, vex_T_DateTime);
RESULT(Period, vex_T_Period);
RESULT(Port, vex_T_Port);
MAYBE(Port);
RESULT(Url, vex_T_Url);
LIST(Url);
LIST(UrlPath);
RESULT(Map_String_String, vex_Map);
RESULT(Instant, int64_t);
#define VEX_ZONE_CHANGES 1
typedef struct { int tag; const char *name, *clocks; } vex_Zone;
static const vex_Zone vex_zones[] = { { 1, "UTC", "0;;" } };

/* The table of the symbols: see symbol_table_c. */
static const uint32_t vex_grapheme_ranges[2][3] = { { 0, 9, 3 }, { 10, 10, 2 } };

/* HTTP: see http_tables. */
TAG(HttpMethod);
TAG(HttpStatus);
TAG(HttpHeader);
RESULT(HttpRequest, vex_HttpRequest);
RESULT(HttpResponse, vex_HttpResponse);
typedef struct { vex_Frame *(*fn)(void *, vex_HttpRequest); void *env; } vex_AsyncFn_HttpRequest_to_HttpResponse;
static const char *const vex_http_method_names[] = { 0, "GET" };
static const char *const vex_http_header_names[] = { 0, "accept" };
static const char vex_json_type_missing[] = "", vex_json_type_wrong[] = "";
static const int vex_http_codes[] = { 0, 200 };
static const char *const vex_http_reasons[] = { 0, "OK" };

/* Tcp. */
typedef struct { vex_T_Url f_url; } vex_T_Tcp;
RESULT(TcpConnection, vex_TcpConnection);
MAYBE(Bytes);
RESULT(Maybe_Bytes, vex_Maybe_Bytes);
MAYBE(TcpConnection);
RESULT(SqlPlace, vex_SqlPlace);
RESULT(SqliteFile, vex_SqliteFile);

/* WebSockets. */
#define VEX_WS_TEXT 1
#define VEX_WS_BYTES 2
LIST(WebSocket);
typedef struct { const char *f_text; } vex_T_WebSocketText;
typedef struct { vex_Bytes f_bytes; } vex_T_WebSocketBytes;
typedef struct { int type; void *value; } vex_U_WebSocketMessage;
RESULT(WebSocketMessage, vex_U_WebSocketMessage);
typedef struct { int64_t f_code; const char *f_reason; } vex_T_WebSocketClose;
RESULT(WebSocketClose, vex_T_WebSocketClose);
MAYBE(WebSocketClose);
typedef struct { vex_Frame *(*fn)(void *, vex_WebSocket); void *env; } vex_AsyncFn_WebSocket_to_WebSocketClose;
typedef struct { vex_Frame *(*fn)(void *, const char *); void *env; } vex_AsyncFn_String_to_Maybe_WebSocketClose;

/* Tests, then the top level of the program. */
typedef struct { const char *name; Result_Nothing_Error (*run)(void *); void *env; vex_Frame *(*start)(void *); } vex_Test;
LIST(Test);
typedef struct { vex_Frame frame; Result_Nothing_Error result; } vex_A_Result_Nothing_Error;
typedef struct { vex_A_ExitCode base; vex_List_Test tests; int64_t i, passed, failed; int output_ok; Result_Nothing_Error r; const char *line; } vex_F_test_run;
static int vex_test_run_step(vex_Frame *vex_frame);
static void vex_apart_release_List_Test(vex_List_Test a) { (void)a; }
static vex_Frame *vex_main(void) { return 0; }
