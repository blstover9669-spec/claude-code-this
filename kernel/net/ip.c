/* Ethernet, ARP, IPv4, ICMP echo, UDP with DHCP and DNS, and a TCP client. */
#include "net.h"
#include "nic.h"

static nic_t *N0; static mutex_t L; static volatile int st;                               /* 0 no adapter, 1 not connected, 2 connected */
static u32 my_ip, my_mask, my_gw, my_dns, lease, lease_at; static u16 ipid = 1;
static u16 h16(u16 v) { return __builtin_bswap16(v); } static u32 h32(u32 v) { return __builtin_bswap32(v); }
typedef struct { u8 dst[6], src[6]; u16 type; } PACKED eth_t; typedef struct { u8 vhl, tos; u16 len, id, frag; u8 ttl, proto; u16 sum; u32 src, dst; } PACKED ip_t; typedef struct { u16 sp, dp, len, sum; } PACKED udp_t; typedef struct { u16 sp, dp; u32 seq, ack; u8 off, fl; u16 win, sum, urg; } PACKED tcph_t;
static u32 sum16(const void *p, u32 n, u32 s) { const u8 *b = p; while (n > 1) { s += b[0] | b[1] << 8; b += 2; n -= 2; } if (n) s += b[0]; return s; } static u16 fold(u32 s) { while (s >> 16) s = (s & 0xFFFF) + (s >> 16); return (u16)~s; }

/* ---- ARP ---- */
typedef struct { u32 ip; u8 mac[6]; bool ok; u32 at; u8 *q; int qn; } arp_t; static arp_t arp[24];
static void eth_out(const u8 *mac, u16 type, u8 *f, int len) { eth_t *e = (eth_t *)f; memcpy(e->dst, mac, 6); memcpy(e->src, N0->mac, 6); e->type = h16(type); N0->send(N0, f, len + 14); }
static void arp_send(int op, u32 ip, const u8 *mac) { u8 f[60] = {0}, *a = f + 14; static const u8 bc[6] = { 255, 255, 255, 255, 255, 255 }; a[1] = 1; a[2] = 8; a[4] = 6; a[5] = 4; a[7] = (u8)op; memcpy(a + 8, N0->mac, 6); memcpy(a + 14, &my_ip, 4); if (mac) memcpy(a + 18, mac, 6); memcpy(a + 24, &ip, 4); eth_out(mac ? mac : bc, 0x0806, f, 28); }
static arp_t *arp_get(u32 ip, bool make) { arp_t *o = &arp[0]; for (int i = 0; i < ARRAY_LEN(arp); i++) { if (arp[i].ip == ip) return &arp[i]; if (arp[i].at < o->at || !arp[i].ip) o = &arp[i]; } if (!make) return NULL; kfree(o->q); memset(o, 0, sizeof *o); o->ip = ip; o->at = now_ms(); return o; }
static void arp_in(const u8 *a) { u32 sip, tip; memcpy(&sip, a + 14, 4); memcpy(&tip, a + 24, 4); if (sip) { arp_t *e = arp_get(sip, tip == my_ip); if (e) { memcpy(e->mac, a + 8, 6); e->ok = true; e->at = now_ms(); if (e->q) { u8 *q = e->q; e->q = NULL; eth_out(e->mac, 0x0800, q, e->qn); kfree(q); } } } if (a[7] == 1 && tip == my_ip && my_ip) arp_send(2, sip, a + 8); }

/* ---- IP ---- */
static void ip_send(u32 dst, int proto, u8 *f, int len) {                                 /* f: 34 bytes of room, then the payload */
    ip_t *h = (ip_t *)(f + 14); memset(h, 0, 20); h->vhl = 0x45; h->len = h16((u16)(len + 20)); h->id = h16(ipid++); h->frag = h16(0x4000); h->ttl = 64; h->proto = (u8)proto; h->src = my_ip; h->dst = dst; h->sum = fold(sum16(h, 20, 0)); static const u8 bc[6] = { 255, 255, 255, 255, 255, 255 }; if (dst == 0xFFFFFFFF) { eth_out(bc, 0x0800, f, len + 20); return; }
    u32 hop = (dst & my_mask) == (my_ip & my_mask) ? dst : my_gw; arp_t *a = arp_get(hop, true); if (a->ok && now_ms() - a->at < 300000) { eth_out(a->mac, 0x0800, f, len + 20); return; } if (!a->ok || now_ms() - a->at > 300000) { kfree(a->q); a->q = kmalloc(len + 34); if (a->q) { memcpy(a->q, f, len + 34); a->qn = len + 20; } a->ok = false; arp_send(1, hop, NULL); }
}
static void udp_send(u32 dst, u16 sp, u16 dp, const void *d, int n) { u8 *f = kzalloc(n + 42); if (!f) return; udp_t *u = (udp_t *)(f + 34); u->sp = h16(sp); u->dp = h16(dp); u->len = h16((u16)(n + 8)); memcpy(f + 42, d, n); ip_send(dst, 17, f, n + 8); kfree(f); }

