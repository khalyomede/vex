/* Channel and Sender.
   Needs: tasks.c, waiting.c, clock.c, memory.c. */
#include "turns.c"

/* Channels. A channel keeps the values sent and not received yet, in the order sent, up
   to its capacity, each in the block a Maybe points to, so receive gives it as it is. Its
   receiving end (Channel<T>, a vex_ChanEnd) is a counted block of its own, held only by
   the variables of tasks: once the last one is released, the values waiting are freed,
   and a value sent after that is freed at once, the channel still counting it as
   waiting, so a sender to a full channel waits as it would have. The channel itself is
   counted by its receiving end and by each Sender (a vex_Chan *).
   A task waiting to receive, or to send to a full channel, is parked on the channel,
   outside the loop's lists, and the task that sends, or makes room, wakes the first one.
   Each such wait has a limit (within =): a parked task is also in vex_timers, and the
   loop wakes it once its limit is over, with timed_out set;
   its frame then gives a TimeoutError, unless what it waited for came meanwhile, which
   wins (see vex_loop). */
struct vex_Chan {
  void **items;  /* a ring of size slots, from first; 0 once the receiving end is gone */
  int64_t size, first, length, capacity;
  int open;      /* whether its receiving end is still held */
  void (*drop)(void *);  /* releases a value's block */
  vex_Task *receivers, *receivers_last, *senders, *senders_last;
};
struct vex_ChanEnd { vex_Chan *chan; };
__attribute__((unused)) static vex_ChanEnd *vex_chan_new(int64_t capacity, void (*drop)(void *)) {
  vex_Chan *c = vex_alloc(sizeof *c);
  memset(c, 0, sizeof *c);
  c->capacity = capacity;
  c->open = 1;
  c->drop = drop;
  vex_ChanEnd *e = vex_alloc(sizeof *e);
  e->chan = c;
  return e;
}
/* A Sender is released: the channel is freed with its last user, its values already freed
   with its receiving end. */
static void vex_chan_release(vex_Chan *c) {
  if (vex_drop(c)) vex_free(c);
}
__attribute__((unused)) static vex_Chan *vex_chan_share(vex_Chan *c) {
  vex_retain(c);
  return c;
}
/* The receiving end is released: once no task holds it, the values waiting are freed. */
static void vex_chan_end_release(vex_ChanEnd *e) {
  if (!vex_drop(e)) return;
  vex_Chan *c = e->chan;
  vex_free(e);
  void **items = c->items;
  int64_t first = c->first, size = c->size, length = c->length;
  c->open = 0;
  c->items = 0;
  c->size = 0;
  c->first = 0;
  for (int64_t i = 0; i < length; i++) c->drop(items[(first + i) % size]);
  if (items) vex_free(items);
  vex_chan_release(c);
}
__attribute__((unused)) static vex_ChanEnd *vex_chan_end_share(vex_ChanEnd *e) {
  vex_retain(e);
  return e;
}
/* channel.sender(): borrows the receiving end. */
__attribute__((unused)) static vex_Chan *vex_chan_sender(vex_ChanEnd *e) {
  vex_retain(e->chan);
  return e->chan;
}
/* The running task parks on c, to receive or to send, until its limit. */
static int vex_chan_park(vex_Chan *c, int receiving, int64_t until) {
  vex_Task *t = vex_running;
  t->place = receiving ? VEX_TO_RECEIVE : VEX_TO_SEND;
  t->on.chan = c;
  t->woken = 0;
  if (receiving) vex_list_add(&c->receivers, &c->receivers_last, t);
  else vex_list_add(&c->senders, &c->senders_last, t);
  vex_timer_add(t, until);
  return VEX_WAIT;
}
static void vex_chan_leave(vex_Task *t) {
  vex_Chan *c = t->on.chan;
  if (t->place == VEX_TO_RECEIVE) vex_list_remove(&c->receivers, &c->receivers_last, t);
  else vex_list_remove(&c->senders, &c->senders_last, t);
  t->woken = t->place;
}
/* A task woken for what came on c is cancelled before it could run: the next one waiting
   goes on in its place, or it would wait although a value, or room, is there. */
static void vex_chan_hand_over(vex_Chan *c, vex_Task *t) {
  if (!t->woken) return;
  vex_Task *next = t->woken == VEX_TO_RECEIVE ? (c->length > 0 ? c->receivers : 0) : (c->length < c->capacity ? c->senders : 0);
  t->woken = 0;
  if (next) vex_go_on(next);
}
/* await task(within =): the task did not end in time, so it was cancelled. */
__attribute__((cold)) static VexError vex_task_timeout(int64_t milliseconds) {
  return vex_timeout_error("The task did not end within", milliseconds, ", so it was cancelled.");
}
/* sender.send(value =, within =): a frame holding the channel and the value's block, both
   its own, until the limit; once it is over, the value is freed, not sent, and the frame
   gives a TimeoutError. */
