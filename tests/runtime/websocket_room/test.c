/* A room keeps each text once, whoever it waits for, and never more of them than its
   capacity: three people who stay 90 messages behind, and one who never reads, take no more
   memory after 1,500 messages than after 100, and no more do 12 people who never read when
   each text is for one of them only. The people who are always behind still get the pong of
   their ping, and what the program sends to them alone. This process is the people, with
   blocking sockets; the server is the program of main.vex, compiled, then run again by
   vexc --run. Before that, in one process of their own: the frames a socket writes, of many
   sizes, to a side that takes a few bytes at a time, then rooms of all kinds, whose sockets
   take what they are sent at random. */
#define _GNU_SOURCE
#include <malloc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
/* What the program holds, in bytes, and the most it held: seen from the other process too. */
static struct { long now, most; } *held;
static void hold(void *p) {
  if (p && held && (held->now += (long)malloc_usable_size(p)) > held->most) held->most = held->now;
}
static void let_go(void *p) {
  if (p && held) held->now -= (long)malloc_usable_size(p);
}
static void *counted_malloc(size_t n) {
  void *p = malloc(n);
  hold(p);
  return p;
}
static void *counted_realloc(void *p, size_t n) {
  let_go(p);
  p = realloc(p, n);
  hold(p);
  return p;
}
static void counted_free(void *p) {
  let_go(p);
  free(p);
}
#define malloc counted_malloc
#define realloc counted_realloc
#define free counted_free
#define main vex_program_main
#include "main.c"
#undef main
#undef malloc
#undef realloc
#undef free
#include <arpa/inet.h>
#include <sys/wait.h>

#define BEHIND 90
static int read_all(int fd, unsigned char *p, size_t n) {
  for (size_t i = 0; i < n;) {
    ssize_t k = read(fd, p + i, n - i);
    if (k <= 0) return 0;
    i += (size_t)k;
  }
  return 1;
}
static int join_room(const char *path) {
  for (int tries = 0; tries < 500; tries++) {
    int fd = socket(AF_INET, SOCK_STREAM, 0), small = 65536;
    /* What the server cannot give to the kernel, it holds. */
    setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &small, sizeof small);
    struct sockaddr_in a;
    memset(&a, 0, sizeof a);
    a.sin_family = AF_INET;
    a.sin_port = htons(18131);
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (connect(fd, (struct sockaddr *)&a, sizeof a) == 0) {
      struct timeval t = { 10, 0 };
      setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &t, sizeof t);
      char head[1024];
      int asked = snprintf(head, sizeof head, "GET %s HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n", path);
      if (write(fd, head, (size_t)asked) < 0) break;
      size_t n = 0;
      while (n < sizeof head && !(n >= 4 && memcmp(head + n - 4, "\r\n\r\n", 4) == 0) && read_all(fd, (unsigned char *)head + n, 1)) n++;
      if (strncmp(head, "HTTP/1.1 101", 12) == 0) return fd;
      break;
    }
    close(fd);
    usleep(10000);
  }
  printf("could not join\n");
  exit(1);
}
/* The sizes are around those where a frame's head, or the way it is written, changes. */
static size_t size_of(int i, int mixed) {
  static const size_t sizes[] = { 8, 125, 126, 1024, 1025, 3000, 16384, 65535, 65536, 150000 };
  return mixed ? sizes[(i * 7 + i / 10) % 10] : 65536;
}
static char letter(int i, size_t at) { return (char)('a' + (i + at / 100) % 26); }
/* The text of the message i: its number, then letters. */
static void write_text(char *to, int i, size_t n) {
  for (size_t k = 0; k < n; k++) to[k] = letter(i, k);
  char number[16];
  memcpy(to, number, (size_t)snprintf(number, sizeof number, "%07d", i));
}
static size_t write_head(unsigned char *head, size_t n, int masked) {
  size_t k = 0;
  head[k++] = 0x81;
  if (n < 126) head[k++] = (unsigned char)(masked | (int)n);
  else if (n < 65536) {
    head[k++] = (unsigned char)(masked | 126);
    head[k++] = (unsigned char)(n >> 8);
    head[k++] = (unsigned char)n;
  } else {
    head[k++] = (unsigned char)(masked | 127);
    for (int i = 7; i >= 0; i--) head[k++] = (unsigned char)((uint64_t)n >> (8 * i));
  }
  return k;
}
static unsigned char wanted[1 << 18], given[1 << 18];
static void say(int fd, int i, int mixed) {
  size_t n = size_of(i, mixed), k = write_head(given, n, 128);
  memset(given + k, 0, 4);
  write_text((char *)given + k + 4, i, n);
  for (size_t at = 0; at < k + 4 + n;) {
    ssize_t w = write(fd, given + at, k + 4 + n - at);
    if (w <= 0) {
      printf("could not say a text\n");
      exit(1);
    }
    at += (size_t)w;
  }
}
/* Whether the next message is the message i, whole. */
static int hears(int fd, int i, int mixed) {
  size_t n = size_of(i, mixed), k = write_head(wanted, n, 0);
  write_text((char *)wanted + k, i, n);
  return read_all(fd, given, k + n) && memcmp(wanted, given, k + n) == 0;
}
/* The same, for a message of 65536 bytes that another frame may come before, once: at is the
   message it came before. */
