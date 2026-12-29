/* The C form of Vex's values, but those that depend on the program, like Result<T, E> and
   List<T>, whose types generate writes (see c_type): the header in front of every value on
   the heap (see memory.c), the texts written in the code, which carry one too, errors,
   decimals, bytes, maps, and what files, the console, HTTP, WebSockets and TLS give.
   Needs: system.h. */
#include "system.h"

typedef struct { int64_t refs; uint32_t check, room; } vex_Head;
#define VEX_CHECK UINT32_C(0x56657820)
#define VEX_TEXT(s) ({ static struct { vex_Head head; char text[sizeof s]; } vex_text = { { -1, VEX_CHECK, 0 }, s }; (const char *)vex_text.text; })
typedef struct { int kind; int code; void *payload; } VexError;
static VexError vex_error_of(int kind) { return (VexError){ kind, 0, 0 }; }
typedef struct { int64_t digits; int scale; } vex_Decimal;
typedef struct { int64_t length; unsigned char *items; } vex_Bytes;
typedef struct vex_LineSource vex_LineSource;
typedef struct { vex_LineSource *source; int64_t offset; } vex_LineReader;
typedef struct { const char *text; vex_LineSource *source; int64_t offset; } vex_Line;
static void vex_release_lines(vex_LineSource *source);
typedef struct { struct vex_Writer *handle; } vex_FileWriter;
typedef struct vex_InputNode vex_InputNode;
typedef struct { vex_InputNode *node; } vex_InputReader;
typedef struct { vex_InputNode *node; } vex_InputLine;
static void vex_release_input(vex_InputNode *node);
typedef struct { int64_t length; void *keys; void *values; uint32_t *slots; int64_t capacity; } vex_Map;
typedef struct { int64_t port, connections, max_body, header_limit, stop_limit; } vex_HttpServer;
typedef struct vex_HttpReq *vex_HttpRequest;
typedef struct vex_HttpRes *vex_HttpResponse;
typedef struct vex_StopCell *vex_Stop;
typedef struct vex_WsCell *vex_WebSocket;
typedef struct vex_WsRoomCell *vex_WebSocketRoom;
typedef struct vex_TcpCell *vex_TcpConnection;
typedef struct vex_SqlPoolCell *vex_SqlPool;
typedef struct vex_SqlPlaceCell *vex_SqlPlace;
typedef struct vex_SqliteFileCell *vex_SqliteFile;
typedef struct vex_SqliteTurnCell *vex_SqliteTurn;
typedef struct vex_SqliteAnswerCell *vex_SqliteAnswer;
/* Which certificates a connection trusts: those given, in a block that says how to free them,
   or those of the computer, without one. So a program can hold a Tls without OpenSSL. */
struct vex_TlsTrust { void (*end)(struct vex_TlsTrust *); struct ssl_ctx_st *given; };
typedef struct { struct vex_TlsTrust *trust; } vex_Tls;
