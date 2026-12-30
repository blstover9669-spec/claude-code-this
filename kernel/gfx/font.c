/* TrueType: cmap, metrics, outlines and a cache of rendered glyphs. */
#include "font.h"

font_t *F_REG, *F_BOLD, *F_MONO;
static mutex_t lock;


font_t *font_load(const u8 *d, u32 len) {
    static int ids; u32 tab[8] = {0}, sz[8] = {0}; static const char *const tags[] = { "head", "hhea", "maxp", "hmtx", "cmap", "loca", "glyf", "CFF " };
    if (len < 12) return NULL;
    u32 base = 0; if (!memcmp(d, "ttcf", 4)) base = u32be(d + 12);
    if (base > len || base + 12 > len) return NULL;
    int n = (int)u16be(d + base + 4); u32 os2 = 0;
    for (int i = 0; i < n; i++) { u32 at = base + 12 + 16 * (u32)i; if (at + 16 > len) return NULL; const u8 *r = d + at; u32 o = u32be(r + 8), l = u32be(r + 12); if (o > len || l > len - o) continue; for (int k = 0; k < 8; k++) if (!memcmp(r, tags[k], 4)) { tab[k] = o; sz[k] = l; } if (!memcmp(r, "OS/2", 4) && l >= 78) os2 = o | (l >= 88 ? 0x80000000u : 0); }
    if (sz[0] < 54 || sz[1] < 36 || sz[2] < 6 || !sz[3] || sz[4] < 4) return NULL; bool tt = tab[5] && tab[6]; if (!tt && !tab[7]) return NULL;
    font_t *f = kzalloc(sizeof *f); if (!f) return NULL;
    f->d = d; f->len = len; f->id = ++ids; f->upem = (int)u16be(d + tab[0] + 18); f->longloca = u16be(d + tab[0] + 50);
    f->asc = s16be(d + tab[1] + 4); f->desc = s16be(d + tab[1] + 6); f->gap = s16be(d + tab[1] + 8); f->nhm = (int)MIN(u16be(d + tab[1] + 34), sz[3] / 4); f->nglyph = (int)u16be(d + tab[2] + 4);
    float up = f->upem ? (float)f->upem : 1; f->avg = .5f; f->xh = .5f; f->wide = (s16be(d + tab[0] + 40) - s16be(d + tab[0] + 36)) / up; if (os2) { u32 o = os2 & 0x7FFFFFFF; f->avg = s16be(d + o + 2) / up; if (os2 >> 31 && u16be(d + o) >= 2 && s16be(d + o + 86) > 0) f->xh = s16be(d + o + 86) / up; bool typo = u16be(d + o + 62) & 128, none = !f->asc && !f->desc; if (typo || none) { f->asc = s16be(d + o + 68); f->desc = s16be(d + o + 70); f->gap = s16be(d + o + 72); if (none && !f->asc && !f->desc) { f->asc = (int)u16be(d + o + 74); f->desc = -(int)u16be(d + o + 76); } } }
    f->hmtx = tab[3]; f->loca = tab[5]; f->glyf = tab[6]; if (tt) f->nglyph = MIN(f->nglyph, (int)(sz[5] / (f->longloca ? 4 : 2)) - 1);
    u32 ct = tab[4], cl = sz[4]; int ns = (int)u16be(d + ct + 2); if (4 + 8 * (u32)ns > cl) ns = 0;
    for (int i = 0; i < ns; i++) {
        const u8 *r = d + ct + 4 + 8 * i; u32 o = u32be(r + 4); if (o > cl || cl - o < 16) continue; o += ct; u32 fm = u16be(d + o); bool sy = u16be(r) == 3 && !u16be(r + 2);
        if (fm == 12 && u32be(d + o + 12) <= (ct + cl - o - 16) / 12) { f->cmap = o; f->fmt12 = true; f->sym = false; break; } if (fm == 4 && 16 + 4 * (u32)u16be(d + o + 6) <= ct + cl - o) { f->cmap = o; f->sym = sy; }
    }
    if (!f->cmap || !f->upem || f->nhm < 1 || f->nglyph < 1 || (!tt && !cff_open(f, d + tab[7], sz[7]))) { kfree(f->ls); kfree(f); return NULL; }
    return f;
}
int font_gid(const font_t *f, u32 c) {
    if (c & LIG) return (int)(c & 0xFFFF); const u8 *t = f->d + f->cmap;
    if (f->fmt12) {
        int lo = 0, hi = (int)u32be(t + 12) - 1;
        while (lo <= hi) { int m = (lo + hi) / 2; const u8 *g = t + 16 + 12 * m; if (c < u32be(g)) hi = m - 1; else if (c > u32be(g + 4)) lo = m + 1; else return (int)(u32be(g + 8) + c - u32be(g)); }
        return 0;
    }
    if (c > 0xFFFF) return 0;
    int sc = (int)u16be(t + 6) / 2; const u8 *end = t + 14, *st = end + 2 * sc + 2, *dl = st + 2 * sc, *ro = dl + 2 * sc; int lo = 0, hi = sc - 1; while (lo < hi) { int m = (lo + hi) / 2; if (c <= u16be(end + 2 * m)) hi = m; else lo = m + 1; }
    if (lo < sc && c <= u16be(end + 2 * lo) && c >= u16be(st + 2 * lo)) {
        u32 s = u16be(st + 2 * lo), r = u16be(ro + 2 * lo); if (!r) return (int)((c + u16be(dl + 2 * lo)) & 0xFFFF);
        const u8 *g = ro + 2 * lo + r + 2 * (c - s); if (g + 2 > f->d + f->len) return 0;
        u32 v = u16be(g); if (v) return (int)((v + u16be(dl + 2 * lo)) & 0xFFFF);
    }
    return f->sym && c < 256 ? font_gid(f, 0xF000 + c) : 0;                             /* fonts of signs keep them there */
}
#define gid font_gid
static float adv(font_t *f, int g) { float w = (float)u16be(f->d + f->hmtx + 4 * MIN(g, f->nhm - 1)); return f->moved ? MAX(w + vary_width(f, g), 0) : w; }

