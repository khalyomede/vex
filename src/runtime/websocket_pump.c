/* WebSockets: reading frames, and the task that reads and writes those of a socket.
   Needs: websocket_frames.c, bytes.c (whether a message is a text), spawn.c, waiting.c, clock.c,
   memory.c, out_of_memory.c. */
#include "websocket_frames.c"


/* Reading. The other side broke the protocol: it is told so with this code, then what it
   still sends is not looked at. */
__attribute__((cold)) static void vex_ws_fail(vex_WebSocket ws, int code, const char *what) {
  vex_ws_finish(ws, VEX_KIND_WebSocketProtocolError, vex_concat(3, "The other side ", what, "."));
  vex_ws_send_close(ws, code, "");
  ws->failing = 1;
}
static int vex_ws_code_ok(int code) { return (code >= 1000 && code <= 1003) || (code >= 1007 && code <= 1014) || (code >= 3000 && code <= 4999); }
/* A frame ended. */
static void vex_ws_framed(vex_WebSocket ws) {
  int fin = ws->head[0] & 0x80, opcode = ws->head[0] & 15;
  ws->head_len = 0;
  ws->in_payload = 0;
  if (opcode == 9) {
    if (!ws->close_sent) vex_ws_urgent(ws, 10, ws->control, (size_t)ws->control_len);
  } else if (opcode == 8) {
    int code = 0;
    const char *reason = 0;
    if (ws->control_len == 1) return vex_ws_fail(ws, 1002, "sent a close whose code is cut");
    if (ws->control_len >= 2) {
      code = ws->control[0] << 8 | ws->control[1];
      if (!vex_ws_code_ok(code)) return vex_ws_fail(ws, 1002, "sent a close with a code that is not one");
      reason = vex_http_utf8((const char *)ws->control + 2, (size_t)ws->control_len - 2);
      if (!reason) return vex_ws_fail(ws, 1007, "sent a close whose reason is not a text");
    }
    ws->close_got = 1;
    vex_ws_finish(ws, VEX_KIND_WebSocketClosedError, vex_ws_close_text("The other side", code, reason ? reason : ""));
    vex_ws_send_close(ws, code, "");
    if (reason) vex_apart_release_text(reason);
  } else if (opcode < 8 && fin) {
    int text = ws->message == 1;
    ws->message = 0;
    if (ws->why) {
      /* This side closed it: what still comes is dropped. */
    } else if (text) {
      ws->text = vex_http_utf8(ws->msg ? ws->msg : "", ws->msg_len);
      if (!ws->text)
        return vex_ws_fail(ws, 1007, ws->msg_len && memchr(ws->msg, 0, ws->msg_len) ? "sent a text holding the byte 0, which no String holds" : "sent a text that is not valid UTF-8");
      ws->ready = VEX_WS_TEXT;
    } else {
      ws->bytes = vex_bytes_of((int64_t)ws->msg_len, ws->msg ? ws->msg : "");
      ws->ready = VEX_WS_BYTES;
    }
    free(ws->msg);
    ws->msg = 0;
    ws->msg_len = ws->msg_cap = 0;
    vex_ws_next_receiver(ws);
  }
}
/* Looks at n bytes that came, until a message is ready: how many were used. */
static size_t vex_ws_feed(vex_WebSocket ws, const char *p, size_t n) {
  size_t used = 0;
  while (used < n && !ws->ready && !ws->close_got && !ws->failing) {
    if (!ws->in_payload) {
      ws->head[ws->head_len++] = (unsigned char)p[used++];
      if (ws->head_len < 2) continue;
      int fin = ws->head[0] & 0x80, opcode = ws->head[0] & 15, masked = ws->head[1] & 0x80, len = ws->head[1] & 127;
      if (ws->head_len == 2) {
        const char *bad = ws->head[0] & 0x70 ? "sent a frame using an extension, and none was agreed on"
          : (opcode > 2 && opcode < 8) || opcode > 10 ? "sent a frame of an unknown kind"
          : !masked && !ws->client ? "sent a frame that is not masked"
          : masked && ws->client ? "sent a masked frame, which only a client does"
          : opcode >= 8 && (!fin || len > 125) ? "sent a ping, a pong or a close that is cut or too long"
          : opcode == 0 && !ws->message ? "sent the rest of a message that did not start"
          : (opcode == 1 || opcode == 2) && ws->message ? "started a message before the end of another" : 0;
        if (bad) {
          vex_ws_fail(ws, 1002, bad);
          break;
        }
      }
      int extra = len == 126 ? 2 : len == 127 ? 8 : 0, need = 2 + extra + (masked ? 4 : 0);
      if (ws->head_len < need) continue;
      uint64_t length = (uint64_t)len;
      if (extra) {
        length = 0;
        for (int i = 0; i < extra; i++) length = length << 8 | ws->head[2 + i];
        if (length >> 63 || length < (extra == 2 ? 126u : 65536u)) {
          vex_ws_fail(ws, 1002, "sent a frame whose length is not written as it must be");
          break;
        }
      }
      if (opcode < 8) {
        /* Seen before anything of it is kept. */
        if (length > (uint64_t)ws->max - ws->msg_len) {
          char what[96];
          snprintf(what, sizeof what, "sent a message larger than %lld byte%s", (long long)ws->max, ws->max == 1 ? "" : "s");
          vex_ws_fail(ws, 1009, what);
          break;
        }
        if (opcode) ws->message = opcode;
      } else ws->control_len = 0;
      ws->in_payload = 1;
      ws->left = length;
      ws->mask_at = 0;
    } else {
      size_t k = n - used < ws->left ? n - used : (size_t)ws->left;
      const unsigned char *mask = ws->head + ws->head_len - 4;
      int masked = ws->head[1] & 0x80;
      char *to;
      if ((ws->head[0] & 15) >= 8) {
        to = (char *)ws->control + ws->control_len;
        ws->control_len += (int)k;
      } else {
        ws->msg = vex_grow(ws->msg, &ws->msg_cap, ws->msg_len + k, 256, 1);
        to = ws->msg + ws->msg_len;
        ws->msg_len += k;
      }
      for (size_t i = 0; i < k; i++) to[i] = masked ? (char)((unsigned char)p[used + i] ^ mask[ws->mask_at++ & 3]) : p[used + i];
      used += k;
      ws->left -= k;
    }
    if (ws->in_payload && !ws->left) vex_ws_framed(ws);
  }
  return used;
}
static void vex_ws_keep_rest(vex_WebSocket ws, const char *p, size_t n) {
  char *rest = n ? vex_malloc(n) : 0;
  if (n) memcpy(rest, p, n);
  free(ws->rest);
  ws->rest = rest;
  ws->rest_at = 0;
  ws->rest_len = n;
}
/* The descriptor is closed by the pump alone, at once when abort says so: what the kernel
   still holds for a side that does not read is dropped. What still waits here always is. */