/* ---- DHCP ---- */
static u32 dh_xid, dh_srv, dh_ip, dh_t, dh_wait = 500; static int dh_state;                   /* 0 looking, 1 asking, 2 have an address */
static void dhcp_send(int type) {
    static u8 b[300]; memset(b, 0, sizeof b); b[0] = 1; b[1] = 1; b[2] = 6; memcpy(b + 4, &dh_xid, 4); b[10] = 0x80; if (dh_state == 2) memcpy(b + 12, &my_ip, 4); memcpy(b + 28, N0->mac, 6); static const u8 mg[4] = { 99, 130, 83, 99 }; memcpy(b + 236, mg, 4); int o = 240; b[o++] = 53; b[o++] = 1; b[o++] = (u8)type;
    if (type == 3) { if (dh_state != 2) { b[o++] = 50; b[o++] = 4; memcpy(b + o, &dh_ip, 4); o += 4; b[o++] = 54; b[o++] = 4; memcpy(b + o, &dh_srv, 4); o += 4; } } b[o++] = 12; b[o++] = 8; memcpy(b + o, "SansasOS", 8); o += 8; b[o++] = 55; b[o++] = 3; b[o++] = 1; b[o++] = 3; b[o++] = 6; b[o++] = 255; u32 keep = my_ip; if (dh_state != 2) my_ip = 0; udp_send(0xFFFFFFFF, 68, 67, b, 300); my_ip = keep; dh_t = now_ms();
}
static void dhcp_in(const u8 *b, int n) {
    if (n < 244 || b[0] != 2 || memcmp(b + 4, &dh_xid, 4)) return; int type = 0; u32 mask = 0, gw = 0, dns = 0, srv = 0, ls = 86400, ip; memcpy(&ip, b + 16, 4); for (int o = 240; o < n && b[o] != 255;) { int c = b[o]; if (!c) { o++; continue; } if (o + 2 + b[o + 1] > n) break; int l = b[o + 1]; const u8 *v = b + o + 2; if (c == 53) type = v[0]; else if (c == 1 && l >= 4) memcpy(&mask, v, 4); else if (c == 3 && l >= 4) memcpy(&gw, v, 4); else if (c == 6 && l >= 4) memcpy(&dns, v, 4); else if (c == 54 && l >= 4) memcpy(&srv, v, 4); else if (c == 51 && l >= 4) { memcpy(&ls, v, 4); ls = h32(ls); } o += 2 + l; }
    if (type == 2 && dh_state == 0) { dh_ip = ip; dh_srv = srv; dh_state = 1; dhcp_send(3); } else if (type == 5 && dh_state >= 1) { bool first = my_ip != ip; my_ip = ip; my_mask = mask ? mask : h32(0xFFFFFF00); my_gw = gw; my_dns = dns ? dns : gw; lease = MIN(ls, 4000000u); lease_at = now_ms(); dh_state = 2; st = 2; const u8 *q = (const u8 *)&my_ip; if (first) { kprintf("net: address %d.%d.%d.%d\n", q[0], q[1], q[2], q[3]); ev_kick(); } } else if (type == 6) { dh_state = 0; my_ip = 0; st = 1; dh_t = now_ms(); }
}

