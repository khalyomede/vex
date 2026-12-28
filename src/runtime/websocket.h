/* WebSockets, in programs that import them: how they work, and what a socket and a room are.
   VEX_WS_TEXT and VEX_WS_BYTES, the types of a WebSocketMessage, are written before this file.
   Needs: http.c, and channels.c: a socket holds two vex_Chan, for the tasks waiting on it. */
#include "http_client.c"


/* WebSockets (RFC 6455), on a connection of the HTTP server, or on one of its own for a
   client (see vex_ws_open). HttpResponse.websocket(...) is
   a response holding a vex_WsOpen: its settings and its handler. When the handler of the
   server gives one, the connection's task answers the handshake (vex_ws_upgrade), then runs
   vex_ws_run instead of reading requests, until the socket is closed and its handler ended.
   A WebSocket is a counted block (vex_WsCell), shared by the tasks that use it. Only the
   connection's task, its pump, reads and closes the descriptor; it runs the handler in a
   task of its own, which it owns, so a cancelled connection cancels its handler. The pump
   reads frames until a whole message waits (ready), then reads no more until receive took
   it, so a fast client fills the kernel's buffers, not the memory. It answers pings and
   closes, and pings a side silent for ping_every, which is lost once silent for as long again.
   What is to be written waits in frames, in order, each frame sharing its payload with
   whatever else uses it. A send puts its frame after them, writes what the kernel takes, and
   waits in flush until the pump wrote the rest: one waits there at a time, the other senders
   wait for their turn in gate, in order. A close goes after the frames that wait too. A ping
   or a pong goes before them, right after the one being written, never inside it, so a side
   that reads slowly is not taken for lost; one of each waits at most, the pong for the last
   ping, so a side that sends without reading does not make frames grow.
   why is set once, with its message: after it, receive gives a message that still waits,
   then this error, and send gives it at once.
   compression (permessage-deflate) and every other extension are never accepted. */
struct vex_WsOpen { vex_List_String origins; int64_t max, ping; vex_AsyncFn_WebSocket_to_WebSocketClose handler; };
typedef struct { vex_Frame frame; vex_T_WebSocketClose result; } vex_ws_A;
/* A frame to write: its head, then its payload as it is, a counted block (or 0) freed once
   nothing else uses it. A client's head ends with the mask, given to the payload as it is
   written. The data of VEX_WS_ROOM is what holds its text, a vex_WsSaid; VEX_WS_OWN is the
   message of a send. */
enum { VEX_WS_PLAIN, VEX_WS_OWN, VEX_WS_ROOM };
typedef struct { const void *data; size_t length; unsigned char head[14], head_length, kind; } vex_WsFrame;
/* A room (see websocket_rooms.c): its joins, the texts that wait for a socket at least, held of them,
   the oldest first, and the sockets they wait for. */
struct vex_WsRoomCell {
  int64_t capacity, held;
  struct vex_F_ws_join *first, *last;
  struct vex_WsSaid *oldest, *newest;
  struct vex_WsBehind *behind, *behind_last;
};
/* A text of a room, there once whoever it waits for: users counts the frames holding it, and
   the broadcast sending it. It holds its room. */
typedef struct vex_WsSaid { vex_WebSocketRoom room; const char *text; int64_t users; struct vex_WsSaid *before, *after; } vex_WsSaid;
/* A socket that texts of a room wait for, and how many: in the list of its room, and in the
   one of its socket (next), which may wait for texts of other rooms. */
typedef struct vex_WsBehind { vex_WebSocket ws; vex_WebSocketRoom room; int64_t texts; struct vex_WsBehind *before, *after, *next; } vex_WsBehind;
struct vex_WsCell {
  vex_Chan gate;   /* receivers: the tasks in receive; senders: those whose turn to send is to come */
  vex_Chan flush;  /* senders: the tasks whose message is being written */
  vex_Wire wire;   /* its descriptor is -1 once closed */
  int client;
  vex_Task *pump;
  int parked;      /* whether the pump waits for vex_ws_poke only */
  int started;
  vex_Task *running, *turn, *taker;  /* its handler's task; the tasks woken to send and to take the message */
  vex_AsyncFn_WebSocket_to_WebSocketClose handler;
  int64_t max, ping;
  /* reading: a frame's head, then its payload, unmasked as it comes */
  unsigned char head[14];
  int head_len, in_payload, message;
  uint64_t left;
  unsigned mask_at;
  char *msg;
  size_t msg_len, msg_cap;
  unsigned char control[125];
  int control_len;
  char *rest;      /* read, and not looked at yet: rest_len bytes, from rest_at */
  size_t rest_at, rest_len;
  int ready;       /* the message waiting: VEX_WS_TEXT, VEX_WS_BYTES or 0 */
  const char *text;
  vex_Bytes bytes;
  /* writing: the frames that wait, in a ring of frames_size (a power of 2) from
     frames_first, out_at bytes of the first one being written; and how many messages of
     sends were ever put there, and how many were written */
  vex_WsFrame *frames;
  int64_t frames_first, frames_length, frames_size;
  size_t out_at;
  size_t tied;     /* how many bytes after those TLS holds, and must be given again: they do not change */
  int64_t sends, sent;
  int64_t pinged;  /* when a ping was sent, with nothing heard since, or 0 */
  int64_t heard;   /* when something last came from the other side */
  /* closing */
  int close_sent, close_got, failing, shut, broken, going_away;
  int64_t close_by;
  int why;
  const char *why_text;
  /* rooms: those whose texts wait in frames, and the last broadcast that
     reached the socket, or left it out */
  vex_WsBehind *behind;
  int64_t told;
};
/* How long the other side has to answer a close, in microseconds. */
#define VEX_WS_CLOSE_LIMIT 5000000