static void vex_ws_hang_up(vex_WebSocket ws, int abort) {
  if (abort) {
    struct linger none = { 1, 0 };
    setsockopt(ws->wire.fd, SOL_SOCKET, SO_LINGER, &none, sizeof none);
  }
  vex_wire_close(&ws->wire);
  vex_ws_frames_drop(ws);
  while (ws->flush.senders) vex_go_on(ws->flush.senders);
}
/* The handler ended: it says how to close. */
__attribute__((noinline)) static void vex_ws_handled(vex_WebSocket ws, vex_Task *t) {
  vex_T_WebSocketClose how = ((vex_ws_A *)t->frame)->result;
  vex_free(t->frame);
  vex_task_free(t);
  ws->running = 0;
  vex_ws_shut(ws, "The program", how.f_code, how.f_reason);
  vex_apart_release_text(how.f_reason);
  vex_ws_poke(ws);
}
static void vex_ws_start(vex_WebSocket ws, vex_Frame *handler) {
  ws->started = 1;
  ws->heard = vex_now();
  ws->running = vex_spawn(handler);
  ws->running->life = VEX_DETACHED;
}
/* The pump's step, from the connection's own: what it waits for, or VEX_DONE once the
   descriptor is closed and the handler ended. */
static int vex_ws_run(vex_WebSocket ws) {
  char chunk[16384];
  vex_took_too_long();
  ws->parked = 0;
  ws->pump = vex_running;
  if (!ws->started) {
    vex_ws_start(ws, ws->handler.fn(ws->handler.env, ws));
  }
  if (ws->going_away) vex_ws_shut(ws, "The server is stopping, so it", 1001, "");
  for (int reads = 0; ws->wire.fd >= 0;) {
    int empty = vex_ws_flush(ws);
    if (empty < 0) {
      vex_ws_hang_up(ws, 1);
      break;
    }
    if (empty && ws->close_got) {
      vex_ws_hang_up(ws, 0);
      break;
    }
    if (empty && ws->failing && !ws->shut) {
      ws->shut = 1;
      vex_wire_shut(&ws->wire);
    }
    int64_t now = vex_now(), silent = vex_after(ws->heard, ws->ping), until;
    int reading = !ws->ready && !ws->close_got;
    if (ws->close_sent) {
      until = ws->close_by;
      if (now >= until) {
        vex_ws_hang_up(ws, 1);
        break;
      }
    } else if (ws->ready) until = INT64_MAX;
    else {
      /* From when the ping was sent: a program busy meanwhile sends it late. */
      until = ws->pinged ? vex_after(ws->pinged, ws->ping) : silent;
    }
    if (reading) {
      if (ws->rest_len) {
        size_t used = vex_ws_feed(ws, ws->rest + ws->rest_at, ws->rest_len);
        if (ws->failing) used = ws->rest_len;
        ws->rest_at += used;
        ws->rest_len -= used;
        if (!ws->rest_len) vex_ws_keep_rest(ws, 0, 0);
        continue;
      }
      /* As much as TLS sends at once, so nothing it holds is left when the task waits. */
      ssize_t n = reads++ < 16 ? vex_wire_read(&ws->wire, chunk, sizeof chunk) : -1;
      if (n > 0) {
        ws->heard = now;
        ws->pinged = 0;
        if (ws->failing) continue;
        size_t used = vex_ws_feed(ws, chunk, (size_t)n);
        if (!ws->failing && used < (size_t)n) vex_ws_keep_rest(ws, chunk + used, (size_t)n - used);
        continue;
      }
      if (n == 0 || (reads <= 16 && !vex_try_later())) {
        vex_ws_lost(ws, "the other side hung up without closing the WebSocket");
        vex_ws_hang_up(ws, 0);
        break;
      }
      if (!ws->close_sent && now >= until) {
        if (ws->pinged) {
          char how[96];
          snprintf(how, sizeof how, "the other side did not answer a ping within %s", vex_limit_text(ws->ping).text);
          vex_ws_lost(ws, how);
          vex_ws_hang_up(ws, 1);
          break;
        }
        ws->pinged = now;
        vex_ws_urgent(ws, 9, 0, 0);
        continue;
      }
    }
    short events = (short)((reading ? ws->wire.to_read : 0) | (empty ? 0 : ws->wire.to_write));
    if (events) return vex_wait_fd_until(ws->wire.fd, events, until);
    ws->parked = 1;
    return VEX_WAIT;
  }
  if (!ws->running) return VEX_DONE;
  ws->parked = 1;
  return VEX_WAIT;
}
