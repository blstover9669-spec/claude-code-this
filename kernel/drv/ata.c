/* IDE disks and CD drives (VirtualBox PIIX3/PIIX4/ICH6, QEMU PIIX): bus-master DMA, with PIO as fallback. */
#include "drv.h"

typedef struct { u32 addr, len; } prd_t;
typedef struct { u16 io, ctl, bm; u8 slave; bool lba48, dma; prd_t *prd; } ata_t;          /* bm: bus-master registers, 0 = none */

static bool wait_st(u16 io, u8 mask, u8 want, u32 ms) {
    u32 t = now_ms();
    for (u32 i = 0;; i++) {
        u8 s = inb(io + 7);
        if ((s & mask) == want) return true;
        if (!(s & 0x80) && (s & 0x21) && !(want & 0x01)) return false;                  /* error or device fault */
        if (now_ms() - t > ms) return false;
        if (i > 200) yield();
    }
}
static void sel(ata_t *a, u8 v) { outb(a->io + 6, (u8)(v | a->slave << 4)); for (int i = 0; i < 4; i++) inb(a->ctl); }

/* transfers the drive carries out by itself (bus-master DMA) */
static void dma_prep(ata_t *a, void *buf, u32 bytes, bool wr) {
    int n = 0; for (u32 p = (u32)buf, left = bytes; left;) { u32 k = MIN(left, 0x10000 - (p & 0xFFFF)); a->prd[n].addr = p; a->prd[n++].len = k & 0xFFFF; p += k; left -= k; }
    a->prd[n - 1].len |= 0x80000000u; mfence(); outb(a->bm, 0); outl(a->bm + 4, (u32)a->prd); outb(a->bm + 2, inb(a->bm + 2) | 6); outb(a->bm, wr ? 0 : 8);
}
static bool dma_run(ata_t *a, bool wr) {                                                /* false = failed, PIO from now on */
    outb(a->bm, wr ? 1 : 9); u32 t = now_ms(); for (u32 i = 0; inb(a->bm + 2) & 1; i++) { if (now_ms() - t > 8000 || (inb(a->ctl) & 0x81) == 0x01) break; if (i > 50) yield(); }
    u8 st = inb(a->bm + 2); outb(a->bm, 0); if ((st & 3) || !wait_st(a->io, 0x88, 0, 5000) || (inb(a->io + 7) & 0x21)) { a->dma = false; kprintf("ide: DMA failed (%x), using PIO\n", st); return false; }
    return true;
}
static int ata_rw(blkdev_t *d, u64 lba, u32 n, void *buf, bool wr) {
    ata_t *a = d->priv; u8 *p = buf;
    while (n) {
        u32 k = MIN(n, 128u); bool ext = a->lba48 && lba + k > 0x0FFFFFFF;
        if (!wait_st(a->io, 0x80, 0, 5000)) return -5;
        sel(a, (u8)(0xE0 | (ext ? 0 : (lba >> 24 & 15))));
        if (!wait_st(a->io, 0x88, 0, 1000)) return -5;
        if (ext) { outb(a->io + 2, 0); outb(a->io + 3, (u8)(lba >> 24)); outb(a->io + 4, (u8)(lba >> 32)); outb(a->io + 5, (u8)(lba >> 40)); }
        outb(a->io + 2, (u8)k); outb(a->io + 3, (u8)lba); outb(a->io + 4, (u8)(lba >> 8)); outb(a->io + 5, (u8)(lba >> 16));
        if (a->dma && !((u32)p & 1)) { dma_prep(a, p, k * 512, wr); outb(a->io + 7, wr ? (ext ? 0x35 : 0xCA) : (ext ? 0x25 : 0xC8)); if (!dma_run(a, wr)) continue; p += k * 512; lba += k; n -= k; continue; }
        outb(a->io + 7, wr ? (ext ? 0x34 : 0x30) : (ext ? 0x24 : 0x20));
        for (u32 i = 0; i < k; i++, p += 512) {
            inb(a->ctl); inb(a->ctl);
            if (!wait_st(a->io, 0x88, 0x08, 10000)) return -5;
            if (wr) outsw(a->io, p, 256); else insw(a->io, p, 256);
        }
        if (wr && !wait_st(a->io, 0x80, 0, 10000)) return -5;
        if (inb(a->io + 7) & 0x21) return -5;
        lba += k; n -= k;
    }
    return 0;
}
static int ata_read(blkdev_t *d, u64 l, u32 n, void *b) { return ata_rw(d, l, n, b, false); }
static int ata_write(blkdev_t *d, u64 l, u32 n, const void *b) { return ata_rw(d, l, n, (void *)b, true); }
static int ata_flush(blkdev_t *d) {
    ata_t *a = d->priv; sel(a, 0xE0); outb(a->io + 7, a->lba48 ? 0xEA : 0xE7); inb(a->ctl);
    return wait_st(a->io, 0x80, 0, 30000) ? 0 : -5;
}
/* SCSI packet over PIO; returns bytes received or <0 */
static int atapi_cmd(ata_t *a, const u8 cdb[12], void *buf, u32 len) {
    sel(a, 0xA0); if (!wait_st(a->io, 0x88, 0, 3000)) return -5;
    bool dma = a->dma && len >= 2048 && !((u32)buf & 1); if (dma) dma_prep(a, buf, len, false);
    outb(a->io + 1, dma); outb(a->io + 4, 0); outb(a->io + 5, 0x08); outb(a->io + 7, 0xA0); inb(a->ctl); inb(a->ctl);
    if (!wait_st(a->io, 0x88, 0x08, 3000)) return -5;
    outsw(a->io, cdb, 6); if (dma) return dma_run(a, false) ? (int)len : -5;
    u32 got = 0;
    for (;;) {
        inb(a->ctl); inb(a->ctl);
        if (!wait_st(a->io, 0x80, 0, 10000)) return -5;
        u8 s = inb(a->io + 7); if (s & 0x01) return -5;
        if (!(s & 0x08)) return (int)got;
        u32 n = inb(a->io + 4) | inb(a->io + 5) << 8, take = MIN(n, len - got);
        insw(a->io, (u8 *)buf + got, take / 2); got += take & ~1u;
        for (u32 i = take / 2; i < n / 2; i++) inw(a->io);
    }
}
/* shared with AHCI: builds READ(12) and tracks the disc size */
static int cd_read(blkdev_t *d, u64 lba, u32 n, void *buf) {
    u8 *p = buf;
    while (n) {
        u32 k = MIN(n, 32u); int r = -5;
        u8 c[12] = { 0xA8, 0, (u8)(lba >> 24), (u8)(lba >> 16), (u8)(lba >> 8), (u8)lba, 0, 0, 0, (u8)k };
        for (int t = 0; t < 4 && r < 0; t++) r = atapi_cmd(d->priv, c, p, k * 2048);    /* first try can report "disc changed" */
        if (r < (int)(k * 2048)) return -5;
        p += k * 2048; lba += k; n -= k;
    }
    return 0;
}
static int cd_flush(blkdev_t *d) {                                                      /* re-reads the capacity: 0 = disc present */
    u8 c[12] = { 0x25 }, r[8]; int n = -1;
    for (int t = 0; t < 4 && n < 8; t++) n = atapi_cmd(d->priv, c, r, 8);
    d->sectors = n < 8 ? 0 : ((u32)r[0] << 24 | r[1] << 16 | r[2] << 8 | r[3]) + 1;
    return n < 8 ? -5 : 0;
}
static void id_string(char *o, const u16 *w, int n) { int i; for (i = 0; i < n; i++) { o[2 * i] = (char)(w[i] >> 8); o[2 * i + 1] = (char)w[i]; } o[2 * n] = 0; for (i = 2 * n; i && o[i - 1] == ' '; i--) o[i - 1] = 0; }

