/* SATA disks and CD drives through AHCI (the VirtualBox default for modern VM types). */
#include "drv.h"

typedef volatile struct { u32 clb, clbu, fb, fbu, is, ie, cmd, res0, tfd, sig, ssts, sctl, serr, sact, ci, sntf, fbs, res1[11], vs[4]; } port_t;
typedef volatile struct { u32 cap, ghc, is, pi, vs, ccc, cccp, eml, emc, cap2, bohc; u8 pad[0x100 - 44]; port_t port[32]; } hba_t;
typedef struct { u32 flags, prdbc, ctba, ctbau, res[4]; } hdr_t;
typedef struct { u8 cfis[64], acmd[16], res[48]; struct { u32 dba, dbau, res, dbc; } prdt[8]; } tbl_t;
typedef struct { port_t *p; hdr_t *hdr; tbl_t *tbl; } sata_t;

static bool port_stop(port_t *p) {
    p->cmd &= ~1u; u32 t = now_ms(); while ((p->cmd & (1 << 15)) && now_ms() - t < 500) yield();
    p->cmd &= ~(1u << 4); t = now_ms(); while ((p->cmd & (1 << 14)) && now_ms() - t < 500) yield();
    return !(p->cmd & (3 << 14));
}
static void port_start(port_t *p) { p->serr = ~0u; p->is = ~0u; p->cmd |= 1 << 4; p->cmd |= 1; }

