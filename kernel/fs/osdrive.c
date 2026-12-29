/* The OSDrive: partitions on the virtual disk, install / update / reset, and verified boot. */
#include "fs.h"
osdrive_t g_os;
#define LAYOUT 1u

/* ---- system image archive: "SIMG1\0\0\0", count, build, version[16], total sha; then entries ---- */
typedef struct { char magic[8]; u32 count, build; char version[16]; u8 sha[32]; } PACKED sihdr_t;
typedef struct { char path[96]; u32 off, len; u8 sha[32]; } PACKED sient_t;
static const sihdr_t *si(void) { const sihdr_t *h = (void *)g_sysimg; return g_sysimg && g_sysimg_len > sizeof *h && !memcmp(h->magic, "SIMG1\0\0", 8) ? h : NULL; }
int  simg_count(void) { return si() ? (int)si()->count : 0; }
u32  simg_build(void) { return si() ? si()->build : 0; }
const char *simg_version(void) { return si() ? si()->version : OS_VERSION; }
bool simg_get(int i, simg_t *o) {
    if (i < 0 || i >= simg_count()) return false;
    const sient_t *e = (const sient_t *)(si() + 1) + i;
    if (e->off + e->len > g_sysimg_len) return false;
    o->path = e->path; o->data = g_sysimg + e->off; o->len = e->len; o->sha = e->sha; return true;
}
const u8 *simg_find(const char *path, u32 *len) { simg_t f; for (int i = 0; simg_get(i, &f); i++) if (!strcmp(f.path, path)) { if (len) *len = f.len; return f.data; } return NULL; }

/* ---- header ---- */
static bool hdr_ok(const oshdr_t *h) { u8 s[32]; sha256(h, sizeof *h - 32, s); return !memcmp(s, h->sha, 32) && h->layout == LAYOUT; }
int osd_put_header(void) {
    u8 b[512] = {0}; sha256(&g_os.h, sizeof g_os.h - 32, g_os.h.sha); memcpy(b, &g_os.h, sizeof g_os.h);
    int r = blk_write(g_os.dev, 1, 1, b); return r || blk_flush(g_os.dev) ? E_IO : 0;
}
bool osd_find(void) {
    for (int i = 0; i < g_nblk; i++) {
        blkdev_t *d = g_blk[i]; u8 b[512]; if (d->cd || blk_read(d, 1, 1, b) || memcmp(b, "SANSASOS", 8)) continue;
        g_os.dev = d; memcpy(&g_os.h, b, sizeof g_os.h);
        kprintf("osdrive: on %s build %u %s\n", d->name, g_os.h.build, hdr_ok(&g_os.h) ? "" : "(damaged header)");
        return true;
    }
    return false;
}
bool osd_blank(blkdev_t *d) {                                          /* only an untouched disk is set up without asking */
    static const u32 probe[] = { 0, 1, 2, 63, 64, 128, 2048, 2049, 4096, 8192, 16384, 32768 };
    u8 b[512];
    for (int i = 0; i < ARRAY_LEN(probe); i++) {
        if (probe[i] >= d->sectors) break;
        if (blk_read(d, probe[i], 1, b)) return false;
        for (int k = 0; k < 512; k++) if (b[k]) return false;
    }
    return !blk_read(d, d->sectors - 1, 1, b) && !memcmp(b, b + 1, 511) && !b[0];
}
blkdev_t *osd_pick_target(bool *foreign) {
    blkdev_t *best = NULL; *foreign = false;
    if (g_os.dev) return g_os.dev;
    for (int i = 0; i < g_nblk; i++) { blkdev_t *d = g_blk[i]; if (!d->cd && d->sectors >= 96 * 2048 && osd_blank(d)) return d; }
    for (int i = 0; i < g_nblk; i++) { blkdev_t *d = g_blk[i]; if (!d->cd && d->sectors >= 96 * 2048 && (!best || d->sectors < best->sectors)) best = d; }
    *foreign = best != NULL;
    return best;
}
void osd_digest(sfs_t *s, u8 out[32]) {                                /* independent of table order and block layout */
    u8 acc[32] = {0};
    for (int i = 0; i < s->nn; i++) if (!s->n[i].dir) {
        sha256_t h; u8 o[32]; sha256_init(&h); sha256_update(&h, s->n[i].path, strlen(s->n[i].path) + 1); sha256_update(&h, s->n[i].sha, 32); sha256_final(&h, o);
        u32 c = 0; for (int k = 0; k < 32; k++) { c += acc[k] + o[k]; acc[k] = (u8)c; c >>= 8; }
    }
    sha256(acc, 32, out);
}