static int hears_past(int fd, int i, const char *other, size_t length, int *at) {
  unsigned char head[8];
  if (!read_all(fd, head, 2)) return 0;
  if (!*at && memcmp(head, other, 2) == 0) {
    if (!read_all(fd, head + 2, length - 2) || memcmp(head, other, length) != 0) return 0;
    *at = i;
    if (!read_all(fd, head, 2)) return 0;
  }
  size_t n = size_of(i, 0), k = write_head(wanted, n, 0);
  write_text((char *)wanted + k, i, n);
  memcpy(given, head, 2);
  return read_all(fd, given + 2, k + n - 2) && memcmp(wanted, given, k + n) == 0;
}
/* The most memory a process had, in kilobytes. */
static long most_of(pid_t pid) {
  char path[64], line[256];
  long kb = -1;
  snprintf(path, sizeof path, "/proc/%d/status", (int)pid);
  FILE *f = fopen(path, "r");
  while (f && fgets(line, sizeof line, f)) sscanf(line, "VmHWM: %ld", &kb);
  if (f) fclose(f);
  return kb;
}
/* 90 messages are 6 MB. With --run, garbage is counted too. */
static void held_little(pid_t server, int run) {
  long kb = run ? most_of(server) : held->most / 1024, most = run ? 64 * 1024 : 8 * 1024;
  printf("the server held little: %s\n", kb > 0 && kb < most ? "yes" : "no");
  if (kb <= 0 || kb >= most) printf("it held up to %ld KB\n", kb);
}
/* A room where each text is for one person only, of 12 who never read, and for the first who
   came, who says them. */
