/* Random numbers are asked to the system 32 at a time: whatever the number of draws, none
   is given twice, and each bit is set about half the time. The runtime is the one vexc
   wrote for main.vex, in main.c. */
#define main vex_program_main
#include "main.c"
#undef main

#define DRAWS 100000
static uint64_t drawn[DRAWS];
static int order(const void *a, const void *b) {
  uint64_t x = *(const uint64_t *)a, y = *(const uint64_t *)b;
  return (x > y) - (x < y);
}

int main(void) {
  vex_leaks_start();
  int even = 1, twice = 0;
  for (int i = 0; i < DRAWS; i++) drawn[i] = vex_random_u64();
  for (int bit = 0; bit < 64; bit++) {
    int set = 0;
    for (int i = 0; i < DRAWS; i++) set += (int)(drawn[i] >> bit & 1);
    /* 1,000 away from half is more than 6 standard deviations. */
    if (set < DRAWS / 2 - 1000 || set > DRAWS / 2 + 1000) even = 0;
  }
  qsort(drawn, DRAWS, sizeof *drawn, order);
  for (int i = 1; i < DRAWS; i++) twice += drawn[i] == drawn[i - 1];
  printf("%d draws: %d given twice, each bit set half the time: %s\n", DRAWS, twice, even ? "yes" : "no");
  return 0;
}
