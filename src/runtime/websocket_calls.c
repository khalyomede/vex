/* WebSockets: receive, send, send_bytes and close.
   Needs: websocket_frames.c, http.c, channels.c, tasks.c, clock.c, memory.c. */
#include "websocket_pump.c"


/* socket.receive(within =). */
typedef struct { vex_Frame frame; Result_WebSocketMessage_Error result; vex_WebSocket ws; vex_Task *task; int64_t limit, until; } vex_F_ws_receive;
static int vex_ws_receive_step(vex_Frame *f) {
  vex_F_ws_receive *F = (vex_F_ws_receive *)f;
  vex_WebSocket ws = F->ws;
  int late = vex_took_too_long(), mine = ws->taker == vex_running;
  if (mine) ws->taker = 0;
  if (ws->ready && (mine || !ws->taker)) {
    vex_U_WebSocketMessage m = { ws->ready, 0 };
    if (ws->ready == VEX_WS_TEXT) {
      vex_T_WebSocketText *t = vex_alloc(sizeof *t);
      t->f_text = ws->text;
      m.value = t;
    } else {
      vex_T_WebSocketBytes *b = vex_alloc(sizeof *b);
      b->f_bytes = ws->bytes;
      m.value = b;
    }
    ws->text = 0;
    memset(&ws->bytes, 0, sizeof ws->bytes);
    ws->ready = 0;
    ws->heard = vex_now();
    ws->pinged = 0;
    vex_ws_poke(ws);
    F->result = (Result_WebSocketMessage_Error){ .ok = 1, .value = m };
  } else if (ws->why) F->result = (Result_WebSocketMessage_Error){ .ok = 0, .error = vex_ws_error(ws) };
  else if (late) F->result = (Result_WebSocketMessage_Error){ .ok = 0, .error = vex_timeout_error(VEX_NOTHING_RECEIVED, F->limit, ".") };
  else {
    F->task = vex_running;
    return vex_chan_park(&ws->gate, 1, F->until);
  }
  F->ws = 0;
  vex_ws_release(ws);
  return VEX_DONE;
}
static void vex_ws_receive_cancel(vex_Frame *f) {
  vex_F_ws_receive *F = (vex_F_ws_receive *)f;
  vex_WebSocket ws = F->ws;
  if (ws) {
    if (F->task && ws->taker == F->task) {
      ws->taker = 0;
      vex_ws_next_receiver(ws);
    }
    vex_ws_release(ws);
  } else if (!F->result.ok) vex_apart_release_text(F->result.error.payload);
  else {
    if (F->result.value.type == VEX_WS_TEXT) vex_apart_release_text(((vex_T_WebSocketText *)F->result.value.value)->f_text);
    else vex_http_bytes_release(((vex_T_WebSocketBytes *)F->result.value.value)->f_bytes);
    vex_free(F->result.value.value);
  }
}
__attribute__((unused)) static vex_Frame *vex_WebSocket_receive(vex_WebSocket ws, vex_Duration limit) {
  int64_t within = vex_Duration_total(limit);
  vex_F_ws_receive *F = vex_frame_new(sizeof *F, vex_ws_receive_step, vex_ws_receive_cancel);
  F->ws = vex_http_share(ws);
  F->limit = within;
  F->until = vex_sleep_until(within);
  return &F->frame;
}
/* socket.send(text =, within =) and send_bytes(bytes =, within =): the message, until its
   turn comes and a frame takes it, then its number among those of the sends, in mark. */