/* ---- DNS ---- */
typedef struct { char name[120]; u32 ip, at, ttl; } dns_t; static dns_t dcache[32]; static u16 dq_id; static volatile u32 dq_ip; static volatile int dq_done; static mutex_t dq_lock; static u32 dq_ttl;
static int skipname(const u8 *b, int o, int n) { while (o < n) { if ((b[o] & 0xC0) == 0xC0) return o + 2; if (!b[o]) return o + 1; o += b[o] + 1; } return n; }
static void dns_in(const u8 *b, int n) { if (n < 12 || (b[0] << 8 | b[1]) != dq_id || !dq_id || !(b[2] & 0x80)) return; int an = b[6] << 8 | b[7], o = 12; for (int q = b[4] << 8 | b[5]; q > 0; q--) o = skipname(b, o, n) + 4; for (int i = 0; i < an && o + 12 <= n; i++) { o = skipname(b, o, n); if (o + 10 > n) break; int ty = b[o] << 8 | b[o + 1], l = b[o + 8] << 8 | b[o + 9]; if (ty == 1 && l == 4 && o + 14 <= n) { u32 v; memcpy(&v, b + o + 10, 4); dq_ip = v; dq_ttl = (u32)b[o + 4] << 24 | b[o + 5] << 16 | b[o + 6] << 8 | b[o + 7]; break; } o += 10 + l; } dq_done = 1; wake((void *)&dq_done); }
u32 dns_lookup(const char *h, u32 ms) {
    u32 v = 0; int dots = 0, k = 0; u32 part = 0; bool num = *h; for (const char *p = h;; p++) { if (*p >= '0' && *p <= '9') { part = part * 10 + (u32)(*p - '0'); if (part > 255) num = false; } else if (*p == '.' || !*p) { v |= part << (8 * k++); part = 0; if (!*p) break; if (++dots > 3) { num = false; break; } } else { num = false; break; } } if (num && dots == 3) return v; if (!stricmp(h, "localhost")) return h32(0x7F000001);
    for (int i = 0; i < 32; i++) if (dcache[i].ip && !stricmp(dcache[i].name, h) && now_ms() - dcache[i].at < dcache[i].ttl) return dcache[i].ip; if (st != 2 || strlen(h) > 110) return 0; u8 q[180] = {0}; int o = 12; q[2] = 1; q[5] = 1; for (const char *p = h; *p;) { const char *e = strchr(p, '.'); int l = e ? (int)(e - p) : (int)strlen(p); if (!l || l > 63) return 0; q[o++] = (u8)l; memcpy(q + o, p, l); o += l; p += l + (e ? 1 : 0); } q[o++] = 0; q[o++] = 0; q[o++] = 1; q[o++] = 0; q[o++] = 1;
    mutex_lock(&dq_lock); u32 r = 0, t0 = now_ms(); for (int tr = 0; tr < 4 && !r && now_ms() - t0 < ms; tr++) { dq_ip = 0; dq_done = 0; dq_id = (u16)(rand32() | 1); q[0] = (u8)(dq_id >> 8); q[1] = (u8)dq_id; mutex_lock(&L); udp_send(my_dns, (u16)(40000 + (rand32() & 8191)), 53, q, o); mutex_unlock(&L); u32 t = now_ms(), w = 700u << tr; while (!dq_done && now_ms() - t < w && now_ms() - t0 < ms) { u32 f = irq_save(); if (!dq_done) wait_on((void *)&dq_done, 50); irq_restore(f); } r = dq_ip; if (dq_done) break; }
    dq_id = 0; if (r) { static int ci; dns_t *c = &dcache[ci++ & 31]; strlcpy(c->name, h, sizeof c->name); c->ip = r; c->at = now_ms(); c->ttl = CLAMP(dq_ttl, 30u, 3600u) * 1000; } mutex_unlock(&dq_lock); return r;
}

