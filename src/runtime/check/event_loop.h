/* The event loop, in the form main asks for: for an editor or a C compiler reading process.c
   and the files after it. generate chooses it for a program (see several). */
#ifdef VEX_ONE_TASK
#include "../one_task.c"
#else
#include "../loop.c"
#endif
