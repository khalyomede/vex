/* WebSockets: the key a client sends, and what answers it.
   Needs: base64.c. */
#include "websocket.h"


/* The handshake: SHA-1 of the key and a fixed text, in base64. */
static void vex_ws_sha1(const unsigned char *data, size_t n, unsigned char out[20]) {
  uint32_t h[5] = { 0x67452301u, 0xEFCDAB89u, 0x98BADCFEu, 0x10325476u, 0xC3D2E1F0u };
  size_t total = ((n + 8) / 64 + 1) * 64;
  for (size_t at = 0; at < total; at += 64) {
    uint32_t w[80];
    for (int i = 0; i < 16; i++) {
      w[i] = 0;
      for (int k = 0; k < 4; k++) {
        size_t p = at + (size_t)i * 4 + (size_t)k;
        uint32_t b = p < n ? data[p] : p == n ? 0x80 : p >= total - 8 ? (uint32_t)(((uint64_t)n * 8) >> (8 * (total - 1 - p))) & 0xFF : 0;
        w[i] = w[i] << 8 | b;
      }
    }
#define VEX_ROL(x, k) ((x) << (k) | (x) >> (32 - (k)))
    for (int i = 16; i < 80; i++) w[i] = VEX_ROL(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4];
    for (int i = 0; i < 80; i++) {
      uint32_t f = i < 20 ? (b & c) | (~b & d) : i < 40 ? b ^ c ^ d : i < 60 ? (b & c) | (b & d) | (c & d) : b ^ c ^ d;
      uint32_t k = i < 20 ? 0x5A827999u : i < 40 ? 0x6ED9EBA1u : i < 60 ? 0x8F1BBCDCu : 0xCA62C1D6u;
      uint32_t t = VEX_ROL(a, 5) + f + e + k + w[i];
      e = d;
      d = c;
      c = VEX_ROL(b, 30);
      b = a;
      a = t;
    }
#undef VEX_ROL
    h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e;
  }
  for (int i = 0; i < 20; i++) out[i] = (unsigned char)(h[i / 4] >> (24 - 8 * (i % 4)));
}
/* What answers this key. */
static void vex_ws_accept(const char *key, char out[29]) {
  char joined[64];
  unsigned char hash[20];
  snprintf(joined, sizeof joined, "%.24s258EAFA5-E914-47DA-95CA-C5AB0DC85B11", key);
  vex_ws_sha1((const unsigned char *)joined, strlen(joined), hash);
  vex_base64_write(hash, 20, 1, out);
}
/* A key is 16 bytes in base64. */
static int vex_ws_key_ok(const char *key) {
  unsigned char bytes[20];
  return strlen(key) == 24 && vex_base64_read(key, 24, 1, bytes) == 16;
}
