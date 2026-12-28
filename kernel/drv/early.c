/* The unloaded screen. Before the system check has passed there is only this: the phone-shaped
 * framebuffer and the 8x16 font stored in the video card's ROM. No smooth fonts, no interface code. */
#include "drv.h"
#include "font8x16.h"

static const u8 *rom;                                                   /* 256 glyphs, 16 bytes each */
static char logl[64][60]; static int logn;

void raw_init(void) {
    bool efi = (g_mb.flags & (1 << 12)) && g_mb.fb_type == 1;
    if (!efi) {                                                         /* ask the video BIOS where its font is */
        u8 a = inb(0x21), b = inb(0xA1); outb(0x21, 0xFF); outb(0xA1, 0xFF); rm_t r = { .eax = 0x1130, .ebx = 0x0600 }; bios_int10(&r); outb(0x21, a); outb(0xA1, b);
        u32 p = r.es * 16u + (r.ebp & 0xFFFF); const u8 *f = (const u8 *)p; int ink = 0;
        if (p >= 0x1000 && p < 0x100000) for (int i = 0; i < 16; i++) ink += f['A' * 16 + i] != 0;
        if (ink >= 7 && ink <= 14) rom = f;
        kprintf("early screen: %s\n", rom ? "font from the video card ROM" : "no ROM font, using the built-in pixels"); if (rom) kprintf("early screen: ROM font at %x\n", p);
    } else kprintf("early screen: EFI has no video ROM font, using the built-in pixels\n");
}
static void px(int x, int y, int w, int h, u32 c) {
    if (!g_vid.lfb) return;
    for (int yy = MAX(y, 0); yy < MIN(y + h, g_vid.ch); yy++) for (int xx = MAX(x, 0); xx < MIN(x + w, g_vid.cw); xx++) {
        u8 *d = g_vid.lfb + (yy + g_vid.oy) * g_vid.pitch + (xx + g_vid.ox) * g_vid.bpp / 8; if (g_vid.bpp == 32) *(u32 *)d = c; else { d[0] = (u8)c; d[1] = (u8)(c >> 8); d[2] = (u8)(c >> 16); }
    }
}
void raw_clear(void) { px(0, 0, g_vid.cw, g_vid.ch, 0); logn = 0; }
void raw_fill(int x, int y, int w, int h, u32 c) { px(x, y, w, h, c); }
void raw_text(int x, int y, int k, u32 c, const char *s) {              /* k: whole-number size, 1 = 8x16 pixels */
    if (g_text_trace) kprintf("[t] %d %d %d %s\n", x, y + 8 * k, (int)strlen(s) * 8 * k, s);
    for (; *s; s++, x += 8 * k) {
        u8 ch = (u8)*s; const u8 *g = rom ? rom + ch * 16 : ch >= 32 && ch < 127 ? font8x16[ch - 32] : NULL; if (!g) continue;
        for (int r = 0; r < 16; r++) for (int b = 0; b < 8; b++) if (g[r] >> (7 - b) & 1) px(x + b * k, y + r * k, k, k, c);
    }
}
int raw_para(int x, int y, int w, int k, u32 c, const char *s) {        /* wraps at words; returns the y below */
    int cols = MIN(w / (8 * k), 60);
    while (*s) {
        int n = strlen(s); if (n > cols) { n = cols; while (n > 0 && s[n] != ' ') n--; if (!n) n = cols; }
        char b[64]; memcpy(b, s, n); b[n] = 0; raw_text(x, y, k, c, b); y += 18 * k; s += n; while (*s == ' ') s++;
    }
    return y;
}
/* the <!> sign as a 16x16 pixel picture */
void raw_warn(int x, int y, int k) {
    static const u16 art[16] = { 0x0180, 0x03C0, 0x07E0, 0x0FF0, 0x1E78, 0x3E7C, 0x7E7E, 0xFE7F, 0xFE7F, 0x7E7E, 0x3FFC, 0x1E78, 0x0E70, 0x07E0, 0x03C0, 0x0180 };
    for (int r = 0; r < 16; r++) for (int b = 0; b < 16; b++) if (art[r] >> (15 - b) & 1) px(x + b * k, y + r * k, k, k, 0xFFC21A);
}
void raw_log(const char *s) {                                           /* console: newest line at the bottom */
    int rows = (g_vid.ch - 16) / 16; rows = MIN(rows, 60); strlcpy(logl[logn++ % 64], s, 60);
    if (logn <= rows) { raw_text(4, 8 + (logn - 1) * 16, 1, 0xC8C8C8, logl[(logn - 1) % 64]); return; }
    px(0, 0, g_vid.cw, g_vid.ch, 0); for (int i = 0; i < rows; i++) raw_text(4, 8 + i * 16, 1, 0xC8C8C8, logl[(logn - rows + i) % 64]);
}