static void asides(pid_t server, int run) {
  int talks = join_room("/asides"), never[12], wrong = 0, cut = 0;
  for (int k = 0; k < 12; k++) {
    usleep(5000);
    never[k] = join_room("/asides");
  }
  usleep(50000);
  for (int i = 1; i <= 2400; i++) {
    say(talks, i, 0);
    wrong += !hears(talks, i, 0);
  }
  for (int k = 0; k < 12; k++) {
    int heard = 0;
    while (hears(never[k], k + 1 + 12 * heard, 0)) heard++;
    cut += heard < 200;
    close(never[k]);
  }
  close(talks);
  printf("2400 messages to one person each, all heard by the one who says them, %d wrong, some of the others cut: %s\n", wrong, cut ? "yes" : "no");
  held_little(server, run);
}
static void people(pid_t server, int run) {
  int talks = join_room("/"), never = join_room("/"), slow[3], wrong = 0, last = 0, pong = 0, me = 0;
  for (int k = 0; k < 3; k++) slow[k] = join_room("/");
  usleep(50000);
  for (int mixed = 0; mixed < 2; mixed++) {
    int first = last + 1;
    last += mixed ? 1000 : 1500;
    for (int i = first; i <= last; i++) {
      say(talks, i, mixed);
      wrong += !hears(talks, i, mixed);
      for (int k = 0; k < 3; k++)
        if (i - BEHIND >= first) wrong += !(mixed || k == 2 ? hears(slow[k], i - BEHIND, mixed) : k ? hears_past(slow[k], i - BEHIND, "\x81\2me", 4, &me) : hears_past(slow[k], i - BEHIND, "\x8A\4ping", 6, &pong));
      /* They are 90 messages behind, and stay so. */
      if (i == 500 && (write(slow[0], "\x89\x84\0\0\0\0ping", 10) != 10 || write(slow[1], "\x81\x82\0\0\0\0me", 8) != 8)) wrong++;
    }
    if (!mixed) printf("the pong and the message of their own came to those behind: %s, %s\n", pong && pong < 700 ? "yes" : "no", me && me < 700 ? "yes" : "no");
    for (int k = 0; k < 3; k++)
      for (int i = last - BEHIND + 1; i <= last; i++) wrong += !hears(slow[k], i, mixed);
    printf("%d messages%s heard by the four who read, %d wrong\n", last - first + 1, mixed ? " of many sizes" : "", wrong);
    if (!mixed) held_little(server, run);
  }
  int heard = 0;
  while (heard < last && hears(never, heard + 1, 0)) heard++;
  printf("the one who never read was cut, a part of the messages sent: %s\n", heard < 1000 ? "yes" : "no");
  asides(server, run);
  kill(server, SIGTERM);
  close(talks);
  close(never);
  for (int k = 0; k < 3; k++) close(slow[k]);
  int status;
  waitpid(server, &status, 0);
  printf("the server ended by signal %d, exit %d\n", WIFSIGNALED(status) ? WTERMSIG(status) : 0, WIFEXITED(status) ? WEXITSTATUS(status) : 0);
}

/* A connection that takes little at once: the socket, and where its other side reads. */
static vex_WebSocket small_socket(int client, int *other) {
  int pair[2], small = 4096;
  if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) exit(1);
  setsockopt(pair[0], SOL_SOCKET, SO_SNDBUF, &small, sizeof small);
  fcntl(pair[0], F_SETFL, O_NONBLOCK);
  fcntl(pair[1], F_SETFL, O_NONBLOCK);
  vex_WebSocket ws = vex_ws_new(1000, 1000, (vex_AsyncFn_WebSocket_to_WebSocketClose){ 0 });
  ws->wire = vex_wire_of(pair[0]);
  ws->client = client;
  *other = pair[1];
  return ws;
}
/* A frame that starts at p, of the have bytes there: its whole length, or 0 when it is not
   whole yet. n is its payload's length, which ends it. */
static size_t whole_frame(const unsigned char *p, size_t have, size_t *n) {
  if (have < 2) return 0;
  size_t extra = (p[1] & 127) == 126 ? 2 : (p[1] & 127) == 127 ? 8 : 0, k = 2 + extra + (p[1] & 128 ? 4 : 0);
  if (have < k) return 0;
  *n = extra ? 0 : p[1] & 127;
  for (size_t i = 0; i < extra; i++) *n = *n << 8 | p[2 + i];
  return have < k + *n ? 0 : k + *n;
}
/* A socket's frames: each payload is written as it is, or masked for a client, and released
   once it is written. A pong comes right after the message being written, or before the next
   one: only the last one of those that wait. */
