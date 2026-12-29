/* JSON read from the body of a request, where it is: nothing may be read past the end of the
   body, which AddressSanitizer checks, nor written in a block that the program also uses. A
   body gives what the same text gives, wherever it is cut and whatever made it, and one that
   came from the network is in memory once. The runtime is the one vexc wrote for main.vex, in
   main.c. */
#define _GNU_SOURCE
#include <malloc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>
/* What the program holds, in bytes, and the most it held. */
static long held, held_most;
static void *hold(void *p) {
  if (p && (held += (long)malloc_usable_size(p)) > held_most) held_most = held;
  return p;
}
static void let_go(void *p) {
  if (p) held -= (long)malloc_usable_size(p);
}
static void *counted_malloc(size_t n) { return hold(malloc(n)); }
static void *counted_realloc(void *p, size_t n) {
  let_go(p);
  return hold(realloc(p, n));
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

/* The ways a body is made. From the network, it comes with its head, in two parts, or in
   chunks. From the program, only the request has it, or the program has it too. */
enum { WITH_HEAD, IN_PARTS, IN_CHUNKS, ALONE, SHARED, WAYS };
static const char *const ways[] = { "with its head", "in two parts", "in chunks", "of the program", "of the program, shared" };

static vex_Bytes made(int way, const char *bytes, size_t n) {
  if (way >= ALONE) return vex_bytes_of((int64_t)n, bytes);
  vex_Body body = { .max = 1 << 24, .left = way == IN_CHUNKS ? 0 : n, .chunked = way == IN_CHUNKS, .request = 1 };
  size_t first = way == WITH_HEAD ? n : n / 3;
  static char came[3 << 20], after[1000];
  const char *from = bytes, *end = bytes + first, *rest;
  size_t length = 0;
  if (way == IN_CHUNKS) {
    for (size_t i = 0, k = 1; i < n; i += k, k = k * 2 + 1) {
      if (k > n - i) k = n - i;
      length += (size_t)sprintf(came + length, "%zx\r\n", k);
      memcpy(came + length, bytes + i, k);
      length += k;
      length += (size_t)sprintf(came + length, "\r\n");
    }
    length += (size_t)sprintf(came + length, "0\r\n\r\n");
    from = came;
    end = came + length;
  }
  int took = vex_body_start(&body, &from, end), ends[2];
  if (way == IN_PARTS && first < n) {
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, ends) < 0) exit(2);
    vex_Wire wire = vex_wire_of(ends[1]);
    for (size_t sent = first; took == VEX_BODY_MORE;) {
      size_t k = n - sent < 50000 ? n - sent : 50000;
      if (write(ends[0], bytes + sent, k) != (ssize_t)k) exit(2);
      for (sent += k; took == VEX_BODY_MORE && (size_t)body.bytes.length < sent;)
        took = vex_body_more(&body, &wire, after, sizeof after, &rest, &end);
    }
    close(ends[0]);
    close(ends[1]);
  }
  if (took != VEX_BODY_WHOLE) printf("not a whole body: %d\n", took);
  return vex_body_give(&body);
}

/* What reading gave: the value written in JSON, or the error. */
static const char *told(int ok, void *value, const vex_JsonType *type, VexError e) {
  if (!ok) {
    const char *message = vex_error_message(e);
    vex_release_Error(e);
    return message;
  }
  vex_JsonOut out = { 0, 0, 0 };
  if (type == &vex_json_of_Node) vex_json_write_Node(&out, *(vex_T_Node *)value);
  else vex_json_write_Float(&out, *(double *)value);
  if (type->release) type->release(value, type);
  return vex_out_done(&out);
}
static int tried, wrong;
/* Reads the bytes as each of these bodies, and as a text, where a 0 is given as a 1. */
static void check(const char *bytes, size_t n, const vex_JsonType *type) {
  union { vex_T_Node node; double number; } value;
  VexError e = { 0, 0, 0 };
  char *text = malloc(n + 1);
  for (size_t i = 0; i < n; i++) text[i] = bytes[i] ? bytes[i] : 1;
  text[n] = '\0';
  int utf8 = vex_utf8((const unsigned char *)text, (int64_t)n);
  int ok = vex_json_parse(text, &value, type, &e);
  const char *expected = told(ok, &value, type, e);
  free(text);
  vex_Map headers = vex_http_headers(VEX_TEXT("application/json"));
  for (int way = 0; way < WAYS; way++) {
    vex_Bytes body = made(way, bytes, n);
    if (way == SHARED) vex_retain(body.items);
    const unsigned char *block = body.items;
    e = (VexError){ 0, 0, 0 };
    tried++;
    if (vex_http_json_ok(headers, body, &e) != utf8) {
      if (!wrong++) printf("%s, %zu bytes: UTF-8 or not?\n", ways[way], n);
    } else if (utf8) {
      ok = vex_json_parse_body(&body, 1, &value, type, &e);
      const char *found = told(ok, &value, type, e);
      if (strcmp(found, expected) != 0 && !wrong++) printf("%s, %zu bytes: %s\n  a text: %s\n", ways[way], n, found, expected);
      vex_release_text(found);
    }
    if (memcmp(body.items, bytes, n) != 0 && !wrong++) printf("%s, %zu bytes: the body changed\n", ways[way], n);
    if (way == SHARED && body.items != block && !wrong++) printf("%s: the block changed\n", ways[way]);
    if (way == SHARED) vex_http_bytes_release(body);
    vex_http_bytes_release(body);
  }
  vex_text_map_release(headers);
  vex_release_text(expected);
}
static void done(const char *what) {
  printf("%s: %d bodies read, %d wrong\n", what, tried, wrong);
  tried = wrong = 0;
}

