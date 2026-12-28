/* WebSockets: a socket, the frames that wait to be written, and writing them.
   Needs: websocket.h, http.c, tasks.c, waiting.c, clock.c, random.c (the masks of a client),
   memory.c, out_of_memory.c. */
#include "websocket_handshake.c"


/* The frame at a place among those that wait. */
static vex_WsFrame *vex_ws_frame_at(vex_WebSocket ws, int64_t i) { return &ws->frames[(ws->frames_first + i) & (ws->frames_size - 1)]; }
static void vex_ws_room_release(vex_WebSocketRoom room);
/* A frame less needs the text: it leaves the room with the last one. */
static void vex_ws_said_drop(vex_WsSaid *said) {
  if (--said->users) return;
  vex_WebSocketRoom room = said->room;
  if (said->before) said->before->after = said->after;
  else room->oldest = said->after;
  if (said->after) said->after->before = said->before;
  else room->newest = said->before;
  room->held--;
  vex_apart_release_text(said->text);
  vex_free(said);
  vex_ws_room_release(room);
}
/* The text waits for the socket, whose frame holds it. */
static void vex_ws_said_wait(vex_WebSocket ws, vex_WsSaid *said) {
  vex_WebSocketRoom room = said->room;
  vex_WsBehind *b = ws->behind;
  while (b && b->room != room) b = b->next;
  if (!b) {
    b = vex_alloc(sizeof *b);
    *b = (vex_WsBehind){ ws, room, 0, room->behind_last, 0, ws->behind };
    if (b->before) b->before->after = b;
    else room->behind = b;
    room->behind_last = ws->behind = b;
  }
  b->texts++;
  said->users++;
}
/* It waits for it no more. */
static void vex_ws_said_end(vex_WebSocket ws, vex_WsSaid *said) {
  vex_WebSocketRoom room = said->room;
  vex_WsBehind **at = &ws->behind, *b;
  while ((b = *at)->room != room) at = &b->next;
  if (!--b->texts) {
    *at = b->next;
    if (b->before) b->before->after = b->after;
    else room->behind = b->after;
    if (b->after) b->after->before = b->before;
    else room->behind_last = b->before;
    vex_free(b);
  }
  vex_ws_said_drop(said);
}
/* The first frame is written, or never will be. */
static void vex_ws_frame_end(vex_WebSocket ws) {
  vex_WsFrame *f = vex_ws_frame_at(ws, 0);
  if (f->kind == VEX_WS_ROOM) vex_ws_said_end(ws, (vex_WsSaid *)f->data);
  else if (f->data && vex_drop(f->data)) vex_free(f->data);
  ws->frames_first = (ws->frames_first + 1) & (ws->frames_size - 1);
  ws->frames_length--;
}
static void vex_ws_frames_drop(vex_WebSocket ws) {
  while (ws->frames_length) vex_ws_frame_end(ws);
  free(ws->frames);
  ws->frames = 0;
  ws->frames_first = ws->frames_size = 0;
  ws->out_at = ws->tied = 0;
}
__attribute__((noinline)) static void vex_ws_release(vex_WebSocket ws) {
  if (!vex_drop(ws)) return;
  vex_wire_close(&ws->wire);
  if (ws->text) vex_apart_release_text(ws->text);
  if (ws->bytes.items) vex_http_bytes_release(ws->bytes);
  if (ws->why_text) vex_apart_release_text(ws->why_text);
  vex_release_env(ws->handler.env);
  free(ws->msg);
  free(ws->rest);
  vex_ws_frames_drop(ws);
  vex_free(ws);
}
static vex_WebSocket vex_ws_new(int64_t max, int64_t ping, vex_AsyncFn_WebSocket_to_WebSocketClose handler) {
  struct vex_WsCell *ws = vex_alloc(sizeof *ws);
  memset(ws, 0, sizeof *ws);
  ws->wire = vex_wire_of(-1);
  ws->max = max < 1 ? 1 : max;
  ws->ping = ping < 1 ? 1 : ping;
  ws->handler = handler;
  ws->handler.env = vex_share_env(handler.env);
  return ws;
}
static void vex_ws_drop_ready(vex_WebSocket ws) {
  if (ws->text) vex_apart_release_text(ws->text);
  if (ws->bytes.items) vex_http_bytes_release(ws->bytes);
  ws->text = 0;
  memset(&ws->bytes, 0, sizeof ws->bytes);
  ws->ready = 0;
}
/* The pump goes on, if it waits. */
static void vex_ws_poke(vex_WebSocket ws) {
  if (ws->parked) {
    ws->parked = 0;
    vex_ready_push(ws->pump);
  } else if (ws->pump && ws->pump != vex_running) vex_wait_cut(ws->pump);
}
/* The first task waiting to send gets its turn, once no message of another one waits. */
static void vex_ws_next_sender(vex_WebSocket ws) {
  if (ws->turn || ws->sent != ws->sends || !ws->gate.senders) return;
  ws->turn = ws->gate.senders;
  vex_go_on(ws->turn);
}
/* The first task waiting to receive takes the message that waits. */
static void vex_ws_next_receiver(vex_WebSocket ws) {
  if (ws->taker || !ws->ready || !ws->gate.receivers) return;
  ws->taker = ws->gate.receivers;
  vex_go_on(ws->taker);
}
/* The socket gives and takes nothing more; the first reason wins. Owns text. */
__attribute__((cold)) static void vex_ws_finish(vex_WebSocket ws, int kind, const char *text) {
  if (ws->why) {
    vex_apart_release_text(text);
    return;
  }
  ws->why = kind;
  ws->why_text = text;
  while (ws->gate.receivers) vex_go_on(ws->gate.receivers);
  while (ws->gate.senders) vex_go_on(ws->gate.senders);
}
__attribute__((cold)) static VexError vex_ws_error(vex_WebSocket ws) { return (VexError){ ws->why, 0, (void *)vex_apart_share(ws->why_text) }; }
/* What still waits is dropped at once: nothing more is written. */
__attribute__((cold)) static void vex_ws_lost(vex_WebSocket ws, const char *how) {
  vex_ws_finish(ws, VEX_KIND_ConnectionLostError, vex_concat(3, "The connection was lost: ", how, "."));
  ws->broken = 1;
  vex_ws_frames_drop(ws);
}