static void probe(u16 io, u16 ctl, int ch, u16 bm) {
    if (inb(io + 7) == 0xFF) return;                                                    /* floating bus */
    outb(ctl, 2);
    for (int s = 0; s < 2; s++) {
        ata_t *a = kzalloc(sizeof *a); a->io = io; a->ctl = ctl; a->slave = (u8)s;
        u16 id[256]; bool cd = false;
        sel(a, 0xA0); for (int i = 2; i < 6; i++) outb(io + i, 0);
        outb(io + 7, 0xEC); inb(ctl); inb(ctl);
        if (inb(io + 7) == 0 || !wait_st(io, 0x80, 0, 1000)) { if (inb(io + 7) == 0) { kfree(a); continue; } }
        if (inb(io + 4) == 0x14 && inb(io + 5) == 0xEB) { cd = true; outb(io + 7, 0xA1); inb(ctl); inb(ctl); }
        if (!wait_st(io, 0x88, 0x08, 1000)) { kfree(a); continue; }
        insw(io, id, 256);
        blkdev_t *d = kzalloc(sizeof *d); d->priv = a; d->cd = cd;
        id_string(d->model, id + 27, 20); snprintf(d->name, sizeof d->name, "ide%d.%d", ch, s);
        if (bm && (id[49] & 256)) { a->bm = bm; a->prd = kmalloc_aligned(64, 64); a->dma = a->prd != NULL; }
        if (cd) { d->secsize = 2048; d->read = cd_read; d->flush = cd_flush; cd_flush(d); }
        else {
            d->secsize = 512; a->lba48 = id[83] & (1 << 10);
            d->sectors = a->lba48 ? *(u64 *)(id + 100) : *(u32 *)(id + 60);
            d->read = ata_read; d->write = ata_write; d->flush = ata_flush;
            if (!d->sectors) { kfree(a); kfree(d); continue; }
        }
        blk_add(d);
    }
}
void ata_init(void) {
    int ch = 0; pci_t *p;
    for (int i = 0; (p = pci_class(1, 1, i)); i++) {
        pci_enable(p);
        u16 bm = (p->prog & 0x80) && (p->bar[4] & 1) ? p->bar[4] & 0xFFF0 : 0; bool n0 = (p->prog & 1) && (p->bar[0] & ~3u), n1 = (p->prog & 4) && (p->bar[2] & ~3u);
        probe(n0 ? p->bar[0] & 0xFFFC : 0x1F0, n0 ? (p->bar[1] & 0xFFFC) + 2 : 0x3F6, ch++, bm);
        probe(n1 ? p->bar[2] & 0xFFFC : 0x170, n1 ? (p->bar[3] & 0xFFFC) + 2 : 0x376, ch++, bm ? bm + 8 : 0);
    }
}

