// src/clock.c for the playground: whole microseconds on the browser's clock that never goes back.
//Provides: vexc_steady_clock_byte
function vexc_steady_clock_byte(unit) {
  return Math.floor(globalThis.performance.now() * 1000);
}