/* Writing. Room for one more frame. */
static void vex_ws_frames_room(vex_WebSocket ws) {
  if (ws->frames_length < ws->frames_size) return;
  int64_t size = ws->frames_size ? ws->frames_size * 2 : 2;
  vex_WsFrame *frames = vex_malloc((size_t)size * sizeof *frames);
  for (int64_t i = 0; i < ws->frames_length; i++) frames[i] = *vex_ws_frame_at(ws, i);
  free(ws->frames);
  ws->frames = frames;
  ws->frames_first = 0;
  ws->frames_size = size;
}
static void vex_ws_frame_fill(vex_WebSocket ws, vex_WsFrame *f, int opcode, const void *data, size_t n, int kind) {
  unsigned char *head = f->head, masked = ws->client ? 0x80 : 0;
  int k = 0;
  head[k++] = (unsigned char)(0x80 | opcode);
  if (n < 126) head[k++] = (unsigned char)(masked | n);
  else if (n < 65536) {
    head[k++] = masked | 126;
    head[k++] = (unsigned char)(n >> 8);
    head[k++] = (unsigned char)n;
  } else {
    head[k++] = masked | 127;
    for (int i = 7; i >= 0; i--) head[k++] = (unsigned char)((uint64_t)n >> (8 * i));
  }
  if (ws->client) {
    vex_random_fill(head + k, 4);
    k += 4;
  }
  f->head_length = (unsigned char)k;
  f->data = data;
  f->length = n;
  f->kind = (unsigned char)kind;
}
/* A frame goes after those that wait. It takes over data, a counted block, or 0. */
static void vex_ws_frame(vex_WebSocket ws, int opcode, const void *data, size_t n, int kind) {
  vex_ws_frames_room(ws);
  vex_ws_frame_fill(ws, vex_ws_frame_at(ws, ws->frames_length++), opcode, data, n, kind);
}
/* A ping, a pong or a close has a payload of its own. */
static void *vex_ws_control(const unsigned char *data, size_t n) {
  return n ? memcpy(vex_alloc(n), data, n) : 0;
}
/* A ping or a pong goes right after the frame being written, or those that TLS holds, before
   all others, but takes the place of the last one like it, when that one still waits there. */
static void vex_ws_urgent(vex_WebSocket ws, int opcode, const unsigned char *data, size_t n) {
  int64_t at = 0;
  for (size_t taken = ws->out_at + ws->tied; taken > 0 && at < ws->frames_length; at++) {
    size_t whole = vex_ws_frame_at(ws, at)->head_length + vex_ws_frame_at(ws, at)->length;
    taken = taken > whole ? taken - whole : 0;
  }
  for (int64_t i = at; i < at + 2 && i < ws->frames_length; i++) {
    vex_WsFrame *f = vex_ws_frame_at(ws, i);
    if ((f->head[0] & 15) != opcode) continue;
    if (f->data) vex_free(f->data);
    vex_ws_frame_fill(ws, f, opcode, vex_ws_control(data, n), n, VEX_WS_PLAIN);
    return;
  }
  vex_ws_frames_room(ws);
  ws->frames_first = (ws->frames_first - 1) & (ws->frames_size - 1);
  ws->frames_length++;
  for (int64_t i = 0; i < at; i++) *vex_ws_frame_at(ws, i) = *vex_ws_frame_at(ws, i + 1);
  vex_ws_frame_fill(ws, vex_ws_frame_at(ws, at), opcode, vex_ws_control(data, n), n, VEX_WS_PLAIN);
}
/* n more bytes to write, with those before them when they follow them. */
static void vex_ws_part(struct iovec *parts, int *count, const char *p, size_t n) {
  if (*count && (const char *)parts[*count - 1].iov_base + parts[*count - 1].iov_len == p) parts[*count - 1].iov_len += n;
  else if (n) parts[(*count)++] = (struct iovec){ (void *)p, n };
}
/* Gives the kernel the frames that wait, several at once: what send(2) gives back. The heads
   and the small payloads are put together in a buffer, like a client's payloads, masked;
   the others are written from where they are. */
