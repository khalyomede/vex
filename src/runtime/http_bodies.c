/* HTTP: reading a body, a request's or an answer's.
   Needs: http.c, texts.c (a hexadecimal digit), clock.c, memory.c. */
#include "http.c"


/* A body, a request's or an answer's: it is read right into the block of the Bytes the
   program gets, which grows as it comes, whatever its sender says its size is. So there is
   no other copy of it, and what is not used yet of a large block takes no memory. A body over
   the limit is refused before any of it is read when its size is said, or the size of the
   chunk that goes over; without a size, once one byte over the limit came. Each byte that
   came is looked at once. */
#define VEX_BODY_AT_ONCE (1 << 18)
typedef struct {
  vex_Bytes bytes;      /* what was read of it, items being 0 before it starts and once it is taken */
  size_t room, most;    /* how many bytes its block holds, and will hold at most, and one more */
  uint64_t max;         /* the size of the largest body */
  uint64_t left;        /* how many bytes come before the next chunk, or the end */
  uint64_t around;      /* in a request: how many bytes came that are not the body's, nor needed to cut it */
  int chunked, at;      /* in a chunked body: where it is between two chunks */
  int last;             /* whether the last chunk came */
  int to_end;           /* whether the body ends with the connection */
  int request;          /* whether it is a request's */
} vex_Body;
static void vex_body_drop(vex_Body *B) {
  if (B->bytes.items) vex_http_bytes_release(B->bytes);
  memset(B, 0, sizeof *B);
}
/* The body's block, made for size bytes, and the 0 that will follow them. */
static void vex_body_resize(vex_Body *B, size_t size) {
  B->bytes.items = vex_resize(B->bytes.items, size + 1);
  B->room = size;
}
/* How many of the bytes left can go in the body's block, which grows when it is full. */
static size_t vex_body_room(vex_Body *B) {
  size_t used = (size_t)B->bytes.length;
  if (used == B->room) vex_body_resize(B, B->room > B->most / 2 ? B->most : B->room * 2);
  size_t room = B->room - used;
  return room < B->left ? room : (size_t)B->left;
}
/* What reading the body came to: more is to come, now or later, it is whole, it is not
   valid, it is over the limit, the connection ended before it, or TLS says that it was cut,
   which is never the end of a body. */
enum { VEX_BODY_MORE, VEX_BODY_LATER, VEX_BODY_WHOLE, VEX_BODY_BAD, VEX_BODY_LARGE, VEX_BODY_CUT, VEX_BODY_LOST };
/* What surrounds the chunks of a chunked body: a line with the size of the chunk in
   hexadecimal, its bytes, then an empty line. The last chunk has a size of 0, and other
   headers may follow it, the trailers, until an empty line: they are of no use here, so
   what follows an answer is not read, but a request must be read whole, as another may
   come after it. Extensions may follow a size, and are of no use either. In a request, both,
   and the zeros a size starts with, may take VEX_BODY_AROUND bytes more than the body
   itself, so no client can send them without end; an answer has the time its request has.
   The lines of a request must be as those of its head: a CR or an LF alone could be an end
   of line for a proxy before this server. */
