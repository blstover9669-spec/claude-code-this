/* Ethernet adapters: AMD PCnet (VirtualBox "PCnet-FAST III") and Intel PRO/1000 (VirtualBox and QEMU). */
#include "nic.h"
enum { RXN = 64, TXN = 32, BUFSZ = 2048 };

/* ---- AMD PCnet, 32-bit descriptors ---- */
typedef volatile struct { u32 addr, f1, f2, user; } pdesc_t;
typedef struct { u16 io; pdesc_t *rx, *tx; u8 *rb, *tb; u32 ri, ti; } pcn_t;
static u16 csr_r(pcn_t *p, int r) { outw(p->io + 0x12, (u16)r); return inw(p->io + 0x10); } static void csr_w(pcn_t *p, int r, u16 v) { outw(p->io + 0x12, (u16)r); outw(p->io + 0x10, v); }
static void pcn_irq(void *a) { nic_t *n = a; pcn_t *p = n->priv; u16 s = csr_r(p, 0); if (!(s & 0x80)) return; csr_w(p, 0, (s & 0x7F00) | 0x40); n->irq = true; wake(n); }
static void pcn_send(nic_t *n, const void *d, int len) {
    pcn_t *p = n->priv; if (len > 1514) return; u32 fl = irq_save(); pdesc_t *t = &p->tx[p->ti]; for (int i = 0; (t->f1 >> 31) && i < 200; i++) { irq_restore(fl); io_wait(); fl = irq_save(); } if (t->f1 >> 31) { n->drops++; irq_restore(fl); return; }
    u8 *b = p->tb + p->ti * BUFSZ; memcpy(b, d, len); if (len < 60) { memset(b + len, 0, 60 - len); len = 60; } t->f2 = 0; mfence(); t->f1 = 0x83000000u | 0xF000 | ((u32)(-len) & 0xFFF); p->ti = (p->ti + 1) % TXN; csr_w(p, 0, 0x48); n->tx++; irq_restore(fl);
}
static int pcn_recv(nic_t *n, void *b, int cap) {
    pcn_t *p = n->priv; pdesc_t *d = &p->rx[p->ri]; if (d->f1 >> 31) return 0; u32 f = d->f1; int len = (int)(d->f2 & 0xFFF) - 4; bool ok = !(f >> 30 & 1) && (f >> 24 & 3) == 3 && len >= 14 && len <= cap; if (ok) memcpy(b, p->rb + p->ri * BUFSZ, len); d->f2 = 0; mfence(); d->f1 = 0x80000000u | 0xF000 | ((u32)(-1548) & 0xFFF); p->ri = (p->ri + 1) % RXN; if (ok) n->rx++; return ok ? len : -1;
}
static bool pcn_link(nic_t *n) { (void)n; return true; }
static nic_t *pcn_init(pci_t *d) {
    pci_enable(d); pcn_t *p = kzalloc(sizeof *p); nic_t *n = kzalloc(sizeof *n); p->io = (u16)(d->bar[0] & ~3u); n->priv = p; inl(p->io + 0x18); inw(p->io + 0x14); sleep_ms(2);                 /* reset from either access width */
    for (int i = 0; i < 6; i++) n->mac[i] = inb(p->io + i); outw(p->io + 0x12, 20); outw(p->io + 0x16, 2); csr_w(p, 4, 0x0915);
    p->rx = kmalloc_aligned(RXN * 16, 16); p->tx = kmalloc_aligned(TXN * 16, 16); p->rb = kmalloc_aligned(RXN * BUFSZ, 16); p->tb = kmalloc_aligned(TXN * BUFSZ, 16); if (!p->rx || !p->tx || !p->rb || !p->tb) return NULL;
    for (int i = 0; i < RXN; i++) { p->rx[i].addr = (u32)(p->rb + i * BUFSZ); p->rx[i].f1 = 0x80000000u | 0xF000 | ((u32)(-1548) & 0xFFF); } for (int i = 0; i < TXN; i++) p->tx[i].addr = (u32)(p->tb + i * BUFSZ);
    static struct { u16 mode; u8 rlen, tlen, mac[6]; u16 res; u32 filt[2], rx, tx; } PACKED ib __attribute__((aligned(16))); ib.rlen = 6 << 4; ib.tlen = 5 << 4; memcpy(ib.mac, n->mac, 6); ib.filt[0] = ib.filt[1] = 0xFFFFFFFF; ib.rx = (u32)p->rx; ib.tx = (u32)p->tx;
    csr_w(p, 1, (u16)(u32)&ib); csr_w(p, 2, (u16)((u32)&ib >> 16)); csr_w(p, 0, 1); u32 t = now_ms(); while (!(csr_r(p, 0) & 0x100) && now_ms() - t < 500) sleep_ms(1); if (!(csr_r(p, 0) & 0x100)) { kprintf("pcnet: no answer\n"); return NULL; }
    strlcpy(n->name, "AMD PCnet", sizeof n->name); n->send = pcn_send; n->recv = pcn_recv; n->link = pcn_link; irq_install(d->irq, pcn_irq, n); csr_w(p, 0, 0x0142); return n;                         /* start, interrupts on */
}