static ssize_t vex_ws_write(vex_WebSocket ws) {
  char buffer[16384];
  struct iovec parts[32];
  int count = 0;
  size_t used = 0, at = ws->out_at;
  for (int64_t i = 0; i < ws->frames_length && count < 31 && used < sizeof buffer - sizeof ((vex_WsFrame *)0)->head; i++, at = 0) {
    vex_WsFrame *f = vex_ws_frame_at(ws, i);
    if (at < f->head_length) {
      size_t k = f->head_length - at;
      memcpy(buffer + used, f->head + at, k);
      vex_ws_part(parts, &count, buffer + used, k);
      used += k;
      at = 0;
    } else at -= f->head_length;
    size_t left = f->length - at, k = left;
    if (!left) continue;
    const char *data = (f->kind == VEX_WS_ROOM ? ((const vex_WsSaid *)f->data)->text : (const char *)f->data) + at;
    if (ws->client || left <= 1024) {
      char *to = buffer + used;
      if (k > sizeof buffer - used) k = sizeof buffer - used;
      if (ws->client) {
        const unsigned char *mask = f->head + f->head_length - 4;
        for (size_t j = 0; j < k; j++) to[j] = (char)((unsigned char)data[j] ^ mask[(at + j) & 3]);
      } else memcpy(to, data, k);
      data = to;
      used += k;
    }
    vex_ws_part(parts, &count, data, k);
    if (k < left) break;
  }
  /* With TLS, only a client's: all in the buffer, so in one part. */
  if (count == 1) {
    ssize_t n = vex_wire_write(&ws->wire, parts[0].iov_base, parts[0].iov_len);
    ws->tied = ws->wire.link && n < 0 ? parts[0].iov_len : 0;
    return n;
  }
  struct msghdr m;
  memset(&m, 0, sizeof m);
  m.msg_iov = parts;
  m.msg_iovlen = count;
  return sendmsg(ws->wire.fd, &m, 0);
}
/* Writes what the kernel takes: 1 once no frame is left, 0 when the kernel is full, -1 when
   the connection is over. */
static int vex_ws_flush(vex_WebSocket ws) {
  if (ws->wire.fd < 0 || ws->broken) return -1;
  while (ws->frames_length) {
    ssize_t n = vex_ws_write(ws);
    if (n > 0) {
      ws->out_at += (size_t)n;
      while (ws->frames_length) {
        vex_WsFrame *f = vex_ws_frame_at(ws, 0);
        size_t whole = f->head_length + f->length;
        if (ws->out_at < whole) break;
        ws->out_at -= whole;
        if (f->kind == VEX_WS_OWN) {
          ws->sent++;
          while (ws->flush.senders) vex_go_on(ws->flush.senders);
        }
        vex_ws_frame_end(ws);
      }
    } else if (n < 0 && errno == EINTR) continue;
    else if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
      vex_ws_next_sender(ws);
      return 0;
    } else {
      vex_ws_lost(ws, "the other side hung up without closing the WebSocket");
      return -1;
    }
  }
  /* A few places are kept for the next frames. */
  if (ws->frames_size > 4) vex_ws_frames_drop(ws);
  vex_ws_next_sender(ws);
  return 1;
}
/* A close frame, once: its code, or none (0), and a reason of at most 123 bytes, cut between two
   symbols when it is longer. */
__attribute__((cold)) static void vex_ws_send_close(vex_WebSocket ws, int64_t code, const char *reason) {
  if (ws->close_sent) return;
  unsigned char data[125];
  size_t n = strlen(reason);
  if (n > 123) {
    n = 123;
    while (n && ((unsigned char)reason[n] & 0xC0) == 0x80) n--;
  }
  data[0] = (unsigned char)(code >> 8);
  data[1] = (unsigned char)code;
  memcpy(data + 2, reason, n);
  ws->close_sent = 1;
  ws->close_by = vex_sleep_until(VEX_WS_CLOSE_LIMIT);
  n = code ? n + 2 : 0;
  vex_ws_frame(ws, 8, vex_ws_control(data, n), n, VEX_WS_PLAIN);
}
static const char *vex_ws_close_text(const char *who, int64_t code, const char *reason) {
  char number[48];
  if (!code) return vex_concat(2, who, " closed the WebSocket without a code.");
  snprintf(number, sizeof number, "%lld", (long long)code);
  if (!*reason) return vex_concat(4, who, " closed the WebSocket with the code ", number, ".");
  return vex_concat(6, who, " closed the WebSocket with the code ", number, " and the reason \"", reason, "\".");
}
/* This side closes it: a message not received yet is dropped. */
__attribute__((cold)) static void vex_ws_shut(vex_WebSocket ws, const char *who, int64_t code, const char *reason) {
  if (ws->why) return;
  vex_ws_finish(ws, VEX_KIND_WebSocketClosedError, vex_ws_close_text(who, code, reason));
  vex_ws_drop_ready(ws);
  if (ws->wire.fd >= 0) vex_ws_send_close(ws, code, reason);
  vex_ws_poke(ws);
}
