/* WebP pictures, read with libwebp's decoder; of moving ones the first picture. */
#include "gfx.h"
#include "../../third_party/webp/src/webp/decode.h"
static bitmap_t *still(const u8 *d, u32 n) {
    WebPDecoderConfig *c = kzalloc(sizeof *c); bitmap_t *b = NULL; if (!c) return NULL; if (!WebPInitDecoderConfig(c) || WebPGetFeatures(d, n, &c->input) != VP8_STATUS_OK || c->input.has_animation || c->input.width < 1 || c->input.height < 1) goto out; b = bmp_new(c->input.width, c->input.height); if (!b) goto out;
    c->output.colorspace = MODE_bgrA; c->output.is_external_memory = 1; c->output.u.RGBA.rgba = (u8 *)b->px; c->output.u.RGBA.stride = b->stride * 4; c->output.u.RGBA.size = (size_t)b->stride * 4 * (size_t)b->h; b->opaque = !c->input.has_alpha; VP8StatusCode r = WebPDecode(d, n, c); if (r != VP8_STATUS_OK && r != VP8_STATUS_NOT_ENOUGH_DATA) { bmp_free(b); b = NULL; } WebPFreeDecBuffer(&c->output);
out: kfree(c); return b;
}
static u32 le32(const u8 *p) { return p[0] | p[1] << 8 | p[2] << 16 | (u32)p[3] << 24; } static int le24(const u8 *p) { return p[0] | p[1] << 8 | p[2] << 16; }
bitmap_t *webp_decode(const u8 *d, u32 n) {
    if (n < 30 || memcmp(d, "RIFF", 4) || memcmp(d + 8, "WEBP", 4)) return NULL; if (memcmp(d + 12, "VP8X", 4) || !(d[20] & 2)) return still(d, n); int W = le24(d + 24) + 1, H = le24(d + 27) + 1;
    for (u32 at = 12; at + 8 <= n;) { u32 l = le32(d + at + 4); if (l > n - at - 8) return NULL; if (!memcmp(d + at, "ANMF", 4) && l > 24) { const u8 *p = d + at + 8; int x = le24(p) * 2, y = le24(p + 3) * 2, w = le24(p + 6) + 1, h = le24(p + 9) + 1; u32 m = l - 16; u8 *o = kzalloc(30 + m); if (!o) return NULL; memcpy(o, "RIFF", 4); u32 sz = 22 + m; for (int i = 0; i < 4; i++) o[4 + i] = (u8)(sz >> 8 * i); memcpy(o + 8, "WEBPVP8X", 8); o[16] = 10; o[20] = !memcmp(p + 16, "ALPH", 4) ? 0x10 : 0; for (int i = 0; i < 3; i++) { o[24 + i] = (u8)((w - 1) >> 8 * i); o[27 + i] = (u8)((h - 1) >> 8 * i); } memcpy(o + 30, p + 16, m); bitmap_t *f = still(o, 30 + m); kfree(o); if (!f || (f->w == W && f->h == H)) return f; bitmap_t *b = W <= 16384 && H <= 16384 ? bmp_new(W, H) : NULL; if (b) { gc_t g = gc_for(b); gfx_blit(&g, f, x, y, 256); } bmp_free(f); return b; } at += 8 + l + (l & 1); } return NULL;
}
