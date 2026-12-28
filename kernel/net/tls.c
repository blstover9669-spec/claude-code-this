/* Secure connections: BearSSL (third_party/bearssl) with Mozilla's trusted authorities. */
#include "net.h"
#include "../fs/fs.h"
#include "bearssl.h"
struct tls { tcp_t *t; br_ssl_client_context sc; br_x509_minimal_context xc; br_sslio_context io; u32 tmo; char host[128]; u8 buf[BR_SSL_BUFSIZE_BIDI]; };
static br_x509_trust_anchor *ta; static int nta; static mutex_t tl; static bool loaded;
static void add_dn(void *c, const void *b, size_t n) { str_putn(c, b, (int)n); }
static void *dup(const void *p, size_t n) { void *q = kmalloc(n); if (q) memcpy(q, p, n); return q; }
static bool add_cert(const u8 *d, u32 n) {
    static br_x509_decoder_context dc; str_t dn = {0}; br_x509_decoder_init(&dc, add_dn, &dn); br_x509_decoder_push(&dc, d, n); br_x509_pkey *k = br_x509_decoder_get_pkey(&dc); if (!k || !br_x509_decoder_isCA(&dc)) { str_free(&dn); return false; }
    br_x509_trust_anchor *q = krealloc(ta, (nta + 1) * sizeof *ta); if (!q) { str_free(&dn); return false; } ta = q; q += nta++; memset(q, 0, sizeof *q); q->dn.data = (u8 *)dn.s; q->dn.len = (size_t)dn.len; q->flags = BR_X509_TA_CA; q->pkey.key_type = k->key_type;
    if (k->key_type == BR_KEYTYPE_RSA) { q->pkey.key.rsa.n = dup(k->key.rsa.n, k->key.rsa.nlen); q->pkey.key.rsa.nlen = k->key.rsa.nlen; q->pkey.key.rsa.e = dup(k->key.rsa.e, k->key.rsa.elen); q->pkey.key.rsa.elen = k->key.rsa.elen; } else { q->pkey.key.ec.curve = k->key.ec.curve; q->pkey.key.ec.q = dup(k->key.ec.q, k->key.ec.qlen); q->pkey.key.ec.qlen = k->key.ec.qlen; } return true;
}
static void roots(void) {
    mutex_lock(&tl); if (!loaded) { loaded = true; u8 *d; u32 n; if (!vfs_read("/system/certs/roots.der", (void **)&d, &n)) { for (u32 o = 0; o + 4 < n;) { u32 l = *(u32 *)(d + o); if (o + 4 + l > n) break; add_cert(d + o + 4, l); o += 4 + l; } kfree(d); } dirent_t *l; int k = vfs_list("/data/certs", &l); for (int i = 0; i < k; i++) { char p[200]; snprintf(p, sizeof p, "/data/certs/%s", l[i].name); if (!vfs_read(p, (void **)&d, &n)) { bool ok = add_cert(d, n); kprintf("net: own certificate %s %s\n", l[i].name, ok ? "added" : "not usable"); kfree(d); } } if (k >= 0) kfree(l); kprintf("net: %d trusted authorities\n", nta); } mutex_unlock(&tl);
}
void tls_forget(void) { mutex_lock(&tl); for (int i = 0; i < nta; i++) { kfree(ta[i].dn.data); if (ta[i].pkey.key_type == BR_KEYTYPE_RSA) { kfree(ta[i].pkey.key.rsa.n); kfree(ta[i].pkey.key.rsa.e); } else kfree(ta[i].pkey.key.ec.q); } kfree(ta); ta = NULL; nta = 0; loaded = false; mutex_unlock(&tl); }      /* read the lists again next time */
static int s_read(void *c, unsigned char *b, size_t n) { struct tls *s = c; int r = tcp_recv(s->t, b, (int)n, s->tmo); return r > 0 ? r : -1; } static int s_write(void *c, const unsigned char *b, size_t n) { struct tls *s = c; return tcp_send(s->t, b, (int)n) < 0 ? -1 : (int)n; }
static const char *why(int e) { switch (e) { case BR_ERR_X509_EXPIRED: return "The site's certificate has expired, or this phone's clock is wrong."; case BR_ERR_X509_BAD_SERVER_NAME: return "The certificate belongs to a different site."; case BR_ERR_X509_NOT_TRUSTED: return "The site's certificate is not signed by a trusted authority."; case BR_ERR_IO: return "The connection was cut."; case BR_ERR_UNSUPPORTED_VERSION: return "The site needs a newer security protocol than TLS 1.2."; } return NULL; }
/* recent sessions, so that further connections to the same site start faster */
static struct { char host[128]; br_ssl_session_parameters p; } sess[8]; static int sess_i;
tls_t *tls_open(tcp_t *t, const char *host, u32 tmo, char *err, int cap) {
    roots(); struct tls *s = kzalloc(sizeof *s); if (!s) return NULL; s->t = t; s->tmo = tmo; strlcpy(s->host, host, sizeof s->host); br_ssl_client_init_full(&s->sc, &s->xc, ta, (size_t)nta); br_ssl_engine_set_buffer(&s->sc.eng, s->buf, sizeof s->buf, 1); u8 seed[48]; rand_bytes(seed, sizeof seed); br_ssl_engine_inject_entropy(&s->sc.eng, seed, sizeof seed);
    u32 now = time_unix(); br_x509_minimal_set_time(&s->xc, 719528 + now / 86400, now % 86400); static const char *const alpn[] = { "http/1.1" }; br_ssl_engine_set_protocol_names(&s->sc.eng, (const char **)alpn, 1); bool re = false; mutex_lock(&tl); for (int i = 0; i < 8; i++) if (!strcmp(sess[i].host, host)) { br_ssl_engine_set_session_parameters(&s->sc.eng, &sess[i].p); re = true; break; } mutex_unlock(&tl);
    if (!br_ssl_client_reset(&s->sc, host, re)) { kfree(s); strlcpy(err, "Could not start a secure connection.", cap); return NULL; } br_sslio_init(&s->io, &s->sc.eng, s_read, s, s_write, s); if (br_sslio_flush(&s->io) < 0) { int e = br_ssl_engine_last_error(&s->sc.eng); const char *w = why(e); if (w) strlcpy(err, w, cap); else snprintf(err, cap, "Secure connection failed (code %d).", e); kprintf("net: tls %s: error %d\n", host, e); kfree(s); return NULL; }
    if (!re) { mutex_lock(&tl); strlcpy(sess[sess_i].host, host, 128); br_ssl_engine_get_session_parameters(&s->sc.eng, &sess[sess_i].p); sess_i = (sess_i + 1) & 7; mutex_unlock(&tl); } return s;
}
int tls_send(tls_t *s, const void *d, int n) { return br_sslio_write_all(&s->io, d, (size_t)n) < 0 || br_sslio_flush(&s->io) < 0 ? -1 : n; }
int tls_recv(tls_t *s, void *b, int max) { int r = br_sslio_read(&s->io, b, (size_t)max); if (r > 0) return r; int e = br_ssl_engine_last_error(&s->sc.eng); return e == BR_ERR_OK || (e == BR_ERR_IO && tcp_ended(s->t)) ? 0 : -1; }      /* many servers just close: treat as the end */
void tls_close(tls_t *s) { kfree(s); }
