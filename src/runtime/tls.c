/* TLS, with OpenSSL, in programs that use it: which certificates are trusted, then securing a
   connection that is open already, reading from it and writing to it. Nothing here waits, nor
   knows the values of Vex: a step that cannot go on says what to wait for. So vexc --run uses
   this file too, through src/tls.c, and both do the same; what is only for compiled programs
   is in tls_tasks.c.
   Needs: system.h, and OpenSSL 3. */
#ifndef VEX_TLS_ALONE
#include "sqlite_tasks.c"
#endif

#include <openssl/err.h>
#include <openssl/pem.h>
#include <openssl/ssl.h>
#include <openssl/x509v3.h>

/* What a step gives: it is done, it waits until the connection can be read or written, the
   other side ended the connection as TLS asks, or it failed: the connection is lost, the
   certificate is not trusted, or the other side does not speak TLS as it should.
   vex_tls_why then says why: it is read at once, before another step. */
enum { VEX_TLS_DONE, VEX_TLS_TO_READ, VEX_TLS_TO_WRITE, VEX_TLS_ENDED, VEX_TLS_LOST, VEX_TLS_UNTRUSTED, VEX_TLS_UNSPOKEN };
static char vex_tls_why[512];
__attribute__((format(printf, 2, 3))) static int vex_tls_failed(int what, const char *format, ...) {
  va_list ap;
  va_start(ap, format);
  vsnprintf(vex_tls_why, sizeof vex_tls_why, format, ap);
  va_end(ap);
  return what;
}
/* What OpenSSL says of its first error. */
static const char *vex_tls_reason(void) {
  const char *reason = ERR_reason_error_string(ERR_peek_error());
  return reason ? reason : "no reason given";
}

/* What every connection follows: the certificate of the server is always checked, and
   nothing older than TLS 1.2 is spoken. The file openssl.cnf of a computer can ask for less,
   so what it may loosen is set here again, like a connection that is cut and would pass for
   one that ended. Buffers are given back while nothing comes, 34 KB for each connection. */
static SSL_CTX *vex_tls_context(void) {
  ERR_clear_error();
  SSL_CTX *c = SSL_CTX_new(TLS_client_method());
  if (!c) return 0;
  SSL_CTX_set_verify(c, SSL_VERIFY_PEER, 0);
  SSL_CTX_clear_options(c, SSL_OP_IGNORE_UNEXPECTED_EOF | SSL_OP_ALLOW_UNSAFE_LEGACY_RENEGOTIATION | SSL_OP_LEGACY_SERVER_CONNECT);
  SSL_CTX_set_options(c, SSL_OP_NO_COMPRESSION | SSL_OP_NO_RENEGOTIATION);
  SSL_CTX_set_mode(c, SSL_MODE_ENABLE_PARTIAL_WRITE | SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER | SSL_MODE_RELEASE_BUFFERS);
  SSL_CTX_set_session_cache_mode(c, SSL_SESS_CACHE_OFF);
  if (SSL_CTX_set_min_proto_version(c, TLS1_2_VERSION)) return c;
  SSL_CTX_free(c);
  return 0;
}
/* The certificates that the computer trusts, where OpenSSL finds them: read once, at the
   first connection, for the whole program. 0 when OpenSSL does not start. */
static SSL_CTX *vex_tls_computer(void) {
  static SSL_CTX *made = 0;
  if (!made && (made = vex_tls_context()) && !SSL_CTX_set_default_verify_paths(made)) {
    SSL_CTX_free(made);
    made = 0;
  }
  return made;
}
/* Whether the computer has none at all, like many small containers. */
static int vex_tls_none_on_computer(void) {
  const char *file = getenv(X509_get_default_cert_file_env()), *folders = getenv(X509_get_default_cert_dir_env());
  if (access(file ? file : X509_get_default_cert_file(), R_OK) == 0) return 0;
  if (!folders) folders = X509_get_default_cert_dir();
  while (*folders) {
    char folder[4096];
    size_t length = strcspn(folders, ":");
    snprintf(folder, sizeof folder, "%.*s", (int)length, folders);
    DIR *d = opendir(folder);
    struct dirent *e;
    int found = 0;
    while (d && !found && (e = readdir(d))) found = e->d_name[0] != '.';
    if (d) closedir(d);
    if (found) return 0;
    folders += length + (folders[length] == ':');
  }
  return 1;
}

