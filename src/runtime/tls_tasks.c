/* TLS in compiled programs: the values of the type Tls, which say what certificates are
   trusted, and a task that waits while its connection is secured.
   Needs: tls.c, the event loop, clock.c, concat.c, memory.c. */
#include "tls.c"


/* What a Tls trusts: some certificates, or those of the computer when it holds none. Any
   number of connections share it. */
struct vex_TlsTrust { SSL_CTX *given; };
static vex_Tls vex_Tls_trusts(SSL_CTX *given) {
  struct vex_TlsTrust *trust = vex_alloc(sizeof *trust);
  trust->given = given;
  return (vex_Tls){ trust };
}
static vex_Tls vex_Tls_system(void) { return vex_Tls_trusts(0); }
static Result_Tls_Error vex_Tls_trusting(const char *certificates) {
  SSL_CTX *given = vex_tls_trusting(certificates);
  if (given) return (Result_Tls_Error){ 1, vex_Tls_trusts(given), vex_error_of(0) };
  return (Result_Tls_Error){ 0, { 0 }, { VEX_KIND_InvalidCertificateError, 0, (void *)vex_concat(1, vex_tls_why) } };
}
/* Nothing uses it any more, but the connections it secured: each one keeps what it needs. */
static void vex_tls_trust_end(struct vex_TlsTrust *trust) {
  SSL_CTX_free(trust->given);
  vex_free(trust);
}

/* A connection that is not secured: why, as an error of TlsError. */
static VexError vex_tls_error(int what) {
  int kind = what == VEX_TLS_UNTRUSTED ? VEX_KIND_CertificateError : what == VEX_TLS_UNSPOKEN ? VEX_KIND_TlsProtocolError : VEX_KIND_ConnectionLostError;
  return (VexError){ kind, 0, (void *)vex_concat(1, vex_tls_why) };
}
/* Starts TLS on the connection fd to host: whether it did, with it in *link, or why not in
   *error. */
static int vex_tls_secure(SSL **link, vex_Tls tls, int fd, const char *host, VexError *error) {
  int what = vex_tls_start(link, tls.trust->given ? tls.trust->given : vex_tls_computer(), fd, host);
  if (what != VEX_TLS_DONE) *error = vex_tls_error(what);
  return what == VEX_TLS_DONE;
}
/* What a task gives back while its connection waits for what a step of TLS said. */
static int vex_tls_wait(int fd, int what, int64_t until) { return vex_wait_fd_until(fd, what == VEX_TLS_TO_READ ? POLLIN : POLLOUT, until); }
/* Goes on securing it: VEX_WAIT, or VEX_DONE, with nothing in *error once the connection is
   safe, or why it is not. limit is what until was made from, for the message. */
static int vex_tls_secure_step(SSL *link, int fd, int64_t limit, int64_t until, VexError *error) {
  int late = vex_took_too_long(), what = vex_tls_shake(link);
  *error = vex_error_of(0);
  if (what == VEX_TLS_TO_READ || what == VEX_TLS_TO_WRITE) {
    if (!late) return vex_tls_wait(fd, what, until);
    *error = vex_timeout_error("TLS was not ready within", limit, ".");
  } else if (what != VEX_TLS_DONE) *error = vex_tls_error(what);
  return VEX_DONE;
}