static void frames(int client) {
  int other, wrong = 0, put = 0, got = 0, most = 0, pongs = 0, pong = 0, pong_at = -1;
  vex_WebSocket ws = small_socket(client, &other);
  size_t have = 0, n;
  int64_t before = vex_live;
  while (got < 3000) {
    /* Up to 40 frames wait. */
    for (int more = put % 41 + 1; more > 0 && put < 3000 && ws->frames_length < 40; more--, put++) {
      size_t size = put % 3 ? (size_t)(put % 200) : size_of(put, 1);
      char *text = size ? vex_alloc(size) : 0;
      for (size_t k = 0; k < size; k++) text[k] = letter(put, k);
      vex_ws_frame(ws, 2, text, size, put & 1 ? VEX_WS_OWN : VEX_WS_PLAIN);
      ws->sends += put & 1;
      if (ws->frames_length > most) most = (int)ws->frames_length;
    }
    if (put % 5 == 0 && ws->frames_length && pong_at < 0) {
      int waiting = 0;
      for (int64_t i = 0; i < ws->frames_length; i++) waiting += (vex_ws_frame_at(ws, i)->head[0] & 15) == 2;
      pong_at = put - waiting + (ws->out_at > 0 && (vex_ws_frame_at(ws, 0)->head[0] & 15) == 2);
      for (int i = 0; i < 3; i++) {
        pong++;
        vex_ws_urgent(ws, 10, (const unsigned char *)&pong, sizeof pong);
        if (i == 1) vex_ws_urgent(ws, 9, 0, 0);
      }
    }
    vex_ws_flush(ws);
    /* A frame may come in parts, and a part of the next one with it. */
    ssize_t r = read(other, given + have, sizeof given - have < 5000 ? sizeof given - have : 5000);
    if (r > 0) have += (size_t)r;
    for (size_t whole; (whole = whole_frame(given, have, &n)) > 0; memmove(given, given + whole, have)) {
      unsigned char *p = given + whole - n;
      if (client)
        for (size_t i = 0; i < n; i++) p[i] ^= given[whole - n - 4 + (i & 3)];
      wrong += (given[1] >> 7) != client;
      if ((given[0] & 15) == 10) {
        wrong += n != sizeof pong || memcmp(p, &pong, n) != 0 || got != pong_at;
        pongs++;
        pong_at = -1;
      } else if ((given[0] & 15) == 9) wrong += n != 0;
      else {
        wrong += n != (got % 3 ? (size_t)(got % 200) : size_of(got, 1));
        for (size_t i = 0; i < n; i++)
          if ((char)p[i] != letter(got, i)) {
            wrong++;
            break;
          }
        got++;
      }
      have -= whole;
    }
  }
  printf("%s: 3000 frames, up to %d waiting, %d wrong, all released: %s\n", client ? "a client" : "a server", most, wrong,
         vex_live == before && !ws->frames_length && ws->sends == 1500 && ws->sent == ws->sends ? "yes" : "no");
  printf("more than 100 pongs, each in its place: %s\n", pongs > 100 ? "yes" : "no");
  /* What never leaves is released with the socket. */
  for (int i = 0; i < 100; i++) vex_ws_frame(ws, 2, vex_alloc(100000), 100000, VEX_WS_PLAIN);
  vex_ws_flush(ws);
  vex_ws_release(ws);
  printf("values alive after: %lld\n", (long long)(vex_live - before + 1));
  close(other);
}

/* Rooms of 1, 3 and 8 texts, with six sockets that come, leave, close, and read at random.
   Each text goes to some of them. */