/* The next block of a text in the PEM form, added to those trusted: 1, 0 after the last one,
   or -1 when it is no certificate. */
static int vex_tls_trust_next(X509_STORE *store, BIO *from, int number) {
  char *name = 0, *head = 0;
  unsigned char *data = 0;
  long size = 0;
  ERR_clear_error();
  if (!PEM_read_bio(from, &name, &head, &data, &size)) {
    unsigned long e = ERR_peek_last_error();
    if (ERR_GET_LIB(e) == ERR_LIB_PEM && ERR_GET_REASON(e) == PEM_R_NO_START_LINE) return 0;
    vex_tls_failed(0, "The certificate number %d is cut or damaged.", number);
    return -1;
  }
  const unsigned char *at = data;
  X509 *x = 0;
  int good = 0;
  /* A private key is often in the same file, and must not go around in a program. */
  if (strcmp(name, "CERTIFICATE") != 0) vex_tls_failed(0, "Only certificates go there, and the text also has a block named %.100s.", name);
  else if (!(x = d2i_X509(0, &at, size)) || at != data + size || !X509_STORE_add_cert(store, x)) vex_tls_failed(0, "The certificate number %d is cut or damaged.", number);
  else good = 1;
  X509_free(x);
  OPENSSL_free(name);
  OPENSSL_free(head);
  OPENSSL_free(data);
  return good ? 1 : -1;
}
/* The certificates of a text in the PEM form, and only these: 0 when it does not hold any, or
   holds something else, with why in vex_tls_why. Each one is trusted for itself, whoever
   signed it: a server's own certificate is enough to reach this server. What is written
   between them is left out, as the form says, but a block whose first line is not read as
   one is not: OpenSSL would leave it out too, without a word. */
static SSL_CTX *vex_tls_trusting(const char *text) {
  size_t length = strlen(text);
  SSL_CTX *c = vex_tls_context();
  BIO *from = c && length <= INT32_MAX ? BIO_new_mem_buf(text, (int)length) : 0;
  int count = 0, blocks = 0, next = -1;
  if (!from) vex_tls_failed(0, "OpenSSL could not read the certificates: %s.", length > INT32_MAX ? "the text is too long" : vex_tls_reason());
  else {
    X509_VERIFY_PARAM_set_flags(SSL_CTX_get0_param(c), X509_V_FLAG_PARTIAL_CHAIN);
    while ((next = vex_tls_trust_next(SSL_CTX_get_cert_store(c), from, count + 1)) > 0) count++;
  }
  for (const char *p = text; (p = strstr(p, "-----BEGIN")); p++) blocks++;
  if (next == 0 && !blocks) next = vex_tls_failed(-1, "There is no certificate in the text: one starts with -----BEGIN CERTIFICATE-----.");
  else if (next == 0 && count != blocks) next = vex_tls_failed(-1, "A certificate starts with -----BEGIN CERTIFICATE-----, alone on its line, and one of the text does not.");
  BIO_free(from);
  ERR_clear_error();
  if (next == 0) return c;
  SSL_CTX_free(c);
  return 0;
}

/* What came in plain text, when TLS starts: see vex_tls_start. */
#define VEX_TLS_EARLY "Something came from the server before TLS started, so it cannot be trusted."
/* Prepares TLS on the connection fd, already open, to a host whose name, or address in
   numbers, its certificate must have: VEX_TLS_DONE, with it in *link, or why not. What came
   before is refused: someone in the middle could have written it, to have it read later as if
   it were safe. Who reads fd with a buffer of its own checks that it is empty too. The common
   name of a certificate is not looked at, like in browsers: only its list of hosts counts. */
