/* TCP/IP over an Ethernet adapter, plus HTTP(S) and file downloads. */
#pragma once
#include "../drv/drv.h"

void net_start(void);                                     /* once; brings up the adapter and DHCP in the background */
int  net_status(void);
const char *net_text(void);
typedef struct { u8 mac[6]; u32 ip, mask, gw, dns; char driver[24]; u32 rx, tx; } netinfo_t;
void net_info(netinfo_t *o);

/* blocking TCP client; all return <0 on error */
typedef struct tcp tcp_t;
u32    dns_lookup(const char *host, u32 timeout_ms);      /* 0 = not found; network byte order */
tcp_t *tcp_connect(u32 ip, u16 port, u32 timeout_ms, volatile bool *cancel);
int    tcp_send(tcp_t *t, const void *data, int len);
int    tcp_recv(tcp_t *t, void *buf, int max, u32 timeout_ms);  /* 0 = closed by the other side */
void   tcp_close(tcp_t *t); void tcp_shut(tcp_t *t);          /* shut: no more sending */
int    tcp_avail(tcp_t *t); bool tcp_ended(tcp_t *t);
typedef struct udps udps_t; udps_t *udp_open(u16 port); int udp_port(udps_t *s); void udp_close(udps_t *s); int udp_to(udps_t *s, u32 ip, u16 port, const void *d, int n); int udp_from(udps_t *s, void *b, int max, u32 *ip, u16 *port, u32 ms);

/* secure connection over a TCP one (which stays the caller's) */
typedef struct tls tls_t;
tls_t *tls_open(tcp_t *t, const char *host, u32 timeout_ms, char *err, int cap); int tls_send(tls_t *s, const void *d, int n); int tls_recv(tls_t *s, void *b, int max); void tls_close(tls_t *s); void tls_forget(void);

#define HTTP_AGENT "Mozilla/5.0 (Linux; Android 6.0.1; SansasOS) SansasOS/" OS_VERSION
enum { URL_MAX = 4096 };
void url_join(const char *base, const char *rel, char *out, int cap);
/* cookies (cookie.c) */
void cookies_set(str_t *jar, const char *url, const char *line, bool script); void cookies_get(const str_t *jar, const char *url, bool script, str_t *o); void cookies_load(str_t *jar); void cookies_save(const str_t *jar);
bool same_site(const char *url1, const char *url2);
/* HTTP; follows redirects, understands chunked and gzip */
typedef struct {
    char url[URL_MAX], type[80], file[100], err[200]; int status; u8 *body; u32 len;
    volatile u32 got, total; volatile bool cancel; const char *post; int post_len; u32 max; char stage[60]; str_t *cookies;
    const char *method, *headers; bool keep_headers, no_redirect; str_t reply; char reason[60];      /* headers: complete lines to add; reply: the answer's headers */
} http_t;
int   unbrotli(const u8 *in, u32 n, u8 **out, u32 max);
int  http_get(http_t *h);                                 /* 0 on success; h->url becomes the final address */
void http_free(http_t *h);

typedef struct { char url[1024], dir[80], name[100], status[120]; volatile u32 got, total; volatile bool done; int rc; http_t h; volatile bool gone; } dl_t;
dl_t *dl_start(const char *url, const char *dir);
void  dl_cancel(dl_t *d);                                 /* also releases it */