/* ---- characters the font does not have come from others, read when first needed ---- */
extern int vfs_read(const char *path, void **buf, u32 *len);
static font_t *open_font(const char *file) { char p[80]; void *d; u32 n; snprintf(p, sizeof p, "/system/fonts/%s", file); if (vfs_read(p, &d, &n)) return NULL; font_t *f = font_load(d, n); if (!f) kfree(d); return f; }
static font_t *face_[7], *back_[4]; static bool tried[7], btried[4]; static u8 *emo; static u32 emo_n; static bool emo_tried;
font_t *font_face(int fam, int weight, bool italic) {
    static const char *const N[7] = { "Roboto-Regular.ttf", "Roboto-Medium.ttf", "Roboto-Bold.ttf", "Roboto-Italic.ttf", "Roboto-BoldItalic.ttf", "NotoSerif-Regular.ttf", "NotoSerif-Bold.ttf" }; if (fam == FAM_MONO) return F_MONO; int i = fam == FAM_SERIF ? weight >= 600 ? 6 : 5 : italic ? weight >= 600 ? 4 : 3 : weight >= 600 ? 2 : weight >= 500 ? 1 : 0; if (!tried[i]) { mutex_lock(&lock); if (!tried[i]) { face_[i] = open_font(N[i]); if (face_[i]) face_[i]->ital = i == 3 || i == 4; tried[i] = true; } mutex_unlock(&lock); } return face_[i] ? face_[i] : weight >= 600 ? F_BOLD : F_REG;
}
bool font_italic(const font_t *f) { return f->ital; }
static font_t *backup(u32 cp, int *g) { static const char *const N[4] = { "Roboto-Regular.ttf", "DejaVuSans.ttf", "NotoSansThai-Regular.ttf", "DroidSansFallbackFull.ttf" }; if (cp < 0xA0 || (cp >= 0xE000 && cp < 0xF900) || cp > 0x2FFFF) return NULL; for (int i = 0; i < 4; i++) { if (i == 2 && (cp < 0xE00 || cp > 0xE7F)) continue; if (i == 3 && cp < 0x1100) continue; if (!btried[i]) { mutex_lock(&lock); if (!btried[i]) { back_[i] = i ? open_font(N[i]) : font_face(FAM_SANS, 400, false); btried[i] = true; } mutex_unlock(&lock); } if (back_[i] && (*g = gid(back_[i], cp))) return back_[i]; } return NULL; }
/* emoji are small pictures (tools/mkemoji.py); a "character" with bit 31 is one of them */
enum { EMO = 0x80000000u };
static const u8 *emoji(u32 cp, bool *own) {
    if (!emo_tried) { mutex_lock(&lock); if (!emo_tried) { void *d; u32 n; if (!vfs_read("/system/fonts/emoji.bin", &d, &n) && n > 8 && !memcmp(d, "EMO1", 4)) { emo = d; emo_n = ((u32 *)d)[1]; } emo_tried = true; } mutex_unlock(&lock); }
    if (!emo) return NULL; int lo = 0, hi = (int)emo_n - 1; while (lo <= hi) { int m = (lo + hi) / 2; const u32 *e = (const u32 *)(emo + 8) + 3 * m; if (e[0] == cp) { *own = e[2] >> 31; return (const u8 *)e; } if (e[0] < cp) lo = m + 1; else hi = m - 1; } return NULL;
}
static bool maybe(u32 c) { return (c >= 0x203C && c < 0x3300 && !(c >= 0x2C00 && c < 0x3000)) || (c >= 0x1F000 && c < 0x1FC00); }
static u32 next_cp(const char **s, const char *e) {                                       /* next character; what only changes how an emoji looks is swallowed */
    u32 c = (u32)utf8_next(s, e); if (c < 0x200B) return c; if (c == 0xFE0F || c == 0xFE0E || c == 0x200B || c == 0x200C || c == 0x200D || c == 0xFEFF || c == 0x2060) return 1; if (!maybe(c)) return c; const char *q = *s; u32 n = q < e ? (u32)utf8_next(&q, e) : 0; bool own = false;
    if (c >= 0x1F1E6 && c <= 0x1F1FF && n >= 0x1F1E6 && n <= 0x1F1FF) { u32 k = 0xF1000000u + (c - 0x1F1E6) * 26 + n - 0x1F1E6; if (emoji(k, &own)) { *s = q; return k; } } if (!emoji(c, &own) || (!own && n != 0xFE0F)) return c;
    while (n == 0xFE0F || (n >= 0x1F3FB && n <= 0x1F3FF) || n == 0x200D || (n >= 0xE0020 && n <= 0xE007F)) { *s = q; if (n == 0x200D && q < e) { const char *r = q; u32 z = (u32)utf8_next(&r, e); if (maybe(z) || z == 0x2640 || z == 0x2642 || z == 0x2764) *s = q = r; } n = q < e ? (u32)utf8_next(&q, e) : 0; } return c | EMO;
}
static bool covers(const part_t *p, u32 c) { if (!p->nr) return true; for (int i = 0; i < p->nr; i++) if (c >= p->range[2 * i] && c <= p->range[2 * i + 1]) return true; return false; }
static font_t *owner(font_t *f, u32 cp, int *g) {                                       /* the font a character is taken from, and its sign there */
    if (f->np) { if ((cp & (LIG | EMO)) == LIG) { int i = (int)(cp >> 16 & 0x3FFF); font_t *o = i < f->np ? f->part[i].f : NULL; *g = o ? (int)(cp & 0xFFFF) : 0; return o ? o : f->fall; } for (int i = f->np - 1; i >= 0; i--) { part_t *p = &f->part[i]; if (!covers(p, cp)) continue; if (!p->f) { p->want = true; continue; } int k = gid(p->f, cp); if (k) { *g = k; return p->f; } } return owner(f->fall, cp, g); } *g = gid(f, cp); if (*g || cp < 0xA0) return f; int b = 0; font_t *o = backup(cp, &b); if (o) { *g = b; return o; } return f; }