/* ---- TCP client ---- */
enum { RBUF = 256 << 10, SBUF = 64 << 10, MSS = 1460 }; enum { SYN = 2, ACK = 16, FIN = 1, RST = 4, PSH = 8 };
typedef struct { u32 a, b; } rng_t;
struct tcp { tcp_t *next; u32 ip; u16 lp, rp; int state; u8 *rb, *sb; u32 rnxt, rget, una, nxt, send_end; u32 pwin, cwnd; int pws; rng_t ooo[16]; int nooo; u32 rto_at, rto; int tries; bool fin_in, fin_out, fin_sent, dead, need_ack; u32 irs, iss, adv, dup; u32 used_at; };      /* state 1 SYN sent, 2 open */
static tcp_t *conns; static u16 nport = 49152;
static void seg(tcp_t *t, int fl, u32 seq, const u8 *d, int n, bool ring) {
    static u8 f[1600]; int hl = fl & SYN ? 28 : 20; memset(f, 0, 34 + hl); tcph_t *h = (tcph_t *)(f + 34); h->sp = h16(t->lp); h->dp = h16(t->rp); h->seq = h32(seq); h->ack = fl & ACK ? h32(t->rnxt) : 0; h->off = (u8)(hl / 4 << 4); h->fl = (u8)fl; u32 room = RBUF - (t->rnxt - t->rget); h->win = h16((u16)(fl & SYN ? MIN(room, 65535u) : MIN(room >> 3, 65535u)));
    if (fl & SYN) { u8 *o = (u8 *)(h + 1); o[0] = 2; o[1] = 4; o[2] = MSS >> 8; o[3] = MSS & 255; o[4] = 1; o[5] = 3; o[6] = 3; o[7] = 3; } if (n) { if (ring) for (int i = 0; i < n;) { u32 at = (seq + i - t->iss - 1) % SBUF; int k = MIN(n - i, (int)(SBUF - at)); memcpy(f + 34 + hl + i, t->sb + at, k); i += k; } else memcpy(f + 34 + hl, d, n); }
    u32 s = sum16(&my_ip, 4, 0); s = sum16(&t->ip, 4, s); s += h16(6) + h16((u16)(hl + n)); h->sum = fold(sum16(h, hl + n, s)); if (fl & ACK) { t->need_ack = false; t->adv = t->rnxt + room; } ip_send(t->ip, 6, f, hl + n);
}
static void pump(tcp_t *t) {                                                              /* send what the window allows */
    if (t->state != 2) return; u32 win = MIN(t->pwin, t->cwnd); while (t->nxt != t->send_end && t->nxt - t->una < win) { int n = (int)MIN(MIN(t->send_end - t->nxt, (u32)MSS), win - (t->nxt - t->una)); if (t->nxt == t->una) { t->rto_at = now_ms() + t->rto; } seg(t, ACK | PSH, t->nxt, NULL, n, true); t->nxt += n; }
    if (t->fin_out && !t->fin_sent && t->nxt == t->send_end) { seg(t, ACK | FIN, t->nxt, NULL, 0, false); t->fin_sent = true; t->nxt++; t->rto_at = now_ms() + t->rto; }
}
static void tcp_in(const ip_t *ip, const u8 *p, int n) {
    const tcph_t *h = (const tcph_t *)p; if (n < 20) return; int hl = h->off >> 4 << 2; if (hl < 20 || hl > n) return; tcp_t *t = conns; while (t && !(t->ip == ip->src && t->rp == h16(h->sp) && t->lp == h16(h->dp))) t = t->next; if (!t || t->dead) return; u32 s = sum16(&ip->src, 8, 0); s += h16(6) + h16((u16)n); if (fold(sum16(p, n, s))) return;
    u32 seq = h32(h->seq), ack = h32(h->ack); const u8 *d = p + hl; int dl = n - hl; if (h->fl & RST) { if (t->state == 1 ? (h->fl & ACK) && ack == t->nxt : true) { t->dead = true; wake(t); } return; }
    if (t->state == 1) { if ((h->fl & (SYN | ACK)) != (SYN | ACK) || ack != t->iss + 1) return; t->irs = seq; t->rnxt = t->rget = seq + 1; t->una = t->nxt = t->send_end = ack; for (int o = 20; o < hl && p[o];) { if (p[o] == 1) { o++; continue; } if (p[o] == 3) t->pws = MIN(p[o + 2], 14); if (!p[o + 1]) break; o += p[o + 1]; } t->pwin = h16(h->win); t->cwnd = 10 * MSS; t->state = 2; t->tries = 0; t->rto = 400; seg(t, ACK, t->nxt, NULL, 0, false); wake(t); return; }
    if (h->fl & ACK) { if ((i32)(ack - t->una) > 0 && (i32)(ack - t->nxt) <= 0) { t->una = ack; t->tries = 0; t->dup = 0; t->rto = 400; t->rto_at = now_ms() + t->rto; t->cwnd = MIN(t->cwnd + MSS, (u32)SBUF); wake(t); } else if (ack == t->una && !dl && t->nxt != t->una && ++t->dup == 3) { u32 k = MIN(t->nxt - t->una, (u32)MSS); if (t->fin_sent && k) k = MIN(k, t->send_end - t->una); if (k) seg(t, ACK | PSH, t->una, NULL, (int)k, true); } t->pwin = (u32)h16(h->win) << t->pws; }
    bool fin = h->fl & FIN; if (dl || fin) t->need_ack = true; if ((i32)(seq - t->rnxt) < 0) { u32 k = t->rnxt - seq; if (k >= (u32)dl + fin) dl = 0, fin = false; else { d += MIN(k, (u32)dl); dl -= (int)MIN(k, (u32)dl); seq = t->rnxt; } }
    if (dl > 0) { u32 lim = t->rget + RBUF; if ((i32)(seq + dl - lim) > 0) { dl = (i32)(lim - seq) > 0 ? (int)(lim - seq) : 0; fin = false; } for (int i = 0; i < dl;) { u32 at = (seq + i) % RBUF; int k = MIN(dl - i, (int)(RBUF - at)); memcpy(t->rb + at, d + i, k); i += k; }
        if (seq == t->rnxt) { t->rnxt += dl; for (bool again = true; again;) { again = false; for (int i = 0; i < t->nooo; i++) if ((i32)(t->ooo[i].a - t->rnxt) <= 0) { if ((i32)(t->ooo[i].b - t->rnxt) > 0) t->rnxt = t->ooo[i].b; t->ooo[i] = t->ooo[--t->nooo]; again = true; break; } } } else if (dl && t->nooo < 16) t->ooo[t->nooo++] = (rng_t){ seq, seq + dl }; }
    if (fin && seq + dl == t->rnxt && !t->fin_in) { t->rnxt++; t->fin_in = true; } wake(t); pump(t);
}
static void tcp_tick(void) {
    u32 now = now_ms(); for (tcp_t *t = conns; t; t = t->next) { if (t->dead) continue; if (t->state == 1) { if ((i32)(now - t->rto_at) >= 0) { if (++t->tries > 6) { t->dead = true; wake(t); continue; } t->rto = MIN(t->rto * 2, 6000u); t->rto_at = now + t->rto; seg(t, SYN, t->iss, NULL, 0, false); } continue; }
        if (t->need_ack) seg(t, ACK, t->nxt, NULL, 0, false); if (t->una != t->nxt && (i32)(now - t->rto_at) >= 0) { if (++t->tries > 10) { t->dead = true; wake(t); continue; } t->rto = MIN(t->rto * 2, 8000u); t->rto_at = now + t->rto; t->cwnd = 2 * MSS; u32 k = MIN(t->send_end - t->una, (u32)MSS); if ((i32)k > 0) seg(t, ACK | PSH, t->una, NULL, (int)k, true); else if (t->fin_sent) seg(t, ACK | FIN, t->una, NULL, 0, false); } else if (t->pwin == 0 && t->nxt != t->send_end && now - t->used_at > 1000) { t->used_at = now; t->pwin = 1; pump(t); } }
}
tcp_t *tcp_connect(u32 ip, u16 port, u32 ms, volatile bool *cancel) {
    if (st != 2 || !ip) return NULL; tcp_t *t = kzalloc(sizeof *t); if (!t || !(t->rb = kmalloc(RBUF)) || !(t->sb = kmalloc(SBUF))) { if (t) { kfree(t->rb); kfree(t); } return NULL; } t->ip = ip; t->rp = port; t->state = 1; t->iss = rand32(); t->nxt = t->iss + 1; t->una = t->iss; t->rto = 1000; mutex_lock(&L); nport = nport < 60000 ? nport + 1 + (rand32() & 7) : 49152; t->lp = nport; t->next = conns; conns = t; t->rto_at = now_ms() + t->rto; seg(t, SYN, t->iss, NULL, 0, false); mutex_unlock(&L);
    u32 t0 = now_ms(); while (t->state == 1 && !t->dead && now_ms() - t0 < ms && !(cancel && *cancel)) { u32 f = irq_save(); if (t->state == 1 && !t->dead) wait_on(t, 50); irq_restore(f); } if (t->state != 2 || t->dead) { tcp_close(t); return NULL; } return t;
}
int tcp_send(tcp_t *t, const void *data, int len) {
    const u8 *d = data; int left = len; u32 t0 = now_ms(); while (left) { mutex_lock(&L); if (t->dead || t->fin_out) { mutex_unlock(&L); return -1; } u32 room = SBUF - (t->send_end - t->una); int k = (int)MIN((u32)left, room); for (int i = 0; i < k;) { u32 at = (t->send_end + i - t->iss - 1) % SBUF; int c = MIN(k - i, (int)(SBUF - at)); memcpy(t->sb + at, d + i, c); i += c; } t->send_end += k; d += k; left -= k; if (k) { pump(t); t0 = now_ms(); } mutex_unlock(&L); if (!k) { if (now_ms() - t0 > 30000) return -1; u32 f = irq_save(); wait_on(t, 50); irq_restore(f); } } return len;
}
int tcp_recv(tcp_t *t, void *buf, int max, u32 ms) {
    u32 t0 = now_ms(); for (;;) { mutex_lock(&L); u32 end = t->rnxt - (t->fin_in ? 1 : 0), have = end - t->rget; if (have) { int n = (int)MIN(have, (u32)max); for (int i = 0; i < n;) { u32 at = (t->rget + i) % RBUF; int k = MIN(n - i, (int)(RBUF - at)); memcpy((u8 *)buf + i, t->rb + at, k); i += k; } t->rget += n; u32 room = RBUF - (t->rnxt - t->rget); if ((i32)(t->rnxt + room - t->adv) >= 64 << 10 && !t->dead) seg(t, ACK, t->nxt, NULL, 0, false); mutex_unlock(&L); return n; } bool f = t->fin_in, d = t->dead; mutex_unlock(&L); if (f) return 0; if (d) return -1; if (now_ms() - t0 >= ms) return -2; u32 fl = irq_save(); if (t->rnxt - (t->fin_in ? 1 : 0) == t->rget && !t->dead && !t->fin_in) wait_on(t, MIN(ms, 200u)); irq_restore(fl); }
}
int tcp_avail(tcp_t *t) { return (int)(t->rnxt - (t->fin_in ? 1 : 0) - t->rget); } bool tcp_ended(tcp_t *t) { return t->fin_in || t->dead; }
void tcp_shut(tcp_t *t) { mutex_lock(&L); if (!t->dead && t->state == 2 && !t->fin_out) { t->fin_out = true; pump(t); } mutex_unlock(&L); }
void tcp_close(tcp_t *t) {
    if (!t) return; tcp_shut(t); u32 t0 = now_ms(); while (!t->dead && t->state == 2 && t->una != t->nxt && now_ms() - t0 < 400) { u32 f = irq_save(); wait_on(t, 20); irq_restore(f); } mutex_lock(&L); if (!t->dead && !(t->fin_in && t->una == t->nxt)) seg(t, RST | ACK, t->nxt, NULL, 0, false); for (tcp_t **p = &conns; *p; p = &(*p)->next) if (*p == t) { *p = t->next; break; } mutex_unlock(&L); kfree(t->rb); kfree(t->sb); kfree(t);
}
/* UDP for apps: one queue per port */
struct udps { udps_t *next; u16 port; struct { u32 ip; u16 port; int n; u8 *d; } q[16]; volatile u32 h, t; }; static udps_t *socks;
udps_t *udp_open(u16 port) { udps_t *s = kzalloc(sizeof *s); if (!s) return NULL; mutex_lock(&L); s->port = port ? port : (u16)(50000 + (rand32() & 8191)); s->next = socks; socks = s; mutex_unlock(&L); return s; }
int udp_port(udps_t *s) { return s->port; } int udp_to(udps_t *s, u32 ip, u16 port, const void *d, int n) { if (st != 2 || n > 1472) return -1; mutex_lock(&L); udp_send(ip, s->port, port, d, n); mutex_unlock(&L); return n; }
int udp_from(udps_t *s, void *b, int max, u32 *ip, u16 *port, u32 ms) { u32 t0 = now_ms(); while (s->h == s->t) { if (now_ms() - t0 >= ms) return -2; u32 f = irq_save(); if (s->h == s->t) wait_on(s, MIN(ms, 200u)); irq_restore(f); } mutex_lock(&L); int i = s->t % 16, n = MIN(s->q[i].n, max); memcpy(b, s->q[i].d, n); if (ip) *ip = s->q[i].ip; if (port) *port = s->q[i].port; kfree(s->q[i].d); s->q[i].d = NULL; s->t++; mutex_unlock(&L); return n; }
void udp_close(udps_t *s) { if (!s) return; mutex_lock(&L); for (udps_t **p = &socks; *p; p = &(*p)->next) if (*p == s) { *p = s->next; break; } for (int i = 0; i < 16; i++) kfree(s->q[i].d); mutex_unlock(&L); kfree(s); }