typedef struct { vex_Frame frame; int ok; VexError error; vex_Chan *chan; void *value; vex_Task *task; int64_t limit, until; } vex_F_send;
static int vex_send_step(vex_Frame *f) {
  vex_F_send *F = (vex_F_send *)f;
  vex_Chan *c = F->chan;
  int late = vex_running->timed_out;
  vex_running->timed_out = 0;
  if (c->length >= c->capacity) {
    if (late) {
      F->task = 0;
      c->drop(F->value);
      F->value = 0;
      F->chan = 0;
      vex_chan_release(c);
      F->ok = 0;
      F->error = vex_timeout_error("The channel stayed full for", F->limit, ", so the value was not sent.");
      return VEX_DONE;
    }
    F->task = vex_running;
    if (!F->until) F->until = vex_sleep_until(F->limit);
    return vex_chan_park(c, 0, F->until);
  }
  if (c->open) {
    if (c->length == c->size) {
      /* The ring grows twice as large, up to the capacity. */
      int64_t size = c->size ? c->size * 2 : 4;
      if (size > c->capacity) size = c->capacity;
      void **items = vex_alloc((size_t)size * sizeof *items);
      for (int64_t i = 0; i < c->length; i++) items[i] = c->items[(c->first + i) % c->size];
      if (c->items) vex_free(c->items);
      c->items = items;
      c->size = size;
      c->first = 0;
    }
    c->items[(c->first + c->length) % c->size] = F->value;
  } else c->drop(F->value);
  c->length++;
  F->value = 0;
  if (c->receivers) vex_go_on(c->receivers);
  F->chan = 0;
  F->task = 0;
  vex_chan_release(c);
  F->ok = 1;
  return VEX_DONE;
}
static void vex_send_cancel(vex_Frame *f) {
  vex_F_send *F = (vex_F_send *)f;
  if (F->chan && F->task) vex_chan_hand_over(F->chan, F->task);
  if (F->value) F->chan->drop(F->value);
  if (F->chan) vex_chan_release(F->chan);
  if (F->error.payload && vex_drop(F->error.payload)) vex_free(F->error.payload);
}
/* The limit starts when the send is awaited: its first step runs at once, and reads the
   clock only if it has to wait. */
__attribute__((unused)) static vex_Frame *vex_chan_send(vex_Chan *c, void *value, int64_t within) {
  vex_F_send *F = vex_frame_new(sizeof *F, vex_send_step, vex_send_cancel);
  F->chan = c;
  F->value = value;
  F->limit = within;
  return &F->frame;
}
/* The awaiting frame takes the send's result, and frees its frame: whether it was sent,
   or its TimeoutError. */
__attribute__((unused)) static int vex_chan_sent(vex_Frame *f, VexError *error) {
  vex_F_send *F = (vex_F_send *)f;
  int ok = F->ok;
  *error = F->error;
  vex_free(F);
  return ok;
}
/* channel.receive(within =): the next value's block, or 0 and a TimeoutError once the
   limit is over with nothing received. */
typedef struct { vex_Frame frame; void *result; VexError error; vex_ChanEnd *end; void (*drop)(void *); vex_Task *task; int64_t limit, until; } vex_F_receive;
static int vex_receive_step(vex_Frame *f) {
  vex_F_receive *F = (vex_F_receive *)f;
  vex_Chan *c = F->end->chan;
  int late = vex_running->timed_out;
  vex_running->timed_out = 0;
  if (c->length > 0) {
    F->result = c->items[c->first];
    c->first = (c->first + 1) % c->size;
    c->length--;
    if (c->senders) vex_go_on(c->senders);
  } else if (late) {
    F->result = 0;
    F->error = vex_timeout_error(VEX_NOTHING_RECEIVED, F->limit, ".");
  } else {
    F->task = vex_running;
    if (!F->until) F->until = vex_sleep_until(F->limit);
    return vex_chan_park(c, 1, F->until);
  }
  F->task = 0;
  vex_chan_end_release(F->end);
  F->end = 0;
  return VEX_DONE;
}
static void vex_receive_cancel(vex_Frame *f) {
  vex_F_receive *F = (vex_F_receive *)f;
  if (F->end) {
    if (F->task) vex_chan_hand_over(F->end->chan, F->task);
    vex_chan_end_release(F->end);
  }
  if (F->result) F->drop(F->result);
  if (F->error.payload && vex_drop(F->error.payload)) vex_free(F->error.payload);
}
__attribute__((unused)) static vex_Frame *vex_chan_receive(vex_ChanEnd *e, void (*drop)(void *), int64_t within) {
  vex_F_receive *F = vex_frame_new(sizeof *F, vex_receive_step, vex_receive_cancel);
  F->end = e;
  F->drop = drop;
  F->limit = within;
  return &F->frame;
}
/* The awaiting frame takes the value's block, or 0 and the TimeoutError, and frees the
   receive's frame. */
__attribute__((unused)) static void *vex_chan_received(vex_Frame *f, VexError *error) {
  vex_F_receive *F = (vex_F_receive *)f;
  void *b = F->result;
  *error = F->error;
  vex_free(F);
  return b;
}