#define SOCKETS 6
#define JOINS 4
typedef struct {
  vex_WebSocket ws;
  int other, first, last, closing, sent[4096];  /* the numbers of the texts sent to it, those not read yet from first */
  size_t have;
  unsigned char in[32768];
  struct { vex_F_ws_join *join; int room; } joins[JOINS];
} Member;
static unsigned long long seed = 7;
static int chance(int n) {
  seed = seed * 6364136223846793005ULL + 1442695040888963407ULL;
  return (int)((seed >> 33) % (unsigned)n);
}
static void leave_room(Member *m, int k) {
  if (!m->joins[k].join) return;
  vex_ws_join_cancel(&m->joins[k].join->frame);
  vex_free(m->joins[k].join);
  m->joins[k].join = 0;
}
static int in_room(Member *m, int room) {
  for (int k = 0; k < JOINS; k++)
    if (m->joins[k].join && m->joins[k].room == room) return 1;
  return 0;
}
static const void *first_said(vex_WebSocket ws, vex_WebSocketRoom room) {
  for (int64_t i = 0; i < ws->frames_length; i++) {
    vex_WsFrame *f = vex_ws_frame_at(ws, i);
    if (f->kind == VEX_WS_ROOM && ((const vex_WsSaid *)f->data)->room == room) return f->data;
  }
  return 0;
}
static const char *numbered(int number, size_t n) {
  char *text = vex_alloc(n + 1);
  memset(text, 'a' + number % 26, n);
  text[n] = 0;
  char digits[16];
  memcpy(text, digits, (size_t)snprintf(digits, sizeof digits, "%07d", number));
  return text;
}
static void rooms(void) {
  static const int capacities[] = { 1, 3, 8 };
  static Member members[SOCKETS];
  vex_WebSocketRoom room[3];
  int64_t before = vex_live;
  int number = 0, wrong = 0, cuts = 0, closed = 0, heard = 0, left_cut = 0, full = 0;
  for (int r = 0; r < 3; r++) room[r] = vex_ws_room_new(capacities[r]);
  for (int step = 0; step < 60000; step++) {
    Member *m = &members[chance(SOCKETS)];
    if (!m->ws) {
      memset(m, 0, sizeof *m);
      m->ws = small_socket(0, &m->other);
    }
    int what = chance(40), k = chance(JOINS);
    if (what < 3 && !m->ws->why && !m->joins[k].join) {
      m->joins[k].room = chance(3);
      m->joins[k].join = (vex_F_ws_join *)vex_WebSocketRoom_join(room[m->joins[k].room], m->ws, (vex_AsyncFn_String_to_Maybe_WebSocketClose){ 0 });
      vex_ws_join_step(&m->joins[k].join->frame);
      vex_ws_receive_cancel(vex_callee);
      vex_free(vex_callee);
    } else if (what == 3) leave_room(m, k);
    else if (what == 4 && chance(4) == 0) {
      /* It closes, after what waits. */
      m->closing = 1;
      vex_ws_shut(m->ws, "The program", 1000, "");
      for (int j = 0; j < JOINS; j++) leave_room(m, j);
    } else if (what == 5 && chance(10) == 0) {
      /* The program has no use for the room any more, while its texts wait. */
      int r = chance(3);
      for (int i = 0; i < SOCKETS; i++)
        for (int j = 0; j < JOINS; j++)
          if (members[i].joins[j].room == r) leave_room(&members[i], j);
      vex_ws_room_release(room[r]);
      room[r] = vex_ws_room_new(capacities[r]);
    } else if (what < 9 && !m->ws->why && m->ws->sends == m->ws->sent) {
      size_t n = (size_t)(8 + chance(3000));
      vex_ws_frame(m->ws, 1, numbered(++number, n), n, VEX_WS_OWN);
      m->ws->sends++;
      m->sent[m->last++] = number;
    } else if (what < 11) {
      if (!m->ws->close_sent) vex_ws_urgent(m->ws, 9 + chance(2), 0, 0);
    } else if (what < 25) {
      int r = chance(3), waits = 0, was_full, told[SOCKETS] = { 0 }, writing[SOCKETS] = { 0 }, late[SOCKETS] = { 0 };
      vex_WebSocket except[SOCKETS];
      vex_List_WebSocket list = { 0, except };
      for (int i = 0; i < SOCKETS; i++) {
        if (!members[i].ws) continue;
        /* What the other side made room for is written before: nothing more is, meanwhile. */
        vex_ws_flush(members[i].ws);
        writing[i] = members[i].ws->frames_length > 0;
        late[i] = room[r]->oldest && first_said(members[i].ws, room[r]) == room[r]->oldest;
        if (chance(3) == 0) except[list.length++] = members[i].ws;
        else told[i] = in_room(&members[i], r) && !members[i].ws->why;
      }
      was_full = room[r]->held == capacities[r];
      full += was_full;
      const char *text = numbered(++number, (size_t)(8 + chance(3000)));
      vex_WebSocketRoom_broadcast(room[r], text, list);
      vex_release_text(text);
      for (int i = 0; i < SOCKETS; i++) waits |= told[i] && (writing[i] || (members[i].ws->frames_length > 0));
      for (int i = 0; i < SOCKETS; i++) {
        if (!members[i].ws) continue;
        int cut = was_full && waits && late[i];
        wrong += members[i].ws->broken != cut || (cut && members[i].ws->frames_length);
        if (cut) {
          cuts++;
          left_cut += members[i].closing;
          wrong += !members[i].closing && !strstr(members[i].ws->why_text, "the other side reads too slowly, and ");
          for (int j = 0; j < JOINS; j++) leave_room(&members[i], j);
          vex_ws_release(members[i].ws);
          close(members[i].other);
          members[i].ws = 0;
        } else if (told[i]) members[i].sent[members[i].last++] = number;
      }
    } else {
      /* The other side reads a little. */
      vex_ws_flush(m->ws);
      ssize_t got = read(m->other, m->in + m->have, (size_t)(1 + chance(6000)));
      if (got > 0) m->have += (size_t)got;
      size_t n;
      for (size_t whole; m->ws && (whole = whole_frame(m->in, m->have, &n)) > 0;) {
        int opcode = m->in[0] & 15;
        if (opcode == 1) {
          char digits[8] = "";
          memcpy(digits, m->in + whole - n, 7);
          wrong += m->first == m->last || atoi(digits) != m->sent[m->first];
          m->first++;
          heard++;
        }
        m->have -= whole;
        memmove(m->in, m->in + whole, m->have);
        if (opcode == 8) {
          wrong += !m->closing || m->first != m->last || m->ws->frames_length;
          closed++;
          vex_ws_release(m->ws);
          close(m->other);
          m->ws = 0;
        }
      }
      if (m->ws && m->last > 4000) {
        memmove(m->sent, m->sent + m->first, (size_t)(m->last - m->first) * sizeof *m->sent);
        m->last -= m->first;
        m->first = 0;
      }
    }
    /* Each room holds the texts that wait for a socket, no more than its capacity. */
    for (int r = 0; r < 3; r++) {
      int64_t held = 0, users = 0, waiting = 0, behind = 0;
      for (vex_WsSaid *s = room[r]->oldest; s; s = s->after) held++, users += s->users;
      for (vex_WsBehind *b = room[r]->behind; b; b = b->after) behind += b->texts;
      for (int i = 0; i < SOCKETS; i++)
        for (int64_t j = 0; members[i].ws && j < members[i].ws->frames_length; j++) {
          vex_WsFrame *f = vex_ws_frame_at(members[i].ws, j);
          waiting += f->kind == VEX_WS_ROOM && ((const vex_WsSaid *)f->data)->room == room[r];
        }
      wrong += held != room[r]->held || held > capacities[r] || users != waiting || behind != waiting;
    }
  }
  printf("rooms: %d wrong; full, cut, cut after they left, closed, heard, often enough: %s\n", wrong, full > 500 && cuts > 200 && left_cut > 2 && closed > 50 && heard > 5000 ? "yes" : "no");
  if (full <= 500 || cuts <= 200 || left_cut <= 2 || closed <= 50 || heard <= 5000) printf("%d %d %d %d %d\n", full, cuts, left_cut, closed, heard);
  for (int i = 0; i < SOCKETS; i++) {
    if (!members[i].ws) continue;
    for (int j = 0; j < JOINS; j++) leave_room(&members[i], j);
    vex_ws_release(members[i].ws);
    close(members[i].other);
  }
  for (int r = 0; r < 3; r++) vex_ws_room_release(room[r]);
  printf("values alive after: %lld\n", (long long)(vex_live - before));
}

int main(void) {
  /* Something lost would be waited for. */
  alarm(100);
  frames(0);
  frames(1);
  rooms();
  held = mmap(0, sizeof *held, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
  if (held == MAP_FAILED) return 1;
  for (int run = 0; run < 2; run++) {
    printf("== %s ==\n", run ? "vexc --run" : "compiled");
    fflush(stdout);
    pid_t server = fork();
    if (server == 0) {
      setenv("VEX_LEAKS", "server.leaks", 1);
      if (!run) exit(vex_program_main());
      execlp("vexc", "vexc", "--run", "main.vex", (char *)0);
      _exit(127);
    }
    people(server, run);
    long long left = -1;
    FILE *f = run ? 0 : fopen("server.leaks", "r");
    if (f && fscanf(f, "%lld", &left) != 1) left = -1;
    if (f) fclose(f);
    if (!run) printf("the server left %lld values alive\n", left);
  }
  return 0;
}