/* the next letter of a family from the web: letters may melt into one sign, or move closer to the one before (k, in letter sizes) */
typedef struct { font_t *f; int g; } last_t;
static float closer(const font_t *f, int a, int b, u32 c) { static struct { u32 ab; int id; float k; } memo[1024]; int sc = c >= 0x400 && c < 0x530 ? 2 : (c >= 0x370 && c < 0x400) || (c >= 0x1F00 && c < 0x2000) ? 4 : 1; u32 ab = (u32)a << 16 | (u32)b, h = (ab * 2654435761u ^ (u32)(f->id * 8 + sc) * 40503u) >> 22; if (memo[h].ab == ab && memo[h].id == f->id * 8 + sc) return memo[h].k; float k = (float)font_kern(f, a, b, sc) / f->upem; u32 fl = irq_save(); memo[h].ab = ab; memo[h].id = f->id * 8 + sc; memo[h].k = k; irq_restore(fl); return k; }
static u32 next_ch(font_t *f, const char **s, const char *e, last_t *l, float *k) {
    u32 c = next_cp(s, e); *k = 0; if (!f->np || c < 32 || c & EMO) { l->f = NULL; return c; } int g; font_t *o = owner(f, c, &g); u32 c0 = c; if (o->nsub && g) { int m = font_ligature(o, g, s, e); if (m) for (int i = 0; i < f->np; i++) if (f->part[i].f == o) { c = LIG | (u32)i << 16 | (u32)m; g = m; break; } } if (l->f == o && g && (o->npos || o->kern)) *k = closer(o, l->g, g, c0); l->f = o; l->g = g; return c;
}