/* ---- Intel PRO/1000 ---- */
typedef volatile struct { u32 lo, hi; u16 len, sum; u8 st, err; u16 sp; } erx_t; typedef volatile struct { u32 lo, hi; u16 len; u8 cso, cmd, st, css; u16 sp; } etx_t;
typedef struct { volatile u32 *r; erx_t *rx; etx_t *tx; u8 *rb, *tb; u32 ri, ti; } e1k_t;
#define E(o) p->r[(o) / 4]
static void e1k_irq(void *a) { nic_t *n = a; e1k_t *p = n->priv; u32 c = E(0xC0); if (!c) return; n->irq = true; wake(n); }
static void e1k_send(nic_t *n, const void *d, int len) {
    e1k_t *p = n->priv; if (len > 1514) return; u32 fl = irq_save(); etx_t *t = &p->tx[p->ti]; for (int i = 0; !(t->st & 1) && i < 2000; i++) { irq_restore(fl); io_wait(); fl = irq_save(); } if (!(t->st & 1)) { n->drops++; irq_restore(fl); return; }
    memcpy(p->tb + p->ti * BUFSZ, d, len); t->len = (u16)len; t->cso = 0; t->st = 0; t->cmd = 0x0B; mfence(); p->ti = (p->ti + 1) % TXN; E(0x3818) = p->ti; n->tx++; irq_restore(fl);
}
static int e1k_recv(nic_t *n, void *b, int cap) { e1k_t *p = n->priv; erx_t *d = &p->rx[p->ri]; if (!(d->st & 1)) return 0; int len = d->len; bool ok = (d->st & 2) && !(d->err & 0x97) && len >= 14 && len <= cap; if (ok) memcpy(b, p->rb + p->ri * BUFSZ, len); d->st = 0; mfence(); E(0x2818) = p->ri; p->ri = (p->ri + 1) % RXN; if (ok) n->rx++; return ok ? len : -1; }
static bool e1k_link(nic_t *n) { e1k_t *p = n->priv; return E(8) & 2; }
static u16 eerd(e1k_t *p, int a) { E(0x14) = 1u | (u32)a << 8; for (int i = 0; i < 1000; i++) { u32 v = E(0x14); if (v & 0x10) return (u16)(v >> 16); io_wait(); } return 0; }
static nic_t *e1k_init(pci_t *d) {
    pci_enable(d); e1k_t *p = kzalloc(sizeof *p); nic_t *n = kzalloc(sizeof *n); p->r = (volatile u32 *)(d->bar[0] & ~15u); n->priv = p; E(0xD8) = 0xFFFFFFFF; E(0) |= 1u << 26; sleep_ms(5); E(0xD8) = 0xFFFFFFFF; (void)E(0xC0); E(0) = (E(0) | 0x60) & ~(0x80000088u);
    u32 lo = E(0x5400), hi = E(0x5404); if (!lo && !(hi & 0xFFFF)) { u16 a = eerd(p, 0), b = eerd(p, 1), c = eerd(p, 2); lo = a | (u32)b << 16; hi = c; } for (int i = 0; i < 4; i++) n->mac[i] = (u8)(lo >> (8 * i)); n->mac[4] = (u8)hi; n->mac[5] = (u8)(hi >> 8); E(0x5400) = lo; E(0x5404) = (hi & 0xFFFF) | 0x80000000u; for (int i = 0; i < 128; i++) E(0x5200 + 4 * i) = 0;
    p->rx = kmalloc_aligned(RXN * 16, 128); p->tx = kmalloc_aligned(TXN * 16, 128); p->rb = kmalloc_aligned(RXN * BUFSZ, 16); p->tb = kmalloc_aligned(TXN * BUFSZ, 16); if (!p->rx || !p->tx || !p->rb || !p->tb) return NULL;
    for (int i = 0; i < RXN; i++) p->rx[i].lo = (u32)(p->rb + i * BUFSZ); for (int i = 0; i < TXN; i++) { p->tx[i].lo = (u32)(p->tb + i * BUFSZ); p->tx[i].st = 1; }
    E(0x2800) = (u32)p->rx; E(0x2804) = 0; E(0x2808) = RXN * 16; E(0x2810) = 0; E(0x2818) = RXN - 1; E(0x3800) = (u32)p->tx; E(0x3804) = 0; E(0x3808) = TXN * 16; E(0x3810) = 0; E(0x3818) = 0; E(0x410) = 0x0060200A; E(0x400) = 0x000400FA; E(0x100) = 0x04008002;
    strlcpy(n->name, "Intel PRO/1000", sizeof n->name); n->send = e1k_send; n->recv = e1k_recv; n->link = e1k_link; irq_install(d->irq, e1k_irq, n); E(0xD0) = 0xD4; (void)E(0xC0); return n;
}
nic_t *nic_find(void) {
    static const struct { u16 v, d; nic_t *(*f)(pci_t *); } K[] = { { 0x1022, 0x2000, pcn_init }, { 0x8086, 0x100E, e1k_init }, { 0x8086, 0x1004, e1k_init }, { 0x8086, 0x100F, e1k_init }, { 0x8086, 0x1019, e1k_init } };
    for (int i = 0; i < ARRAY_LEN(K); i++) { pci_t *d = pci_find(K[i].v, K[i].d); if (!d) continue; nic_t *n = K[i].f(d); if (n) { kprintf("net: %s irq %d mac %02x:%02x:%02x:%02x:%02x:%02x\n", n->name, d->irq, n->mac[0], n->mac[1], n->mac[2], n->mac[3], n->mac[4], n->mac[5]); return n; } } return NULL;
}
