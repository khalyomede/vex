/* What vexc asks the system that no library of OCaml has. src/build.ml puts it in vexc, and
   src/clock.js does the same for the playground.

   Whole microseconds on a clock that never goes back, the one compiled programs use (see
   vex_now in src/runtime/clock.c): the time of the computer can be corrected at any moment. */
#include <time.h>
#include <caml/alloc.h>
#include <caml/mlvalues.h>

double vexc_steady_clock(value unit) {
  struct timespec t;
  (void)unit;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (double)t.tv_sec * 1e6 + (double)(t.tv_nsec / 1000);
}

/* The same for OCaml's bytecode, which the tests of the playground use. */
value vexc_steady_clock_byte(value unit) { return caml_copy_double(vexc_steady_clock(unit)); }