/* outline in pixels, y down, appended with offset */
static void outline(font_t *f, int g, float k, float a, float b, float c, float d, float ox, float oy, path_t *o, int depth) {
    if (g < 0 || g >= f->nglyph || depth > 5) return; if (f->cff) { cff_outline(f, g, k, ox, oy, o); return; }
    const u8 *l = f->d + f->loca; u32 s = f->longloca ? u32be(l + 4 * g) : u16be(l + 2 * g) * 2, e = f->longloca ? u32be(l + 4 * g + 4) : u16be(l + 2 * g + 2) * 2;
    if (e <= s || e - s < 12 || e > f->len || f->glyf + e > f->len) return;
    const u8 *p = f->d + f->glyf + s, *pe = f->d + f->glyf + e; int nc = s16be(p); p += 10;
    if (nc < 0) {
        i16 off[64][2]; int cn = 0, ci_ = 0; if (f->moved) { memset(off, 0, sizeof off); const u8 *q = p; u32 z; do { if (pe - q < 6) return; z = u16be(q); if (cn < 64 && z & 2) { if (z & 1 && pe - q >= 8) { off[cn][0] = (i16)s16be(q + 4); off[cn][1] = (i16)s16be(q + 6); } else { off[cn][0] = (i8)q[4]; off[cn][1] = (i8)q[5]; } } cn++; q += 4 + (z & 1 ? 4 : 2) + (z & 8 ? 2 : z & 0x40 ? 4 : z & 0x80 ? 8 : 0); } while (z & 0x20 && cn < 64); vary_points(f, g, &off[0][0], cn, NULL, 0, NULL); }
        u32 fl; do {
            if (pe - p < 6) return; fl = u16be(p); if (pe - p < 4 + (fl & 1 ? 4 : 2) + (fl & 8 ? 2 : fl & 0x40 ? 4 : fl & 0x80 ? 8 : 0)) return; int gi = (int)u16be(p + 2); p += 4; float dx, dy, m0 = 1, m1 = 0, m2 = 0, m3 = 1;
            if (fl & 1) { dx = (float)s16be(p); dy = (float)s16be(p + 2); p += 4; } else { dx = (float)(i8)p[0]; dy = (float)(i8)p[1]; p += 2; }
            if (!(fl & 2)) dx = dy = 0; else if (f->moved && ci_ < 64) { dx = off[ci_][0]; dy = off[ci_][1]; } ci_++;
            if (fl & 8) { m0 = m3 = s16be(p) / 16384.0f; p += 2; } else if (fl & 0x40) { m0 = s16be(p) / 16384.0f; m3 = s16be(p + 2) / 16384.0f; p += 4; }
            else if (fl & 0x80) { m0 = s16be(p) / 16384.0f; m1 = s16be(p + 2) / 16384.0f; m2 = s16be(p + 4) / 16384.0f; m3 = s16be(p + 6) / 16384.0f; p += 8; }
            outline(f, gi, k, a * m0 + c * m1, b * m0 + d * m1, a * m2 + c * m3, b * m2 + d * m3, ox + k * (a * dx + c * dy), oy - k * (b * dx + d * dy), o, depth + 1);
        } while ((fl & 0x20) && p + 4 <= pe);
        return;
    }
    if (pe - p < 2 * nc + 2) return; const u8 *ends = p; int np = nc ? (int)u16be(p + 2 * nc - 2) + 1 : 0; p += 2 * nc; if ((u32)(pe - p) < 2 + u16be(p)) return; p += 2 + u16be(p);
    if (np <= 0 || np > 20000) return;
    u8 *fg = kmalloc(np); i16 *xy = kmalloc(np * 4); if (!fg || !xy) goto out;
    for (int i = 0; i < np;) { if (p >= pe) goto out; u8 v = *p++; fg[i++] = v; if (v & 8 && p < pe) for (int r = *p++; r && i < np; r--) fg[i++] = v; }
    for (int ax = 0; ax < 2; ax++) { int v = 0; for (int i = 0; i < np; i++) { int sh = ax ? 4 : 2, sm = ax ? 0x20 : 0x10; if (p + (fg[i] & sh ? 1 : fg[i] & sm ? 0 : 2) > pe) goto out; if (fg[i] & sh) { int q = *p++; v += fg[i] & sm ? q : -q; } else if (!(fg[i] & sm)) { v += s16be(p); p += 2; } xy[2 * i + ax] = (i16)v; } if (p > pe + 1) goto out; } if (f->moved) vary_points(f, g, xy, np, ends, nc, NULL);
#define PX(i) (ox + k * (a * xy[2 * (i)] + c * xy[2 * (i) + 1]))
#define PY(i) (oy - k * (b * xy[2 * (i)] + d * xy[2 * (i) + 1]))
    for (int ci = 0, st = 0; ci < nc; ci++) {
        int en = (int)u16be(ends + 2 * ci), n = en - st + 1; if (n < 2 || en >= np) { st = en + 1; continue; }
        float sx, sy; int i0 = 0;
        if (fg[st] & 1) { sx = PX(st); sy = PY(st); i0 = 1; } else if (fg[en] & 1) { sx = PX(en); sy = PY(en); } else { sx = (PX(st) + PX(en)) / 2; sy = (PY(st) + PY(en)) / 2; }
        path_move(o, sx, sy); bool hc = false; float cx = 0, cy = 0;
        for (int i = i0; i < n; i++) {
            int q = st + i; float x = PX(q), y = PY(q);
            if (fg[q] & 1) { if (hc) path_quad(o, cx, cy, x, y); else path_line(o, x, y); hc = false; }
            else { if (hc) path_quad(o, cx, cy, (cx + x) / 2, (cy + y) / 2); cx = x; cy = y; hc = true; }
        }
        if (hc) path_quad(o, cx, cy, sx, sy);
        path_close(o); st = en + 1;
    }
out:
    kfree(fg); kfree(xy);
}

