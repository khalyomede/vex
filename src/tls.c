/* TLS for vexc --run: src/runtime/tls.c, the file that compiled programs hold too, called from
   OCaml, so that both do the same. src/build.ml puts it in vexc. The playground has no
   network, so it has nothing instead. See TLS, for vexc --run, in src/vexc.ml. */
#include <dirent.h>
#include <errno.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/socket.h>
#include <caml/alloc.h>
#include <caml/custom.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>
#define VEX_TLS_ALONE
#include "runtime/tls.c"

/* The certificates trusted, and a connection: blocks holding a pointer, 0 for the certificates
   of the computer, and for a connection that ended. OCaml is told that each one holds about
   40 KB, so it frees those no longer used soon enough. */
#define TRUST(v) (*(SSL_CTX **)Data_custom_val(v))
#define LINK(v) (*(SSL **)Data_custom_val(v))
static void trust_free(value v) { SSL_CTX_free(TRUST(v)); }
static void link_free(value v) { SSL_free(LINK(v)); }
static struct custom_operations trust_kind = {
  "vexc.tls.trust", trust_free, custom_compare_default, custom_hash_default,
  custom_serialize_default, custom_deserialize_default, custom_compare_ext_default, custom_fixed_length_default
};
static struct custom_operations link_kind = {
  "vexc.tls.link", link_free, custom_compare_default, custom_hash_default,
  custom_serialize_default, custom_deserialize_default, custom_compare_ext_default, custom_fixed_length_default
};

/* unit -> trust: those of the computer. */
value vexc_tls_system(value unit) {
  (void)unit;
  value v = caml_alloc_custom(&trust_kind, sizeof(SSL_CTX *), 0, 1);
  TRUST(v) = 0;
  return v;
}
/* string -> trust option: None when the text is not one of certificates, see vexc_tls_why. */
value vexc_tls_trusting(value certificates) {
  SSL_CTX *given = vex_tls_trusting(String_val(certificates));
  if (!given) return Val_none;
  value v = caml_alloc_custom_mem(&trust_kind, sizeof(SSL_CTX *), 40000);
  TRUST(v) = given;
  return caml_alloc_some(v);
}
/* unit -> string: why the last call failed. */
value vexc_tls_why(value unit) {
  (void)unit;
  return caml_copy_string(vex_tls_why);
}
/* trust -> descriptor -> host -> link. What each call gives is a number of the enum of
   tls.c; here it is left in vexc_tls_said, and the link is only good when it is done. */
static int said = VEX_TLS_DONE;
value vexc_tls_start(value trust, value fd, value host) {
  CAMLparam3(trust, fd, host);
  CAMLlocal1(link);
  link = caml_alloc_custom_mem(&link_kind, sizeof(SSL *), 40000);
  LINK(link) = 0;
  SSL *made;
  said = vex_tls_start(&made, TRUST(trust) ? TRUST(trust) : vex_tls_computer(), Int_val(fd), String_val(host));
  LINK(link) = made;
  CAMLreturn(link);
}
value vexc_tls_said(value unit) {
  (void)unit;
  return Val_int(said);
}
/* link -> int. */
value vexc_tls_shake(value link) { return Val_int(vex_tls_shake(LINK(link))); }
/* link -> bytes -> place -> length -> how many: 0 when none, with why in vexc_tls_said. */
value vexc_tls_read(value link, value into, value at, value room) {
  return Val_long(vex_tls_read(LINK(link), Bytes_val(into) + Long_val(at), Long_val(room), &said));
}
value vexc_tls_write(value link, value from, value at, value length) {
  return Val_long(vex_tls_write(LINK(link), String_val(from) + Long_val(at), Long_val(length), &said));
}
/* link -> unit: nothing more is sent. */
value vexc_tls_shut(value link) {
  vex_tls_shut(LINK(link));
  return Val_unit;
}
/* link -> unit: once, before its descriptor is closed. */
value vexc_tls_end(value link) {
  vex_tls_end(LINK(link));
  LINK(link) = 0;
  return Val_unit;
}