/* ---- block layer ---- */
blkdev_t *g_blk[16]; int g_nblk;
void blk_add(blkdev_t *d) {
    if (g_nblk == ARRAY_LEN(g_blk)) return;
    g_blk[g_nblk++] = d;
    kprintf("disk: %s \"%s\" %s %u MB\n", d->name, d->model, d->cd ? "CD" : "HDD", (u32)(d->sectors * d->secsize >> 20));
}
volatile u64 g_io_bytes;                                                                /* bytes really moved; progress bars are based on it */
int blk_read(blkdev_t *d, u64 l, u32 n, void *b) {
    if (l + n > d->sectors) return -5;
    int r = 0; mutex_lock(&d->lock); for (u8 *p = b; n && !r;) { u32 k = MIN(n, 1024u); if (!(r = d->read(d, l, k, p))) g_io_bytes += k * d->secsize; p += k * d->secsize; l += k; n -= k; } mutex_unlock(&d->lock); return r;
}
int blk_write(blkdev_t *d, u64 l, u32 n, const void *b) {
    if (!d->write || l + n > d->sectors) return -5;
    int r = 0; mutex_lock(&d->lock); for (const u8 *p = b; n && !r;) { u32 k = MIN(n, 1024u); if (!(r = d->write(d, l, k, p))) g_io_bytes += k * d->secsize; p += k * d->secsize; l += k; n -= k; } mutex_unlock(&d->lock); return r;
}
int blk_flush(blkdev_t *d) { if (!d->flush) return 0; mutex_lock(&d->lock); int r = d->flush(d); mutex_unlock(&d->lock); return r; }

/* RAM-backed drive for a VM without a hard disk */
static int ram_read(blkdev_t *d, u64 l, u32 n, void *b) { memcpy(b, (u8 *)d->priv + l * 512, n * 512); return 0; }
static int ram_write(blkdev_t *d, u64 l, u32 n, const void *b) { memcpy((u8 *)d->priv + l * 512, b, n * 512); return 0; }
blkdev_t *ramdisk_new(u32 bytes) {
    blkdev_t *d = kzalloc(sizeof *d); void *m = kzalloc(bytes);
    if (!d || !m) { kfree(d); kfree(m); return NULL; }
    strlcpy(d->name, "ram0", sizeof d->name); strlcpy(d->model, "Temporary memory drive", sizeof d->model);
    d->priv = m; d->sectors = bytes / 512; d->secsize = 512; d->ram = true; d->read = ram_read; d->write = ram_write;
    blk_add(d); return d;
}