/* ---- glyph cache ---- */
typedef struct glyph { struct glyph *next; u32 key, key2; i16 x, y, w, h; float adv; u8 *a; bitmap_t *pic; } glyph_t;
static glyph_t *cache[1024]; static u32 cache_bytes;
static void cache_flush(void) { for (int i = 0; i < 1024; i++) while (cache[i]) { glyph_t *g = cache[i]; cache[i] = g->next; kfree(g->a); bmp_free(g->pic); kfree(g); } cache_bytes = 0; }
static glyph_t *glyph(font_t *f, u32 cp, int size4, int phase) {
    if (cp & EMO) phase = 0; u32 k1 = cp ^ (u32)phase << 24, k2 = (u32)size4 | (cp & EMO ? 0 : (u32)f->id << 16), h = (k1 * 2654435761u ^ k2 * 40503u) >> 22;
    for (glyph_t *g = cache[h]; g; g = g->next) if (g->key == k1 && g->key2 == k2) return g;
    if (cache_bytes > 3u << 20) cache_flush();
    glyph_t *g = kzalloc(sizeof *g); if (!g) return NULL;
    g->key = k1; g->key2 = k2; if (cp & EMO) {
        bool own; const u32 *e = (const u32 *)emoji(cp >= 0xF0000000u ? cp : cp & ~EMO, &own); bitmap_t *b = e ? img_decode(emo + e[1], e[2] & 0x7FFFFFFF) : NULL; float z = size4 / 4.0f; g->adv = z * 1.245f; if (b) { int w = MAX((int)(z * 1.19f + .5f), 1), hh = MAX(w * 60 / 64, 1); g->pic = img_scale(b, w, hh); bmp_free(b); g->x = (i16)(z * .03f); g->y = (i16)-(int)(z * .92f + .5f); g->w = (i16)w; g->h = (i16)hh; cache_bytes += w * hh * 4 + 64; } g->next = cache[h]; cache[h] = g; return g; }
    int gi; f = owner(f, cp, &gi); float k = size4 / 4.0f / f->upem; g->adv = adv(f, gi) * k;
    path_t p; path_init(&p); if (gi || cp < 0xE000 || cp >= 0xF900) outline(f, gi, k, 1, 0, 0, 1, phase / 4.0f, 0, &p, 0);      /* signs of icon fonts that are not here: nothing rather than a box */
    if (p.n) {
        float x0 = 1e9f, y0 = 1e9f, x1 = -1e9f, y1 = -1e9f; for (int i = 0; i < p.n; i++) { x0 = MIN(x0, p.p[i].x); x1 = MAX(x1, p.p[i].x); y0 = MIN(y0, p.p[i].y); y1 = MAX(y1, p.p[i].y); }
        int ix = (int)floorf(x0), iy = (int)floorf(y0), w = (int)ceilf(x1) - ix, hh = (int)ceilf(y1) - iy;
        bitmap_t *b = bmp_new(w, hh);
        if (b) {
            gc_t gc = gc_for(b); gc.ox = -ix; gc.oy = -iy; paint_t w1 = solid(0xFFFFFFFF); gfx_fill(&gc, &p, &w1, false);
            g->a = kmalloc(w * hh);
            if (g->a) { for (int i = 0; i < w * hh; i++) { int v = b->px[i] >> 24; g->a[i] = (u8)MIN(255, v + v * (255 - v) / 1400); } g->x = (i16)ix; g->y = (i16)iy; g->w = (i16)w; g->h = (i16)hh; cache_bytes += w * hh + 64; }
            bmp_free(b);
        }
    }
    path_free(&p); g->next = cache[h]; cache[h] = g;
    return g;
}
static float em(font_t *f, u32 cp) {                                                      /* width of a character at size 1 */
    static struct { u32 cp; int id; float a; } memo[1024]; if (cp < 32) return cp == '\t' ? em(f, ' ') : 0; if (cp & EMO) return 1.245f; u32 h = (cp ^ cp >> 7 ^ (u32)f->id * 149) & 1023; if (memo[h].cp == cp && memo[h].id == f->id) return memo[h].a; int g; font_t *o = owner(f, cp, &g); float a = adv(o, g) / o->upem; u32 fl = irq_save(); memo[h].cp = cp; memo[h].id = f->id; memo[h].a = a; irq_restore(fl); return a;
}
static float advance(font_t *f, u32 cp, float size) { return em(f, cp) * size; }
float text_w(font_t *f, float size, const char *s, int len) {
    if (!s) return 0;
    const char *e = s + (len < 0 ? (int)strlen(s) : len); float w = 0; if (f->np) { last_t l = {0}; float k; while (s < e) { u32 c = next_ch(f, &s, e, &l, &k); w += k; if (c >= 32) w += em(f, c); else if (c == '\t') w += em(f, ' '); } return w * size; } while (s < e) { u32 c = (u8)*s; if (c < 0x80) s++; else c = next_cp(&s, e); if (c >= 32) w += em(f, c); else if (c == '\t') w += em(f, ' '); } return w * size;
}
void text_path(font_t *f, float size, float x, float y, const char *s, int len, path_t *o) {
    const char *e = s + (len < 0 ? (int)strlen(s) : len); last_t l = {0}; float k;
    while (s < e) { u32 c = next_ch(f, &s, e, &l, &k); if (c < 32) continue; x += k * size; if (!(c & EMO)) { int g; font_t *w = owner(f, c, &g); if (g || c < 0xE000 || c >= 0xF900) outline(w, g, size / w->upem, 1, 0, 0, 1, x, y, o, 0); } x += em(f, c) * size; }
}
bool g_text_trace;                                                                      /* automated tests: list the text on screen */
void text_at(gc_t *g, font_t *f, float size, float x, float y, const char *s, int len, u32 c) {
    if (!s || !f || f->hide) return;
    if (g_text_trace && *s) { int tx = (int)x + g->ox, ty = (int)y + g->oy, n = len < 0 ? (int)strlen(s) : len; if (ty > g->cy0 && ty - size * 0.7f < g->cy1 && tx < g->cx1) kprintf("[t] %d %d %d %.*s\n", tx, (int)(ty - size * 0.35f), (int)text_w(f, size, s, len), MIN(n, 200), s); }
    if (size > 72) { path_t p; path_init(&p); text_path(f, size, x, y, s, len, &p); paint_t pt = solid(c); gfx_fill(g, &p, &pt, false); path_free(&p); return; }
    const char *e = s + (len < 0 ? (int)strlen(s) : len); int s4 = (int)(size * 4 + 0.5f), by = (int)floorf(y + 0.5f) + g->oy; x += g->ox;
    if (by + size < g->cy0 || by - size * 1.5f > g->cy1) return;
    u32 al = (c >> 24) * g->alpha >> 8, cr = c >> 16 & 255, cg = c >> 8 & 255, cb = c & 255; if (!al) return;
    last_t last = {0}; float kn; mutex_lock(&lock);
    while (s < e) {
        u32 cp = next_ch(f, &s, e, &last, &kn); if (cp < 32 && cp != '\t') continue; x += kn * size;
        int ix = (int)floorf(x), ph = (int)((x - ix) * 4) & 3; glyph_t *q = glyph(f, cp == '\t' ? ' ' : cp, s4, ph); if (!q) break;
        if (q->pic) { bitmap_t *sb = g->bm; (void)sb; gc_t k = *g; k.ox = k.oy = 0; k.alpha = 256; gfx_blit(&k, q->pic, ix + q->x, by + q->y, (int)(al == 255 ? 256 : al)); }
        if (q->a) {
            int gx = ix + q->x, gy = by + q->y, x0 = MAX(gx, g->cx0), x1 = MIN(gx + q->w, g->cx1), y0 = MAX(gy, g->cy0), y1 = MIN(gy + q->h, g->cy1);
            for (int yy = y0; yy < y1; yy++) {
                const u8 *a = q->a + (yy - gy) * q->w + x0 - gx; u32 *d = g->bm->px + yy * g->bm->stride + x0;
                for (int i = 0; i < x1 - x0; i++) {
                    u32 v = a[i]; if (!v) continue;
                    v = v * al / 255; u32 D = d[i], iv = 255 - v;
                    u32 da = v + (D >> 24) * iv / 255, r = (cr * v + (D >> 16 & 255) * iv) / 255, gg = (cg * v + (D >> 8 & 255) * iv) / 255, b = (cb * v + (D & 255) * iv) / 255;
                    d[i] = da << 24 | r << 16 | gg << 8 | b;
                }
            }
        }
        x += em(f, cp) * size;                                                              /* the pictures come in quarter sizes, the places are exact */
    }
    mutex_unlock(&lock);
}
static const font_t *prime(const font_t *f) { for (int i = f->np - 1; i >= 0; i--) if (covers(&f->part[i], ' ')) { if (f->part[i].f) return f->part[i].f; f->part[i].want = true; break; } return f->np ? f->fall : f; }      /* the one that says how high lines are */
bool font_own(const font_t *f) { return f->np && prime(f) != f->fall; }
void font_metrics(font_t *f_, float size, float *a, float *d, float *g) { const font_t *f = prime(f_); float k = size / f->upem; if (a) *a = f->asc * k; if (d) *d = -f->desc * k; if (g) *g = f->gap * k; }
int text_fit(font_t *f, float size, const char *s, int len, float maxw) {
    const char *b = s, *e = s + (len < 0 ? (int)strlen(s) : len); float w = 0, k; last_t l = {0};
    while (s < e) { const char *q = s; u32 c = next_ch(f, &s, e, &l, &k); w += advance(f, c, size) + k * size; if (w > maxw) return (int)(q - b); }
    return (int)(e - b);
}
void text_box(gc_t *g, font_t *f, float size, rect_t r, const char *s, int al, u32 c) {
    if (!s) return;
    float w = text_w(f, size, s, -1), as, ds; font_metrics(f, size, &as, &ds, NULL); char t[260]; int len = -1;
    if (w > r.w + 0.5f && r.w > 0) { int n = text_fit(f, size, s, -1, r.w - text_w(f, size, "\xE2\x80\xA6", -1)); n = MIN(n, 250); while (n > 0 && s[n - 1] == ' ') n--; memcpy(t, s, n); t[n] = (char)0xE2; t[n + 1] = (char)0x80; t[n + 2] = (char)0xA6; t[n + 3] = 0; s = t; w = text_w(f, size, s, -1); }
    float x = al == TA_CENTER ? r.x + (r.w - w) / 2 : al == TA_RIGHT ? r.x + r.w - w : r.x;
    text_at(g, f, size, x, r.y + (r.h + as - ds) / 2, s, len, c);
}
int text_wrap(font_t *f, float size, const char *s, int maxw, tline_t *ln, int max) {
    int n = 0; const char *b = s;
    if (!s) return 0;
    for (;;) {
        const char *nl = strchr(s, '\n'); int seg = nl ? (int)(nl - s) : (int)strlen(s);
        do {
            int fit = text_fit(f, size, s, seg, maxw); if (!fit && seg) { const char *q = s; utf8_next(&q, s + seg); fit = (int)(q - s); }
            int take = fit; if (fit < seg) { int k = fit; while (k > 0 && s[k] != ' ' && s[k - 1] != ' ' && s[k - 1] != '-' && s[k - 1] != '/') k--; if (k > 0) take = k; }
            int vis = take; while (vis > 0 && s[vis - 1] == ' ') vis--;
            if (n < max) { ln[n].start = (int)(s - b); ln[n].len = vis; } n++;
            s += take; seg -= take; while (seg && *s == ' ' && take) { s++; seg--; }
        } while (seg > 0);
        if (!nl) break;
        s = nl + 1;
    }
    return n;
}
int text_para(gc_t *g, font_t *f, float size, rect_t r, const char *s, int al, u32 c, float lead) {
    if (!s) return 0;
    float as, ds; font_metrics(f, size, &as, &ds, NULL); int lh = (int)(size * (lead > 0 ? lead : 1.35f) + 0.5f);
    int max = 400; tline_t *ln = kmalloc(max * sizeof *ln); if (!ln) return 0;
    int n = text_wrap(f, size, s, r.w, ln, max), m = MIN(n, max);
    if (g) for (int i = 0; i < m; i++) {
        float w = text_w(f, size, s + ln[i].start, ln[i].len), x = al == TA_CENTER ? r.x + (r.w - w) / 2 : al == TA_RIGHT ? r.x + r.w - w : r.x;
        text_at(g, f, size, x, r.y + i * lh + (lh + as - ds) / 2, s + ln[i].start, ln[i].len, c);
    }
    kfree(ln);
    return m * lh;
}
/* The interface fonts live on the OSDrive, so they exist only after the system check has passed. */
void fonts_unload(void) { font_t **slot[3] = { &F_REG, &F_BOLD, &F_MONO }; mutex_lock(&lock); cache_flush(); for (int i = 0; i < 7; i++) { if (face_[i]) { kfree((void *)face_[i]->d); kfree(face_[i]); } face_[i] = NULL; tried[i] = false; } for (int i = 0; i < 4; i++) { if (i && back_[i]) { kfree((void *)back_[i]->d); kfree(back_[i]); } back_[i] = NULL; btried[i] = false; } kfree(emo); emo = NULL; emo_n = 0; emo_tried = false; for (int i = 0; i < 3; i++) if (*slot[i]) { kfree((void *)(*slot[i])->d); kfree(*slot[i]); *slot[i] = NULL; } mutex_unlock(&lock); }
bool fonts_load(void) {
    static const char *const file[3] = { "/system/fonts/ui-regular.ttf", "/system/fonts/ui-bold.ttf", "/system/fonts/mono.ttf" }; font_t **slot[3] = { &F_REG, &F_BOLD, &F_MONO };
    for (int i = 0; i < 3; i++) {
        void *d; u32 n; if (vfs_read(file[i], &d, &n)) return false;
        font_t *f = font_load(d, n); if (!f) { kfree(d); return false; }
        mutex_lock(&lock); font_t *old = *slot[i]; *slot[i] = f; if (old) { cache_flush(); kfree((void *)old->d); kfree(old); } mutex_unlock(&lock);
    }
    return true;
}
void text_dots(gc_t *g, font_t *f, float sz, float x, float y, int n, u32 col) { float w = text_w(f, sz, "*", 1); for (int i = 0; i < n; i++) gfx_circle(g, x + w * (i + .5f), y - sz * .28f, sz * .17f, col); }
void font_sizes(const font_t *f, float *avg, float *widest, float *xh) { f = prime(f); *avg = f->avg; *widest = f->wide; *xh = f->xh; }