/* ---- the network thread ---- */
static void ip_in(u8 *f, int n) {
    ip_t *h = (ip_t *)(f + 14); n -= 14; if (n < 20 || h->vhl >> 4 != 4) return; int hl = (h->vhl & 15) * 4, len = h16(h->len); if (hl < 20 || len < hl || len > n || fold(sum16(h, hl, 0)) || (h16(h->frag) & 0x3FFF)) return; u8 *p = (u8 *)h + hl; n = len - hl; bool mine = h->dst == my_ip && my_ip;
    if (h->proto == 17 && n >= 8) { udp_t *u = (udp_t *)p; int ul = h16(u->len); if (ul < 8 || ul > n) return; if (h16(u->dp) == 68) dhcp_in(p + 8, ul - 8); else if (mine && h16(u->sp) == 53 && h->src == my_dns && dq_id && h16(u->dp) >= 40000 && h16(u->dp) < 48192) dns_in(p + 8, ul - 8); else if (mine) for (udps_t *s = socks; s; s = s->next) if (s->port == h16(u->dp) && s->h - s->t < 16) { int i = s->h % 16; s->q[i].d = kmalloc(ul - 8 + 1); if (!s->q[i].d) break; memcpy(s->q[i].d, p + 8, ul - 8); s->q[i].n = ul - 8; s->q[i].ip = h->src; s->q[i].port = h16(u->sp); s->h++; wake(s); break; } }
    else if (h->proto == 6 && mine) tcp_in(h, p, n); else if (h->proto == 1 && mine && n >= 8 && p[0] == 8 && n < 1480) { u8 *r = kmalloc(n + 34); if (r) { memcpy(r + 34, p, n); r[34] = 0; r[36] = r[37] = 0; u16 c = fold(sum16(r + 34, n, 0)); memcpy(r + 36, &c, 2); ip_send(h->src, 1, r, n); kfree(r); } }
}
static void net_thread(void *a) {
    (void)a; static u8 f[2048]; bool up = false; for (;;) {
        u32 fl = irq_save(); if (!N0->irq) wait_on(N0, conns ? 10 : 100); N0->irq = false; irq_restore(fl); mutex_lock(&L); int n, k = 0; while ((n = N0->recv(N0, f, sizeof f)) && k++ < 256) { if (n < 0) continue; u16 ty = h16(((eth_t *)f)->type); if (ty == 0x0806 && n >= 42) arp_in(f + 14); else if (ty == 0x0800) ip_in(f, n); if ((k & 3) == 0) for (tcp_t *t = conns; t; t = t->next) if (t->need_ack && !t->dead && t->state == 2) seg(t, ACK, t->nxt, NULL, 0, false); } tcp_tick();
        bool lk = N0->link(N0); if (lk != up) { up = lk; kprintf("net: cable %s\n", up ? "connected" : "unplugged"); if (!up) { st = 1; dh_state = 0; my_ip = 0; } ev_kick(); } if (up) { u32 now = now_ms(); if (dh_state < 2) { if (!dh_xid || now - dh_t > dh_wait) { dh_wait = MIN(dh_wait * 2, 8000u); dh_xid = rand32() | 1; dh_state = 0; dhcp_send(1); } } else { dh_wait = 500; if (now - lease_at > lease * 500 && now - dh_t > 60000) dhcp_send(3); if (lease < 4000000 && now - lease_at > lease * 1000) { dh_state = 0; my_ip = 0; st = 1; } } } mutex_unlock(&L);
    }
}
void net_start(void) { if (N0) return; N0 = nic_find(); if (!N0) { kprintf("net: no supported adapter\n"); return; } st = 1; thread_new("net", net_thread, NULL, PRIO_NET, 32 << 10); }
int net_status(void) { return st; } const char *net_text(void) { return st == 0 ? "No network adapter" : st == 1 ? "Not connected" : "Connected"; }
void net_info(netinfo_t *o) { memset(o, 0, sizeof *o); if (!N0) return; memcpy(o->mac, N0->mac, 6); o->ip = my_ip; o->mask = my_mask; o->gw = my_gw; o->dns = my_dns; strlcpy(o->driver, N0->name, sizeof o->driver); o->rx = N0->rx; o->tx = N0->tx; }