static int vex_tls_start(SSL **link, SSL_CTX *trusted, int fd, const char *host) {
  char name[256], early;
  size_t length = strlen(host);
  *link = 0;
  if (length > 1 && host[length - 1] == '.') length--;
  /* OpenSSL checks no name at all when it is given an empty one. */
  if (length == 0 || length >= sizeof name) return vex_tls_failed(VEX_TLS_UNTRUSTED, "No certificate can be for this host: its name is %s.", length ? "too long" : "empty");
  memcpy(name, host, length);
  name[length] = 0;
  ssize_t n = recv(fd, &early, 1, MSG_PEEK | MSG_DONTWAIT);
  if (n > 0) return vex_tls_failed(VEX_TLS_UNSPOKEN, VEX_TLS_EARLY);
  if (n == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)) return vex_tls_failed(VEX_TLS_LOST, "The connection ended before TLS was ready.");
  ERR_clear_error();
  SSL *s = trusted ? SSL_new(trusted) : 0;
  int good = s && SSL_set_fd(s, fd);
  if (good) {
    X509_VERIFY_PARAM *check = SSL_get0_param(s);
    X509_VERIFY_PARAM_set_hostflags(check, X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS | X509_CHECK_FLAG_NEVER_CHECK_SUBJECT);
    /* An address is not sent to the server, which only expects names there. */
    if (!X509_VERIFY_PARAM_set1_ip_asc(check, name)) good = X509_VERIFY_PARAM_set1_host(check, name, 0) && SSL_set_tlsext_host_name(s, name);
  }
  if (!good) {
    vex_tls_failed(0, "OpenSSL did not start: %s.", vex_tls_reason());
    SSL_free(s);
    return VEX_TLS_UNSPOKEN;
  }
  *link = s;
  return VEX_TLS_DONE;
}
/* What to wait for, or why the connection s gives nothing more: nothing is sent on one that
   failed, not even that it ends. */
