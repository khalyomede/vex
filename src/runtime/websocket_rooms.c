/* WebSockets: WebSocketRoom.
   Needs: websocket_calls.c, websocket_frames.c, websocket_pump.c, memory.c. */
#include "websocket_calls.c"


/* Rooms. WebSocketRoom(capacity =) is a counted block, with the frame of each room.join: a
   join holds the room and its socket until it ends, so the room's list holds nothing. join
   receives for its socket, with no limit, and gives each text to on_message, until it says
   how to close, or the socket closes. A broadcast waits for nobody: it writes to each socket
   what the kernel takes, or puts a frame after those that wait, which the pump writes. The
   frames share the text (vex_WsSaid), freed once the last socket that needs it wrote it, or
   was cut. A room holds at most capacity texts so: when one more has to wait, the sockets
   still waiting for the oldest read too slowly, and are cut, even those that left the room,
   whose frames are written before they close. */
typedef struct vex_F_ws_join {
  vex_Frame frame;
  Result_WebSocketClose_Error result;
  vex_WebSocketRoom room;  /* 0 once it ended */
  vex_WebSocket ws;
  vex_AsyncFn_String_to_Maybe_WebSocketClose on_message;
  int in;
  struct vex_F_ws_join *before, *after;
} vex_F_ws_join;
typedef struct { vex_Frame frame; vex_Maybe_WebSocketClose result; } vex_ws_message_A;
static int64_t vex_ws_told = 0;
__attribute__((unused)) static vex_WebSocketRoom vex_ws_room_new(int64_t capacity) {
  struct vex_WsRoomCell *room = vex_alloc(sizeof *room);
  memset(room, 0, sizeof *room);
  room->capacity = capacity;
  return room;
}
static void vex_ws_room_release(vex_WebSocketRoom room) {
  if (vex_drop(room)) vex_free(room);
}
/* Whether that text of a room waits for the socket, which its texts wait for: they are
   written in order, so the first one tells, for the oldest. */
static int vex_ws_waits_for_oldest(vex_WebSocket ws, vex_WebSocketRoom room) {
  for (int64_t i = 0; i < ws->frames_length; i++) {
    vex_WsFrame *f = vex_ws_frame_at(ws, i);
    if (f->kind == VEX_WS_ROOM && ((const vex_WsSaid *)f->data)->room == room) return f->data == room->oldest;
  }
  return 0;
}
/* A text that has to wait, held until the broadcast ends. In a full room, the sockets that
   the oldest one waits for are written to, then cut when it still does. */