typedef struct { vex_Frame frame; Result_Nothing_Error result; vex_WebSocket ws; vex_Task *task; const char *text; vex_Bytes bytes; int64_t mark, limit, until; } vex_F_ws_send;
static void vex_ws_send_drop(vex_F_ws_send *F) {
  if (F->text) vex_apart_release_text(F->text);
  if (F->bytes.items) vex_http_bytes_release(F->bytes);
  F->text = 0;
  memset(&F->bytes, 0, sizeof F->bytes);
}
static int vex_ws_send_step(vex_Frame *f) {
  vex_F_ws_send *F = (vex_F_ws_send *)f;
  vex_WebSocket ws = F->ws;
  int late = vex_took_too_long(), mine = ws->turn == vex_running;
  if (mine) ws->turn = 0;
  if (!F->mark && !ws->why && (mine || (ws->sent == ws->sends && !ws->turn && !ws->gate.senders))) {
    int writing = ws->frames_length > 0;
    if (F->text) vex_ws_frame(ws, 1, F->text, strlen(F->text), VEX_WS_OWN);
    else vex_ws_frame(ws, 2, F->bytes.items, (size_t)F->bytes.length, VEX_WS_OWN);
    F->text = 0;
    memset(&F->bytes, 0, sizeof F->bytes);
    F->mark = ++ws->sends;
    /* The pump writes it when others wait already. */
    if (!writing && vex_ws_flush(ws) != 1) vex_ws_poke(ws);
  }
  if (F->mark && ws->sent >= F->mark) F->result = (Result_Nothing_Error){ 1, 0, { 0, 0, 0 } };
  else if (F->mark ? ws->fd < 0 || ws->broken : ws->why) F->result = (Result_Nothing_Error){ 0, 0, vex_ws_error(ws) };
  else if (late) {
    char how[96];
    snprintf(how, sizeof how, "a message was not sent within %lld millisecond%s", (long long)F->limit, F->limit == 1 ? "" : "s");
    vex_ws_lost(ws, how);
    vex_ws_poke(ws);
    F->result = (Result_Nothing_Error){ 0, 0, vex_timeout_error("The message was not sent within", F->limit, ", so the connection was cut.") };
  } else {
    F->task = vex_running;
    return vex_chan_park(F->mark ? &ws->flush : &ws->gate, 0, F->until);
  }
  vex_ws_send_drop(F);
  F->ws = 0;
  vex_ws_release(ws);
  return VEX_DONE;
}
/* Cancelled before its turn, the message is not sent; after, it still goes whole. */
static void vex_ws_send_cancel(vex_Frame *f) {
  vex_F_ws_send *F = (vex_F_ws_send *)f;
  vex_WebSocket ws = F->ws;
  vex_ws_send_drop(F);
  if (!ws) {
    if (!F->result.ok) vex_apart_release_text(F->result.error.payload);
    return;
  }
  if (F->task && ws->turn == F->task) {
    ws->turn = 0;
    vex_ws_next_sender(ws);
  }
  vex_ws_release(ws);
}
static vex_F_ws_send *vex_ws_sending(vex_WebSocket ws, int64_t within) {
  vex_F_ws_send *F = vex_frame_new(sizeof *F, vex_ws_send_step, vex_ws_send_cancel);
  F->ws = vex_http_share(ws);
  F->limit = within;
  F->until = vex_sleep_until(within);
  return F;
}
__attribute__((unused)) static vex_Frame *vex_WebSocket_send(vex_WebSocket ws, const char *text, vex_Duration within) {
  vex_F_ws_send *F = vex_ws_sending(ws, vex_Duration_total(within));
  F->text = vex_apart_share(text);
  return &F->frame;
}
__attribute__((unused)) static vex_Frame *vex_WebSocket_send_bytes(vex_WebSocket ws, vex_Bytes bytes, vex_Duration within) {
  vex_F_ws_send *F = vex_ws_sending(ws, vex_Duration_total(within));
  vex_apart_retain(bytes.items);
  F->bytes = bytes;
  return &F->frame;
}
/* socket.close(code =, reason =): the first close wins. It waits for nothing: the pump
   does the rest. */
__attribute__((unused)) static int vex_WebSocket_close(vex_WebSocket ws, int64_t code, const char *reason) {
  vex_ws_shut(ws, "The program", code, reason);
  return 0;
}