static int vex_tls_met(SSL *s, int gave) {
  switch (SSL_get_error(s, gave)) {
  case SSL_ERROR_WANT_READ: return VEX_TLS_TO_READ;
  case SSL_ERROR_WANT_WRITE: return VEX_TLS_TO_WRITE;
  case SSL_ERROR_ZERO_RETURN: return VEX_TLS_ENDED;
  default: break;
  }
  SSL_set_shutdown(s, SSL_SENT_SHUTDOWN | SSL_RECEIVED_SHUTDOWN);
  unsigned long e = ERR_peek_error();
  if (!e || ERR_SYSTEM_ERROR(e) || ERR_GET_REASON(e) == SSL_R_UNEXPECTED_EOF_WHILE_READING)
    return vex_tls_failed(VEX_TLS_LOST, "The connection was lost: it was cut without a word.");
  return vex_tls_failed(VEX_TLS_LOST, "The connection was lost: %s.", vex_tls_reason());
}
/* Why the certificate of the server is refused. */
static int vex_tls_untrusted(SSL *s) {
  X509_VERIFY_PARAM *check = SSL_get0_param(s);
  char *address = X509_VERIFY_PARAM_get1_ip_asc(check);
  const char *host = address ? address : X509_VERIFY_PARAM_get0_host(check, 0);
  long why = SSL_get_verify_result(s);
  switch (why) {
  case X509_V_ERR_CERT_HAS_EXPIRED: vex_tls_failed(0, "The certificate of %s is out of date.", host); break;
  case X509_V_ERR_CERT_NOT_YET_VALID: vex_tls_failed(0, "The certificate of %s is not valid yet: it starts later.", host); break;
  case X509_V_ERR_HOSTNAME_MISMATCH:
  case X509_V_ERR_IP_ADDRESS_MISMATCH: {
    STACK_OF(X509) *chain = SSL_get0_verified_chain(s);
    if (chain && sk_X509_num(chain) > 0 && X509_get_ext_by_NID(sk_X509_value(chain, 0), NID_subject_alt_name, -1) < 0)
      vex_tls_failed(0, "The certificate of %s does not say which hosts it is for: its list of names, subjectAltName, is missing.", host);
    else vex_tls_failed(0, "The certificate is for another host than %s.", host);
    break;
  }
  case X509_V_ERR_DEPTH_ZERO_SELF_SIGNED_CERT:
  case X509_V_ERR_SELF_SIGNED_CERT_IN_CHAIN:
  case X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT:
  case X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT_LOCALLY:
  case X509_V_ERR_UNABLE_TO_VERIFY_LEAF_SIGNATURE:
    vex_tls_failed(0, "The certificate of %s is not trusted: none of those trusted signed it.%s", host,
                   SSL_get_SSL_CTX(s) == vex_tls_computer() && vex_tls_none_on_computer() ? " This computer has none: on Linux, the package ca-certificates gives them." : "");
    break;
  default: vex_tls_failed(0, "The certificate of %s is not trusted: %s.", host, X509_verify_cert_error_string(why));
  }
  OPENSSL_free(address);
  return VEX_TLS_UNTRUSTED;
}
/* Goes on securing the connection: once it is done, the server is the one it says it is. */
static int vex_tls_shake(SSL *s) {
  ERR_clear_error();
  int gave = SSL_connect(s);
  if (gave == 1) return VEX_TLS_DONE;
  unsigned long e = ERR_peek_error();
  int what = vex_tls_met(s, gave), reason = ERR_GET_LIB(e) == ERR_LIB_SSL ? ERR_GET_REASON(e) : 0;
  if (what == VEX_TLS_TO_READ || what == VEX_TLS_TO_WRITE) return what;
  switch (reason) {
  case SSL_R_CERTIFICATE_VERIFY_FAILED: return vex_tls_untrusted(s);
  case SSL_R_UNSUPPORTED_PROTOCOL:
  case SSL_R_VERSION_TOO_LOW:
  case SSL_R_TLSV1_ALERT_PROTOCOL_VERSION:
    return vex_tls_failed(VEX_TLS_UNSPOKEN, "The server only speaks a version of TLS that is not safe: 1.2 or 1.3 is needed.");
  case SSL_R_WRONG_VERSION_NUMBER: return vex_tls_failed(VEX_TLS_UNSPOKEN, "The server does not speak TLS on this connection.");
  case SSL_R_UNEXPECTED_EOF_WHILE_READING: break;
  default:
    if (e && !ERR_SYSTEM_ERROR(e)) return vex_tls_failed(VEX_TLS_UNSPOKEN, "The server and OpenSSL do not agree: %s.", vex_tls_reason());
  }
  return vex_tls_failed(VEX_TLS_LOST, "The connection ended before TLS was ready.");
}

/* Reads what came: how many bytes, or 0 with why in *what. Bytes may be there already while fd
   has none to read, so it is always called before waiting. The end that the server says is
   VEX_TLS_ENDED, and a connection that is only cut is VEX_TLS_LOST. */
static size_t vex_tls_read(SSL *s, void *into, size_t room, int *what) {
  size_t n = 0;
  ERR_clear_error();
  int gave = SSL_read_ex(s, into, room, &n);
  *what = gave ? VEX_TLS_DONE : vex_tls_met(s, gave);
  return gave ? n : 0;
}
/* Sends some of what is given: how many bytes, or 0 with why in *what. After a wait, the same
   bytes are given again, wherever they are by then, with more after them or not. */
static size_t vex_tls_write(SSL *s, const void *from, size_t length, int *what) {
  size_t n = 0;
  *what = VEX_TLS_DONE;
  if (length == 0) return 0;
  ERR_clear_error();
  int gave = SSL_write_ex(s, from, length, &n);
  if (!gave) *what = vex_tls_met(s, gave);
  return gave ? n : 0;
}
/* Says to the other side that nothing more is sent: what it sends is still read. */
static void vex_tls_shut(SSL *s) {
  ERR_clear_error();
  SSL_shutdown(s);
  ERR_clear_error();
}
/* Says to the other side that the connection ends, if it can be sent at once, and frees what
   TLS holds: closing fd is left to who opened it. */
static void vex_tls_end(SSL *s) {
  if (!s) return;
  ERR_clear_error();
  if (!SSL_in_init(s)) SSL_shutdown(s);
  SSL_free(s);
  ERR_clear_error();
}
