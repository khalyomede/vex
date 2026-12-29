/* A port. Its type is written by generate: a record like those of a program.
   Needs: texts.c, memory.c. */
#include "dates.c"

/* Port(value =) with a number known only while running: one that is written in the code is
   checked while compiling. */
static Result_Port_Error vex_Port_of(int64_t value) {
  if (value < 1 || value > 65535) return (Result_Port_Error){ .ok = 0, .error = vex_error_of(VEX_KIND_InvalidPortError) };
  return (Result_Port_Error){ .ok = 1, .value = { value } };
}
static const char *vex_Port_to_string(vex_T_Port a) { return vex_integer_to_text(a.f_value); }
