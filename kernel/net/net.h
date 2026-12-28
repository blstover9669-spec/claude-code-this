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
void   tcp_close(tcp_t *t);

/* HTTP; follows redirects, understands chunked and gzip */
typedef struct {
    char url[1024], type[80], file[100], err[120]; int status; u8 *body; u32 len;
    volatile u32 got, total; volatile bool cancel; const char *post; u32 max; char stage[60]; str_t *cookies;
} http_t;
int  http_get(http_t *h);                                 /* 0 on success; h->url becomes the final address */
void http_free(http_t *h);

typedef struct { char url[1024], dir[80], name[100], status[120]; volatile u32 got, total; volatile bool done; int rc; http_t h; volatile bool gone; } dl_t;
dl_t *dl_start(const char *url, const char *dir);
void  dl_cancel(dl_t *d);                                 /* also releases it */