#define VEX_BODY_AROUND 16384
enum { VEX_AT_SIZE, VEX_AT_DIGITS, VEX_AT_REST, VEX_AT_LINE_END, VEX_AT_DATA_CR, VEX_AT_DATA_LF, VEX_AT_TRAILER, VEX_AT_END };
/* Takes the bytes from *from to e that are the body's: *from is then after them. */
static int vex_body_take(vex_Body *B, const char **from, const char *e) {
  const char *p = *from;
  int took = VEX_BODY_MORE;
  while (p < e && took == VEX_BODY_MORE) {
    if (B->left && B->at == VEX_AT_DATA_CR) {
      size_t k = vex_body_room(B);
      if (k > (size_t)(e - p)) k = (size_t)(e - p);
      memcpy(B->bytes.items + B->bytes.length, p, k);
      B->bytes.length += (int64_t)k;
      B->left -= k;
      p += k;
      continue;
    }
    if (!B->chunked) break;
    char c = *p++;
    int h = vex_hex_digit((unsigned char)c), around = B->last; /* around: the chunks do not need c */
    switch (B->at) {
    case VEX_AT_DATA_CR:
    case VEX_AT_DATA_LF:
      if (c != (B->at == VEX_AT_DATA_CR ? '\r' : '\n')) took = VEX_BODY_BAD;
      B->at = B->at == VEX_AT_DATA_CR ? VEX_AT_DATA_LF : VEX_AT_SIZE;
      break;
    case VEX_AT_SIZE:
    case VEX_AT_DIGITS:
      if (h >= 0) {
        /* A size that does not fit is over any limit. */
        if (B->left >> 57) took = VEX_BODY_LARGE;
        B->left = B->left * 16 + (uint64_t)h;
        B->at = VEX_AT_DIGITS;
        around = !B->left;
        break;
      }
      if (B->at == VEX_AT_SIZE || (B->request && c != '\r' && c != ';' && c != ' ' && c != '\t')) took = VEX_BODY_BAD;
      B->at = VEX_AT_REST;
    /* fallthrough */
    case VEX_AT_REST:
      if (c == '\r') {
        B->at = VEX_AT_LINE_END;
        break;
      }
      around = 1;
      if (c == '\n' && B->request) took = VEX_BODY_BAD;
      break;
    case VEX_AT_LINE_END:
      if (c != '\n') {
        around = 1;
        if (B->request) took = VEX_BODY_BAD;
        if (c != '\r') B->at = VEX_AT_REST;
      } else if (B->last) B->at = VEX_AT_TRAILER;
      else if (B->left > B->max - (uint64_t)B->bytes.length) took = VEX_BODY_LARGE;
      else if (B->left) B->at = VEX_AT_DATA_CR;
      else if (B->request) {
        B->last = 1;
        B->at = VEX_AT_TRAILER;
      } else took = VEX_BODY_WHOLE;
      break;
    case VEX_AT_TRAILER:
      B->at = c == '\r' ? VEX_AT_END : VEX_AT_REST;
      if (c == '\n') took = VEX_BODY_BAD;
      break;
    case VEX_AT_END:
      took = c == '\n' ? VEX_BODY_WHOLE : VEX_BODY_BAD;
      break;
    }
    if (around && B->request && took == VEX_BODY_MORE && ++B->around > (uint64_t)B->bytes.length + VEX_BODY_AROUND) took = VEX_BODY_BAD;
  }
  *from = p;
  if (took != VEX_BODY_MORE || B->chunked || B->left) return took;
  return B->to_end ? VEX_BODY_LARGE : VEX_BODY_WHOLE;
}
/* The body starts, chunked, to_end, max, and left without chunks, being set: with the bytes
   from *from to e, which came with its head. */
static int vex_body_start(vex_Body *B, const char **from, const char *e) {
  size_t room = B->chunked || B->to_end ? 4096 : 65536;
  if (room < (size_t)(e - *from)) room = (size_t)(e - *from);
  B->most = B->chunked ? B->max : B->left;
  B->at = B->chunked ? VEX_AT_SIZE : VEX_AT_DATA_CR;
  B->room = room < B->most ? room : B->most;
  B->bytes = (vex_Bytes){ 0, vex_alloc(B->room + 1) };
  return vex_body_take(B, from, e);
}
/* Reads more of the body, right into its block; with chunks, what follows the end of this
   one is read apart, at the same time, in after. What came after the body, if anything, is
   there from *rest to *end. */
static int vex_body_more(vex_Body *B, vex_Wire *wire, char *after, size_t size, const char **rest, const char **end) {
  int inside = B->left && B->at == VEX_AT_DATA_CR;
  size_t k = inside ? vex_body_room(B) : 0;
  if (k > VEX_BODY_AT_ONCE) k = VEX_BODY_AT_ONCE;
  struct iovec to[2] = { { B->bytes.items + B->bytes.length, k }, { after, size } };
  struct msghdr m;
  memset(&m, 0, sizeof m);
  m.msg_iov = inside ? to : to + 1;
  m.msg_iovlen = 1 + (inside && B->chunked && k == B->left);
  *rest = *end = after;
  /* TLS fills one place at a time. */
  ssize_t n = wire->link ? vex_wire_read(wire, m.msg_iov->iov_base, m.msg_iov->iov_len) : recvmsg(wire->fd, &m, 0);
  if (n < 0 && vex_try_later()) return VEX_BODY_LATER;
  if (n < 0 && wire->link) return VEX_BODY_LOST;
  if (n <= 0) return B->to_end ? VEX_BODY_WHOLE : VEX_BODY_CUT;
  if (k > (size_t)n) k = (size_t)n;
  B->bytes.length += (int64_t)k;
  B->left -= k;
  *end = after + ((size_t)n - k);
  return vex_body_take(B, rest, *end);
}
/* The whole body, given to the program. A 0 follows it, so request.json<Book>() reads it where
   it is: the room of its block, 0 unless a 0 follows the bytes, says so (but over 4 GB, where
   it does not fit). */
static vex_Bytes vex_body_give(vex_Body *B) {
  size_t length = (size_t)B->bytes.length;
  if (B->room > length) vex_body_resize(B, length);
  vex_Bytes bytes = B->bytes;
  bytes.items[length] = 0;
  if (length < UINT32_MAX) vex_head(bytes.items)->room = (uint32_t)length + 1;
  memset(B, 0, sizeof *B);
  return bytes;
}