/* Reads a large body, and says how much was held meanwhile beyond it and its value. */
static void large(int way, const char *bytes, size_t n) {
  vex_T_Node node;
  VexError e = { 0, 0, 0 };
  vex_Bytes body = made(way, bytes, n);
  if (way == SHARED) vex_retain(body.items);
  long before = held_most = held;
  int ok = vex_json_parse_body(&body, 1, &node, &vex_json_of_Node, &e);
  printf("%s: %s, %.1f times its length held\n", ways[way], ok ? "read" : "not read", (double)(held_most - before) / (double)n);
  if (ok) vex_json_release_object(&node, &vex_json_of_Node);
  if (way == SHARED) vex_http_bytes_release(body);
  vex_http_bytes_release(body);
}

int main(void) {
  static const char all[] =
      "{\"id\":-120,\"ratio\":2.5e-1,\"price\":12.50,\"name\":\"a \\u00e9\\ud83d\\ude00 \\\\ \xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80\",\n"
      "\t\"kind\":\"Sm\\u0061ll\",\"ratios\":[0,-0,1.5, 1E+2 ,3],\"other\":[true,false,null,{\"a\":[]}],\"named\":{\"a b\":1,\"\\n\":2},\n"
      "\t\"next\":{\"id\":0,\"ratio\":0.125,\"more\":\"\\ud83d\\ude00\",\"next\":null,\"name\":null,\"last\":\"a longer text, of over eight letters\"},\"last\":7} \r\n";
  static const char *const letters[] = { "\xc3\xa9", "\xe2\x82\xac", "\xf0\x9f\x98\x80" };
  static const char *const numbers[] = { "-12.5e-3", "0x1F", "0123", "-0123.5", "-0x1p4", "1e400", "123456789.123456789", "0", "7 ", "1.5]", "1,5", "1.2.3", "nan", "-inf" };
  static char bytes[2 << 20];
  size_t n = sizeof all - 1;
  vex_leaks_start();

  vex_T_Node node;
  VexError e = { 0, 0, 0 };
  const char *whole = told(vex_json_parse(all, &node, &vex_json_of_Node, &e), &node, &vex_json_of_Node, e);
  printf("%s\n", whole);
  vex_release_text(whole);
  for (size_t i = 0; i <= n; i++) check(all, i, &vex_json_of_Node);
  done("cut at each place");
  for (size_t i = 0; i < n; i++) {
    memcpy(bytes, all, n);
    bytes[i] = 0;
    check(bytes, n, &vex_json_of_Node);
    check(bytes, i + 1, &vex_json_of_Node);
  }
  done("a byte 0 at each place, then right before the end");
  for (size_t i = 0; i < n; i++) {
    memcpy(bytes, all, n);
    bytes[i] = (char)0xff;
    bytes[n - i / 2 - 1] = 0;
    check(bytes, n, &vex_json_of_Node);
  }
  done("not UTF-8 at each place, with a byte 0");
  for (size_t k = 0; k < sizeof numbers / sizeof *numbers; k++)
    for (size_t i = 0; i <= strlen(numbers[k]); i++) check(numbers[k], i, &vex_json_of_Float);
  done("numbers, cut at each place");

  /* With a byte 0, whether a long body is UTF-8 is looked at 4096 bytes at a time: letters of
     several bytes there, then one of their bytes missing. */
  for (int k = 0; k < 3; k++)
    for (size_t before = 0; before < 4; before++) {
      memset(bytes, 'x', before);
      for (n = before; n < 9000; n += strlen(letters[k])) strcpy(bytes + n, letters[k]);
      bytes[n++] = 0;
      check(bytes, n, &vex_json_of_Node);
      for (size_t i = 4090; i < 4100; i++) {
        char kept = bytes[i];
        bytes[i] = 'x';
        check(bytes, n, &vex_json_of_Node);
        bytes[i] = (char)0x80;
        check(bytes, n, &vex_json_of_Node);
        bytes[i] = kept;
      }
    }
  done("long, with letters of several bytes and a byte 0");

  /* A text the type does not have, so the value takes nothing. */
  n = (size_t)sprintf(bytes, "{\"id\":1,\"ratio\":1,\"other\":\"");
  while (n < 1 << 20) bytes[n++] = 'x';
  n += (size_t)sprintf(bytes + n, "\"}");
  for (int way = 0; way < WAYS; way++) large(way, bytes, n);
  return 0;
}
