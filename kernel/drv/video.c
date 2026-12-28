/* Display output. On virtual machines the Bochs/VirtualBox "DISPI" registers give a portrait mode, so the
 * VM window itself is phone-shaped from the first moment; other machines use the video BIOS (VBE) or the
 * framebuffer EFI starts with, and the phone screen is centred in it. */
#include "drv.h"
video_t g_vid;

static void dispi_w(u16 i, u16 v) { outw(0x1CE, i); outw(0x1CF, v); }
static u16  dispi_r(u16 i) { outw(0x1CE, i); return inw(0x1CF); }

void video_init(void) {
    static const struct { u16 vid, did; int bar; } vga[] = { { 0x80EE, 0xBEEF, 0 }, { 0x1234, 0x1111, 0 }, { 0x15AD, 0x0405, 1 }, { 0x1B36, 0x0100, 0 }, { 0x1AF4, 0x1050, 0 } };
    u32 lfb = 0;
    if ((g_mb.flags & (1 << 12)) && g_mb.fb_type == 1 && g_mb.fb_addr < 0xFFFFFFFFull && g_mb.fb_bpp >= 24) {
        lfb = (u32)g_mb.fb_addr; g_vid.pitch = g_mb.fb_pitch; g_vid.pw = g_mb.fb_width; g_vid.ph = g_mb.fb_height; g_vid.bpp = g_mb.fb_bpp;
    }
    for (int i = 0; i < ARRAY_LEN(vga); i++) {
        pci_t *p = pci_find(vga[i].vid, vga[i].did);
        if (!p) continue;
        pci_enable(p);
        dispi_w(0, 0xB0C4); u16 id = dispi_r(0);
        if (id >= 0xB0C0 && id <= 0xB0C5) { g_vid.dispi = true; if (!lfb) lfb = p->bar[vga[i].bar] & ~15u; }
        break;
    }
    g_vid.lfb = (u8 *)lfb;
    if (lfb) cpu_map_wc(lfb, 16u << 20);
    kprintf("video: lfb %x %dx%dx%d pitch %u dispi %d\n", lfb, g_vid.pw, g_vid.ph, g_vid.bpp, g_vid.pitch, g_vid.dispi);
}
/* 1024x768 or 800x600 through VBE for BIOS machines without DISPI */
static bool vbe_mode(void) {
    typedef struct { char sig[4]; u16 ver; u32 oem, caps, modes; u8 rest[494]; } PACKED info_t; typedef struct { u8 a[16]; u16 pitch, w, h; u8 b[3], bpp; u8 c[14]; u32 lfb; u8 d[212]; } PACKED mode_t;
    info_t *in = (info_t *)0x9000; mode_t *mi = (mode_t *)0x9200; static const u16 want[2][2] = { { 1024, 768 }, { 800, 600 } };
    u8 a = inb(0x21), b = inb(0xA1); outb(0x21, 0xFF); outb(0xA1, 0xFF); bool ok = false;
    memcpy(in->sig, "VBE2", 4); rm_t r = { .eax = 0x4F00, .es = 0x900 }; bios_int10(&r); u16 *l = (u16 *)((in->modes >> 16) * 16 + (in->modes & 0xFFFF));
    if ((r.eax & 0xFFFF) == 0x4F && (u32)l > 0x1000 && (u32)l < 0x100000) for (int k = 0; k < 2 && !ok; k++) for (int i = 0; i < 200 && l[i] != 0xFFFF && !ok; i++) {
        u16 m = l[i]; r = (rm_t){ .eax = 0x4F01, .ecx = m, .es = 0x920 }; bios_int10(&r);
        if ((r.eax & 0xFFFF) != 0x4F || mi->w != want[k][0] || mi->h != want[k][1] || mi->bpp != 32 || !(mi->a[0] & 0x80)) continue;
        g_vid.pw = mi->w; g_vid.ph = mi->h; g_vid.bpp = 32; g_vid.pitch = mi->pitch; g_vid.lfb = (u8 *)mi->lfb; r = (rm_t){ .eax = 0x4F02, .ebx = 0x4000u | m }; bios_int10(&r); ok = (r.eax & 0xFFFF) == 0x4F;
    }
    outb(0x21, a); outb(0xA1, b); return ok;
}
void video_canvas(int w, int h) {
    if (!g_vid.dispi && !g_vid.lfb) { if (!vbe_mode()) { kprintf("video: no graphics mode found\n"); return; } cpu_map_wc((u32)g_vid.lfb, 16u << 20); }
    if (g_vid.dispi) {
        dispi_w(4, 0); dispi_w(1, (u16)w); dispi_w(2, (u16)h); dispi_w(3, 32); dispi_w(6, (u16)w); dispi_w(8, 0); dispi_w(9, 0); dispi_w(4, 0x41);
        if (dispi_r(1) == w && dispi_r(2) == h) {
            int vw = dispi_r(6); if (vw < w) vw = w;
            g_vid.pw = w; g_vid.ph = h; g_vid.bpp = 32; g_vid.pitch = (u32)vw * 4;
        } else kprintf("video: mode %dx%d refused\n", w, h);
    }
    g_vid.cw = MIN(w, g_vid.pw); g_vid.ch = MIN(h, g_vid.ph);
    g_vid.ox = (g_vid.pw - g_vid.cw) / 2; g_vid.oy = (g_vid.ph - g_vid.ch) / 2;
    if (g_vid.lfb) for (int y = 0; y < g_vid.ph; y++) memset(g_vid.lfb + y * g_vid.pitch, 0, (u32)g_vid.pw * g_vid.bpp / 8);
}
void video_present(const u32 *px, int stride, int y0, int y1) {
    if (!g_vid.lfb) return;
    y0 = MAX(y0, 0); y1 = MIN(y1, g_vid.ch);
    for (int y = y0; y < y1; y++) {
        const u32 *s = px + y * stride; u8 *d = g_vid.lfb + (y + g_vid.oy) * g_vid.pitch + g_vid.ox * g_vid.bpp / 8;
        if (g_vid.bpp == 32) memcpy(d, s, (u32)g_vid.cw * 4);
        else for (int x = 0; x < g_vid.cw; x++, d += 3) { u32 c = s[x]; d[0] = (u8)c; d[1] = (u8)(c >> 8); d[2] = (u8)(c >> 16); }
    }
}