static vex_WsSaid *vex_ws_said_new(vex_WebSocketRoom room, const char *text) {
  if (room->held >= room->capacity) {
    const vex_WsSaid *oldest = room->oldest;
    for (vex_WsBehind *b = room->behind, *after; b && room->oldest == oldest; b = after) {
      vex_WebSocket ws = b->ws;
      after = b->after;
      if (!vex_ws_waits_for_oldest(ws, room)) continue;
      int flushed = vex_ws_flush(ws);
      if (!flushed && room->oldest == oldest && vex_ws_waits_for_oldest(ws, room)) {
        char how[128];
        int64_t n = 0;
        for (b = ws->behind; b; b = b->next) n += b->texts;
        snprintf(how, sizeof how, "the other side reads too slowly, and %lld message%s waiting for it", (long long)n, n == 1 ? " was" : "s were");
        vex_ws_lost(ws, how);
      }
      if (ws->broken) vex_ws_poke(ws);
    }
  }
  vex_WsSaid *said = vex_alloc(sizeof *said);
  *said = (vex_WsSaid){ vex_http_share(room), vex_apart_share(text), 1, room->newest, 0 };
  if (said->before) said->before->after = said;
  else room->oldest = said;
  room->newest = said;
  room->held++;
  return said;
}
/* A socket in the room twice, or left out, is told apart by the number of its last broadcast. */
__attribute__((unused)) static int vex_WebSocketRoom_broadcast(vex_WebSocketRoom room, const char *text, vex_List_WebSocket except) {
  int64_t told = ++vex_ws_told;
  size_t n = strlen(text);
  vex_WsSaid *said = 0;  /* once it has to wait for someone */
  for (int64_t i = 0; i < except.length; i++) ((vex_WebSocket *)except.items)[i]->told = told;
  for (vex_F_ws_join *J = room->first; J; J = J->after) {
    vex_WebSocket ws = J->ws;
    if (ws->told == told || ws->why || ws->wire.fd < 0) continue;
    ws->told = told;
    /* The kernel may take what waits by now: nobody is cut for a text that has not to. */
    if (ws->frames_length && !said && room->held >= room->capacity && vex_ws_flush(ws) < 0) vex_ws_poke(ws);
    if (ws->broken) continue;
    if (!ws->frames_length) {
      vex_ws_frame(ws, 1, vex_apart_share(text), n, VEX_WS_PLAIN);
      int flushed = vex_ws_flush(ws);
      if (flushed != 1) vex_ws_poke(ws);
      if (flushed) continue;
      /* The rest of it waits, the only frame there. */
      if (!said) said = vex_ws_said_new(room, text);
      vex_WsFrame *f = vex_ws_frame_at(ws, 0);
      vex_apart_release_text(f->data);
      f->data = said;
      f->kind = VEX_WS_ROOM;
    } else {
      if (!said) said = vex_ws_said_new(room, text);
      if (ws->broken) continue;
      vex_ws_frame(ws, 1, said, n, VEX_WS_ROOM);
    }
    vex_ws_said_wait(ws, said);
  }
  if (said) vex_ws_said_drop(said);
  return 0;
}
/* The socket is no longer in the room, and the frame holds nothing but its result. */
static void vex_ws_leave(vex_F_ws_join *J) {
  if (J->in) {
    if (J->before) J->before->after = J->after;
    else J->room->first = J->after;
    if (J->after) J->after->before = J->before;
    else J->room->last = J->before;
    J->in = 0;
  }
  vex_WebSocketRoom room = J->room;
  J->room = 0;
  vex_ws_release(J->ws);
  J->ws = 0;
  vex_release_env(J->on_message.env);
  J->on_message.env = 0;
  vex_ws_room_release(room);
}
static int vex_ws_join_step(vex_Frame *f) {
  vex_F_ws_join *J = (vex_F_ws_join *)f;
  switch (J->frame.state) {
  case 0:
    J->before = J->room->last;
    if (J->before) J->before->after = J;
    else J->room->first = J;
    J->room->last = J;
    J->in = 1;
    break;
  /* The next message, or why there is none. */
  case 1: {
    Result_WebSocketMessage_Error got = ((vex_F_ws_receive *)vex_callee)->result;
    vex_free(vex_callee);
    if (!got.ok) {
      J->result = (Result_WebSocketClose_Error){ .ok = 0, .error = got.error };
      vex_ws_leave(J);
      return VEX_DONE;
    }
    if (got.value.type != VEX_WS_TEXT) {
      vex_http_bytes_release(((vex_T_WebSocketBytes *)got.value.value)->f_bytes);
      vex_free(got.value.value);
      vex_ws_fail(J->ws, 1003, "sent bytes, and a room takes only texts");
      vex_ws_poke(J->ws);
      J->result = (Result_WebSocketClose_Error){ .ok = 0, .error = vex_ws_error(J->ws) };
      vex_ws_leave(J);
      return VEX_DONE;
    }
    const char *text = ((vex_T_WebSocketText *)got.value.value)->f_text;
    vex_free(got.value.value);
    J->frame.state = 2;
    vex_callee = J->on_message.fn(J->on_message.env, text);
    vex_apart_release_text(text);
    return VEX_CALL;
  }
  /* What on_message said: how to close, or to go on. */
  case 2: {
    vex_T_WebSocketClose *how = ((vex_ws_message_A *)vex_callee)->result.value;
    vex_free(vex_callee);
    if (how) {
      J->result = (Result_WebSocketClose_Error){ .ok = 1, .value = *how };
      if (vex_drop(how)) vex_free(how);
      else vex_apart_share(J->result.value.f_reason);
      vex_ws_leave(J);
      return VEX_DONE;
    }
    break;
  }
  }
  vex_F_ws_receive *R = vex_frame_new(sizeof *R, vex_ws_receive_step, vex_ws_receive_cancel);
  R->ws = vex_http_share(J->ws);
  R->until = INT64_MAX;
  J->frame.state = 1;
  vex_callee = &R->frame;
  return VEX_CALL;
}
static void vex_ws_join_cancel(vex_Frame *f) {
  vex_F_ws_join *J = (vex_F_ws_join *)f;
  if (J->room) vex_ws_leave(J);
  else if (J->result.ok) vex_apart_release_text(J->result.value.f_reason);
  else vex_apart_release_text(J->result.error.payload);
}
__attribute__((unused)) static vex_Frame *vex_WebSocketRoom_join(vex_WebSocketRoom room, vex_WebSocket ws, vex_AsyncFn_String_to_Maybe_WebSocketClose on_message) {
  vex_F_ws_join *J = vex_frame_new(sizeof *J, vex_ws_join_step, vex_ws_join_cancel);
  J->room = vex_http_share(room);
  J->ws = vex_http_share(ws);
  J->on_message = on_message;
  J->on_message.env = vex_share_env(on_message.env);
  return &J->frame;
}