/* ---- install ---- */
static void say(log_fn log, const char *f, ...) { char b[200]; va_list ap; va_start(ap, f); vsnprintf(b, sizeof b, f, ap); va_end(ap); kprintf("setup: %s\n", b); if (log) log(b); }
static int write_raw(blkdev_t *d, u64 lba, const u8 *p, u32 len) {
    u8 *t = kmalloc(65536); if (!t) return E_NOMEM;
    int r = 0; for (u32 o = 0; o < len && !r; o += 65536) { u32 k = MIN(len - o, 65536u); memcpy(t, p + o, k); memset(t + k, 0, 65536 - k); r = blk_write(d, lba + o / 512, (k + 511) / 512, t); }
    kfree(t); return r ? E_IO : 0;
}
static int put_boot(blkdev_t *d, log_fn log) {                         /* makes the disk start without the ISO */
    oshdr_t *h = &g_os.h; u32 kl = 0, ml = 0; const u8 *k = simg_find("boot/kernel.elf", &kl), *m = simg_find("boot/loader.bin", &ml);
    if (d->ram || !h->boot_secs || !k || !m || ml < 512) return 0;
    if (ALIGN_UP(kl, 4096u) + g_sysimg_len > h->boot_secs * 512) return E_NOSPC;
    say(log, "installing boot/kernel.elf (%u KB)", kl / 1024);
    int r = write_raw(d, h->boot_lba, k, kl);
    say(log, "installing boot/system.img (%u KB)", g_sysimg_len / 1024);
    if (!r) r = write_raw(d, h->boot_lba + ALIGN_UP(kl, 4096u) / 512, g_sysimg, g_sysimg_len);
    h->kernel_len = kl; h->sysimg_len = g_sysimg_len; sha256(g_sysimg, g_sysimg_len, h->boot_sha);
    say(log, "installing boot/loader.bin");
    if (!r && ml > 512) r = write_raw(d, 8, m + 512, ml - 512);
    u8 mbr[512]; if (!r) r = blk_read(d, 0, 1, mbr) ? E_IO : 0;
    if (!r) { memcpy(mbr, m, 440); r = blk_write(d, 0, 1, mbr) ? E_IO : 0; }
    return r;
}
static int put_system(sfs_t *s, log_fn log) {
    simg_t f; sfs_begin(s); int r = 0;
    for (int i = 0; simg_get(i, &f) && !r; i++) {
        if (!str_starts(f.path, "system/")) continue;
        say(log, "fetching iso://SANSASOS/%s", f.path);
        u8 h[32]; sha256(f.data, f.len, h); if (memcmp(h, f.sha, 32)) { say(log, "error: %s on the disc is damaged", f.path); r = E_IO; break; }
        say(log, "installing %s (%u KB)", f.path + 7, (f.len + 1023) / 1024);
        r = sfs_write(s, f.path + 7, f.data, f.len);
    }
    int c = sfs_commit(s); return r ? r : c;
}
/* writes zeros over blocks and reads them back */
static int wipe(blkdev_t *d, u64 lba, u32 n, log_fn log) {
    u8 *z = kmalloc(256 * 4096); if (!z) return E_NOMEM; int r = 0; memset(z, 0, 256 * 4096);
    for (u32 b = 0; b < n && !r; b += 256) { r = blk_write(d, lba + (u64)b * 8, MIN(256u, n - b) * 8, z); if (log && b && b % 16384 == 0) say(log, "overwriting old data: %u of %u MB", b / 256, n / 256); }
    if (!r) r = blk_flush(d);
    for (u32 b = 0; b < n && !r; b += 256) { u32 k = MIN(256u, n - b); r = blk_read(d, lba + (u64)b * 8, k * 8, z); for (u32 i = 0; i < k * 1024 && !r; i++) if (((u32 *)z)[i]) r = E_IO; }
    kfree(z); return r ? E_IO : 0;
}
int osd_install(blkdev_t *d, log_fn log) {
    if (!si()) { say(log, "error: system image missing from the disc"); return E_NOENT; }
    say(log, "fetching iso://SANSASOS/boot/system.img");
    say(log, "found %s %s build %u, %d files", OS_NAME, simg_version(), simg_build(), simg_count());
    u64 olba = 0; u32 on = 0;                                             /* the part of the old data area that was ever written */
    if (g_os.dev == d && hdr_ok(&g_os.h)) { sfs_t *o = g_os.data ? g_os.data : sfs_mount(d, g_os.h.data_lba, g_os.h.data_blocks); olba = g_os.h.data_lba; on = MIN(MAX(o ? o->high : 16384u, 16u), g_os.h.data_blocks); if (o && !g_os.data) sfs_unmount(o); }
    if (g_os.sys) { sfs_unmount(g_os.sys); g_os.sys = NULL; }
    if (g_os.data) { sfs_unmount(g_os.data); g_os.data = NULL; }
    u32 installs = g_os.dev == d ? g_os.h.installs : 0;
    u32 total = d->sectors > 0x7FFFFFFF ? 0x7FFFFFFF : (u32)d->sectors, img = 0; simg_t f;
    for (int i = 0; simg_get(i, &f); i++) if (str_starts(f.path, "system/")) img += ALIGN_UP(f.len, 4096u);
    oshdr_t h = { .layout = LAYOUT, .build = simg_build(), .installs = installs + 1, .flags = OSF_FRESH };
    memcpy(h.magic, "SANSASOS", 8); strlcpy(h.version, simg_version(), sizeof h.version);
    u32 lba = 2048;
    if (!d->ram) { h.boot_lba = lba; h.boot_secs = MAX(32u * 2048, ALIGN_UP(g_sysimg_len * 2 / 512 + 8192, 2048u)); lba += h.boot_secs; }
    h.sys_lba = lba; h.sys_blocks = d->ram ? img / 4096 + 512 : MAX(48u * 256, img / 4096 * 2); lba += h.sys_blocks * 8;
    if (lba + 4096 > total) { say(log, "error: drive is too small"); return E_NOSPC; }
    h.data_lba = lba; h.data_blocks = MIN((total - lba) / 8, 4u << 20);
    say(log, "erasing %s (%s, %u MB)", d->name, d->model[0] ? d->model : "disk", total / 2048);
    u8 *z = kzalloc(65536); int r = z ? blk_write(d, 0, 128, z) : E_NOMEM; kfree(z);
    if (r) { say(log, "error: cannot write to the drive"); return E_IO; }
    if (on) { say(log, "overwriting old data (%u MB)", (on + 255) / 256); if ((r = wipe(d, olba, on, log))) { say(log, "error: the old data could not be erased"); return r; } say(log, "old data is gone, checked"); }
    u8 mbr[512] = {0}; struct { u8 st, c0[3], type, c1[3]; u32 lba, n; } PACKED pt[3] = {
        { 0x80, {0xFE,0xFF,0xFF}, 0xDA, {0xFE,0xFF,0xFF}, h.boot_lba, h.boot_secs }, { 0, {0xFE,0xFF,0xFF}, 0xDA, {0xFE,0xFF,0xFF}, h.sys_lba, h.sys_blocks * 8 }, { 0, {0xFE,0xFF,0xFF}, 0xDA, {0xFE,0xFF,0xFF}, h.data_lba, h.data_blocks * 8 } };
    memcpy(mbr + 446, pt, sizeof pt); mbr[510] = 0x55; mbr[511] = 0xAA;
    say(log, "creating partition boot (%u MB)", h.boot_secs / 2048); say(log, "creating partition system (%u MB)", h.sys_blocks / 256); say(log, "creating partition data (%u MB)", h.data_blocks / 256);
    if (blk_write(d, 0, 1, mbr)) return E_IO;
    say(log, "formatting system"); if ((r = sfs_format(d, h.sys_lba, h.sys_blocks))) return r;
    say(log, "formatting data"); if ((r = sfs_format(d, h.data_lba, h.data_blocks))) return r;
    g_os.dev = d; g_os.h = h;
    sfs_t *s = sfs_mount(d, h.sys_lba, h.sys_blocks); if (!s) return E_IO;
    r = put_system(s, log);
    if (!r) { osd_digest(s, g_os.h.sys_digest); r = put_boot(d, log); }
    sfs_unmount(s); if (r) return r;
    say(log, "creating data folders");
    sfs_t *u = sfs_mount(d, h.data_lba, h.data_blocks); if (!u) return E_IO;
    static const char *const dirs[] = { "notes", "download", "app", "user" };
    sfs_begin(u); for (int i = 0; i < ARRAY_LEN(dirs); i++) sfs_mkdir(u, dirs[i]);
    r = sfs_commit(u); sfs_unmount(u); if (r) return r;
    say(log, "writing OSDrive header"); r = osd_put_header(); if (r) return r;
    say(log, "installation complete");
    return 0;
}
int osd_update(volatile u64 *plan) {
    if (!si()) return E_NOENT;
    u64 p = 0; simg_t f; for (int i = 0; simg_get(i, &f); i++) if (str_starts(f.path, "system/")) p += ALIGN_UP(f.len, 4096u);
    u32 kl = 0; simg_find("boot/kernel.elf", &kl); if (simg_find("boot/loader.bin", NULL) && !g_os.dev->ram) p += kl + g_sysimg_len;
    *plan = p + 65536;
    if (g_os.sys) { sfs_unmount(g_os.sys); g_os.sys = NULL; }
    oshdr_t *h = &g_os.h; int r = sfs_format(g_os.dev, h->sys_lba, h->sys_blocks); if (r) return r;
    sfs_t *s = sfs_mount(g_os.dev, h->sys_lba, h->sys_blocks); if (!s) return E_IO;
    r = put_system(s, NULL);
    if (!r) { osd_digest(s, h->sys_digest); r = put_boot(g_os.dev, NULL); }
    sfs_unmount(s); if (r) return r;
    h->build = simg_build(); strlcpy(h->version, simg_version(), sizeof h->version);
    return osd_put_header();
}
/* Overwrite every block that ever held user data, read it back to be sure, then make a new filesystem. */
int osd_wipe_data(volatile u64 *plan) {
    oshdr_t *h = &g_os.h; sfs_t *s = g_os.data ? g_os.data : sfs_mount(g_os.dev, h->data_lba, h->data_blocks);
    u32 n = s ? s->high : MIN(h->data_blocks, 16384u); n = MIN(MAX(n, 16u), h->data_blocks); sfs_unmount(s); g_os.data = NULL;
    *plan = (u64)n * 4096 * 2 + 65536; int r = wipe(g_os.dev, h->data_lba, n, NULL);
    kprintf("factory reset: %u KB overwritten and read back, %s\n", n * 4, r ? "FAILED" : "all empty"); if (r) return E_IO;
    r = sfs_format(g_os.dev, h->data_lba, h->data_blocks); if (r) return E_IO;
    sfs_t *u = sfs_mount(g_os.dev, h->data_lba, h->data_blocks); if (!u) return E_IO;
    static const char *const dirs[] = { "notes", "download", "app", "user" };
    sfs_begin(u); for (int i = 0; i < ARRAY_LEN(dirs); i++) sfs_mkdir(u, dirs[i]);
    r = sfs_commit(u); sfs_unmount(u); h->flags |= OSF_FRESH; return r ? r : osd_put_header();
}

/* ---- verified boot ---- */
int osd_mount(void) {
    if (!g_os.sys) g_os.sys = sfs_mount(g_os.dev, g_os.h.sys_lba, g_os.h.sys_blocks);
    if (!g_os.data) g_os.data = sfs_mount(g_os.dev, g_os.h.data_lba, g_os.h.data_blocks);
    return g_os.sys && g_os.data ? 0 : E_IO;
}
bool osd_verify(char *why, int cap) {
    if (!hdr_ok(&g_os.h)) { snprintf(why, cap, "OSDrive header damaged"); return false; }
    if (osd_mount()) { snprintf(why, cap, "%s partition damaged", g_os.sys ? "data" : "system"); return false; }
    u8 dg[32]; osd_digest(g_os.sys, dg);
    if (memcmp(dg, g_os.h.sys_digest, 32)) { snprintf(why, cap, "system files were changed"); return false; }
    for (int i = 0; i < g_os.sys->nn; i++) {
        if (sfs_verify_file(g_os.sys, &g_os.sys->n[i])) { snprintf(why, cap, "damaged: /system/%s", g_os.sys->n[i].path); return false; }
    }
    return true;
}