static int issue(sata_t *s, u8 cmd, u64 lba, u32 count, void *buf, u32 bytes, bool wr, const u8 *cdb) {
    port_t *p = s->p; tbl_t *t = s->tbl; memset(t, 0, 128);
    u32 np = 0; for (u32 off = 0; off < bytes; np++) { u32 k = MIN(bytes - off, 0x400000u); if (np == 8) return -5; t->prdt[np].dba = (u32)buf + off; t->prdt[np].dbau = 0; t->prdt[np].res = 0; t->prdt[np].dbc = k - 1; off += k; }
    u8 *f = t->cfis; f[0] = 0x27; f[1] = 0x80; f[2] = cmd; f[7] = 0x40;
    if (cdb) { memcpy(t->acmd, cdb, 12); f[3] = bytes ? 1 : 0; f[5] = 0; f[6] = 0x08; f[7] = 0; }
    else { f[4] = (u8)lba; f[5] = (u8)(lba >> 8); f[6] = (u8)(lba >> 16); f[8] = (u8)(lba >> 24); f[9] = (u8)(lba >> 32); f[10] = (u8)(lba >> 40); f[12] = (u8)count; f[13] = (u8)(count >> 8); }
    s->hdr->flags = 5 | (cdb ? 1 << 5 : 0) | (wr ? 1 << 6 : 0) | np << 16; s->hdr->prdbc = 0; s->hdr->ctba = (u32)t; s->hdr->ctbau = 0;
    u32 t0 = now_ms();
    while (p->tfd & 0x88) { if (now_ms() - t0 > 3000) goto fail; yield(); }
    p->is = ~0u; mfence(); p->ci = 1;
    for (u32 i = 0; p->ci & 1; i++) {
        if (p->is & (1 << 30)) goto fail;
        if (now_ms() - t0 > 30000) goto fail;
        if (i > 500) yield();
    }
    if ((p->is & (1 << 30)) || (p->tfd & 1)) goto fail;
    mfence(); return (int)s->hdr->prdbc;
fail:
    port_stop(p); port_start(p);
    return -5;
}
static int sata_rw(blkdev_t *d, u64 lba, u32 n, u8 *b, bool wr) {
    while (n) {
        u32 k = MIN(n, 8192u);
        if ((u32)b & 1) return -5;
        if (issue(d->priv, wr ? 0x35 : 0x25, lba, k, b, k * 512, wr, NULL) < 0) return -5;
        lba += k; n -= k; b += k * 512;
    }
    return 0;
}
static int sata_read(blkdev_t *d, u64 l, u32 n, void *b) { return sata_rw(d, l, n, b, false); }
static int sata_write(blkdev_t *d, u64 l, u32 n, const void *b) { return sata_rw(d, l, n, (u8 *)b, true); }
static int sata_flush(blkdev_t *d) { return issue(d->priv, 0xEA, 0, 0, NULL, 0, false, NULL) < 0 ? -5 : 0; }
static int scd_read(blkdev_t *d, u64 lba, u32 n, void *buf) {
    u8 *p = buf;
    while (n) {
        u32 k = MIN(n, 32u); int r = -5;
        u8 c[12] = { 0xA8, 0, (u8)(lba >> 24), (u8)(lba >> 16), (u8)(lba >> 8), (u8)lba, 0, 0, 0, (u8)k };
        for (int t = 0; t < 4 && r < 0; t++) r = issue(d->priv, 0xA0, 0, 0, p, k * 2048, false, c);
        if (r < 0) return -5;
        p += k * 2048; lba += k; n -= k;
    }
    return 0;
}
static int scd_flush(blkdev_t *d) {
    u8 c[12] = { 0x25 }; u8 r[8] __attribute__((aligned(4))) = {0}; int n = -1;
    for (int t = 0; t < 4 && n < 0; t++) n = issue(d->priv, 0xA0, 0, 0, r, 8, false, c);
    d->sectors = n < 0 ? 0 : ((u32)r[0] << 24 | r[1] << 16 | r[2] << 8 | r[3]) + 1;
    return n < 0 ? -5 : 0;
}
static void attach(port_t *p, int hn, int pn) {
    if ((p->ssts & 15) != 3) return;
    bool cd = p->sig == 0xEB140101;
    if (!port_stop(p)) return;
    sata_t *s = kzalloc(sizeof *s); s->p = p;
    s->hdr = kmalloc_aligned(1024, 1024); void *fis = kmalloc_aligned(256, 256); s->tbl = kmalloc_aligned(sizeof(tbl_t), 128);
    p->clb = (u32)s->hdr; p->clbu = 0; p->fb = (u32)fis; p->fbu = 0; p->ie = 0;
    port_start(p);
    u32 t = now_ms(); while ((p->tfd & 0x88) && now_ms() - t < 1000) yield();
    cd = cd || p->sig == 0xEB140101;
    blkdev_t *d = kzalloc(sizeof *d); d->priv = s; d->cd = cd;
    u16 *id = kmalloc_aligned(512, 16);
    if (issue(s, cd ? 0xA1 : 0xEC, 0, 0, id, 512, false, NULL) < 0) { kfree(d); return; }
    for (int i = 0; i < 20; i++) { d->model[2 * i] = (char)(id[27 + i] >> 8); d->model[2 * i + 1] = (char)id[27 + i]; }
    for (int i = 40; i && (d->model[i - 1] == ' ' || !d->model[i - 1]); i--) d->model[i - 1] = 0;
    snprintf(d->name, sizeof d->name, "sata%d.%d", hn, pn);
    if (cd) { d->secsize = 2048; d->read = scd_read; d->flush = scd_flush; scd_flush(d); }
    else { d->secsize = 512; d->sectors = id[83] & (1 << 10) ? *(u64 *)(id + 100) : *(u32 *)(id + 60); d->read = sata_read; d->write = sata_write; d->flush = sata_flush; if (!d->sectors) return; }
    blk_add(d);
}
void ahci_init(void) {
    pci_t *p;
    for (int i = 0; (p = pci_class(1, 6, i)); i++) {
        if (p->prog != 1 || !(p->bar[5] & ~15u)) continue;
        pci_enable(p);
        hba_t *h = (hba_t *)(p->bar[5] & ~15u);
        h->ghc |= 1u << 31; h->ghc &= ~2u;
        u32 pi = h->pi; bool kick = false;
        for (int n = 0; n < 32; n++) if ((pi >> n & 1) && (h->port[n].ssts & 15) != 3) { port_t *q = &h->port[n]; q->cmd |= 6; q->sctl = (q->sctl & ~15u) | 1; kick = true; }
        if (kick) { sleep_ms(2); for (int n = 0; n < 32; n++) if ((pi >> n & 1) && (h->port[n].sctl & 15) == 1) h->port[n].sctl &= ~15u; sleep_ms(30); }
        for (int n = 0; n < 32; n++) if (pi >> n & 1) attach(&h->port[n], i, n);
    }
}
