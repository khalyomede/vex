#include <stdio.h>

int main(void) {
  int failed = fputs("hello world\n", stdout) == EOF || fflush(stdout) == EOF;
  return failed ? 1 : 0;
}
