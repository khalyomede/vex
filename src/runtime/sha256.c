/* SHA-256: 32 bytes that stand for any data, the HMAC made with it, which needs a key too, and
   the PBKDF2 made with this one, slow on purpose, for src/library.
   Needs: memory.c. */
#include "bytes.c"


/* SHA-256, as FIPS 180-4 describes it. Its constants are the first 32 bits after the dot of the
   cube roots of the first 64 primes, and it starts with those of the square roots of 8. */
static const uint32_t vex_sha256_constants[64] = {
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
};
static uint32_t vex_turned(uint32_t x, int bits) { return x >> bits | x << (32 - bits); }
/* Mixes whole blocks of 64 bytes into the state. */
static void vex_sha256_blocks(uint32_t state[8], const unsigned char *p, size_t blocks) {
  uint32_t w[64];
  for (; blocks; blocks--, p += 64) {
    for (int i = 0; i < 16; i++)
      w[i] = (uint32_t)p[4 * i] << 24 | (uint32_t)p[4 * i + 1] << 16 | (uint32_t)p[4 * i + 2] << 8 | p[4 * i + 3];
    for (int i = 16; i < 64; i++) {
      uint32_t x = w[i - 15], y = w[i - 2];
      w[i] = w[i - 16] + (vex_turned(x, 7) ^ vex_turned(x, 18) ^ x >> 3) + w[i - 7] + (vex_turned(y, 17) ^ vex_turned(y, 19) ^ y >> 10);
    }
    uint32_t a = state[0], b = state[1], c = state[2], d = state[3], e = state[4], f = state[5], g = state[6], h = state[7];
    for (int i = 0; i < 64; i++) {
      uint32_t s = h + (vex_turned(e, 6) ^ vex_turned(e, 11) ^ vex_turned(e, 25)) + ((e & f) ^ (~e & g)) + vex_sha256_constants[i] + w[i];
      uint32_t t = (vex_turned(a, 2) ^ vex_turned(a, 13) ^ vex_turned(a, 22)) + ((a & b) ^ (a & c) ^ (b & c));
      h = g; g = f; f = e; e = d + s; d = c; c = b; b = a; a = s + t;
    }
    state[0] += a; state[1] += b; state[2] += c; state[3] += d;
    state[4] += e; state[5] += f; state[6] += g; state[7] += h;
  }
}
static void vex_sha256_start(uint32_t state[8]) {
  static const uint32_t start[8] = {
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
  };
  memcpy(state, start, sizeof start);
}
/* Mixes the end of the data, after the whole blocks that the state already holds: before is how
   many bytes these have. */
static void vex_sha256_end(uint32_t state[8], size_t before, const unsigned char *data, size_t length, unsigned char out[32]) {
  /* What is left after the whole blocks, a bit at 1, zeros, then how many bits there were on
     the last 8 bytes: one more block, or two when they do not fit in it. */
  unsigned char last[128] = { 0 };
  size_t rest = length % 64, size = rest < 56 ? 64 : 128;
  vex_sha256_blocks(state, data, length / 64);
  memcpy(last, data + (length - rest), rest);
  last[rest] = 0x80;
  for (int i = 0; i < 8; i++) last[size - 1 - i] = (unsigned char)((uint64_t)(before + length) * 8 >> 8 * i);
  vex_sha256_blocks(state, last, size / 64);
  for (int i = 0; i < 32; i++) out[i] = (unsigned char)(state[i / 4] >> (24 - 8 * (i % 4)));
}
static void vex_sha256(const unsigned char *data, size_t length, unsigned char out[32]) {
  uint32_t state[8];
  vex_sha256_start(state);
  vex_sha256_end(state, 0, data, length, out);
}
static vex_Bytes vex_Bytes_to_sha256(vex_Bytes a) {
  unsigned char *items = vex_alloc(32);
  vex_sha256(a.items, (size_t)a.length, items);
  return (vex_Bytes){ 32, items };
}
/* HMAC, as RFC 2104 describes it: the SHA-256 of a block made with the key and of the data, then
   the one of another block made with the key and of these 32 bytes. These two states only hold
   the key, so many HMACs with the same one can start from copies of them. */
static void vex_hmac_sha256_key(const unsigned char *key, size_t length, uint32_t inner[8], uint32_t outer[8]) {
  unsigned char block[64] = { 0 };
  if (length > 64) vex_sha256(key, length, block);
  else memcpy(block, key, length);
  for (int i = 0; i < 64; i++) block[i] ^= 0x36;
  vex_sha256_start(inner);
  vex_sha256_blocks(inner, block, 1);
  for (int i = 0; i < 64; i++) block[i] ^= 0x36 ^ 0x5c;
  vex_sha256_start(outer);
  vex_sha256_blocks(outer, block, 1);
}
static vex_Bytes vex_Bytes_to_hmac_sha256(vex_Bytes a, vex_Bytes key) {
  uint32_t inner[8], outer[8];
  unsigned char *items = vex_alloc(32);
  vex_hmac_sha256_key(key.items, (size_t)key.length, inner, outer);
  vex_sha256_end(inner, 64, a.items, (size_t)a.length, items);
  vex_sha256_end(outer, 64, items, 32, items);
  return (vex_Bytes){ 32, items };
}
/* PBKDF2, as RFC 8018 describes it, for its first 32 bytes: the HMAC of the salt and of the
   number of this block, 1, then of what it gave, so many times, all combined. The key is a
   password, mixed only once. Programs do not see it: it blocks the other tasks while it runs. */
__attribute__((unused)) static vex_Bytes vex_Bytes_to_pbkdf2_sha256(vex_Bytes password, vex_Bytes salt, int64_t rounds) {
  uint32_t inner[8], outer[8], state[8];
  unsigned char last[32], *items = vex_alloc(32), *first = vex_alloc((size_t)salt.length + 4);
  memcpy(first, salt.items, (size_t)salt.length);
  memcpy(first + salt.length, "\0\0\0\1", 4);
  vex_hmac_sha256_key(password.items, (size_t)password.length, inner, outer);
  for (int64_t round = 0; round < rounds; round++) {
    memcpy(state, inner, sizeof state);
    vex_sha256_end(state, 64, round ? last : first, round ? 32 : (size_t)salt.length + 4, last);
    memcpy(state, outer, sizeof state);
    vex_sha256_end(state, 64, last, 32, last);
    for (int i = 0; i < 32; i++) items[i] = round ? items[i] ^ last[i] : last[i];
  }
  vex_free(first);
  return (vex_Bytes){ 32, items };
}
