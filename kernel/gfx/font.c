/* TrueType: cmap, metrics, outlines and a cache of rendered glyphs. */
#include "gfx.h"

struct font { const u8 *d; u32 len, glyf, loca, hmtx, cmap; int upem, nhm, nglyph, asc, desc, gap; bool longloca, fmt12; int id; };
font_t *F_REG, *F_BOLD, *F_MONO;
static mutex_t lock;

static u32 u16be(const u8 *p) { return p[0] << 8 | p[1]; }
static int s16be(const u8 *p) { return (i16)(p[0] << 8 | p[1]); }
static u32 u32be(const u8 *p) { return (u32)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }

font_t *font_load(const u8 *d, u32 len) {
    static int ids; u32 tab[8] = {0}; static const char *const tags[] = { "head", "hhea", "maxp", "hmtx", "loca", "glyf", "cmap" };
    if (len < 12) return NULL;
    u32 base = 0; if (!memcmp(d, "ttcf", 4)) base = u32be(d + 12);
    if (base + 12 > len) return NULL;
    int n = (int)u16be(d + base + 4);
    for (int i = 0; i < n; i++) { const u8 *r = d + base + 12 + 16 * i; if (r + 16 > d + len) return NULL; for (int k = 0; k < 7; k++) if (!memcmp(r, tags[k], 4) && u32be(r + 8) + u32be(r + 12) <= len) tab[k] = u32be(r + 8); }
    for (int k = 0; k < 7; k++) if (!tab[k]) return NULL;
    font_t *f = kzalloc(sizeof *f); if (!f) return NULL;
    f->d = d; f->len = len; f->id = ++ids; f->upem = (int)u16be(d + tab[0] + 18); f->longloca = u16be(d + tab[0] + 50);
    f->asc = s16be(d + tab[1] + 4); f->desc = s16be(d + tab[1] + 6); f->gap = s16be(d + tab[1] + 8); f->nhm = (int)u16be(d + tab[1] + 34); f->nglyph = (int)u16be(d + tab[2] + 4);
    f->hmtx = tab[3]; f->loca = tab[4]; f->glyf = tab[5];
    int ns = (int)u16be(d + tab[6] + 2);
    for (int i = 0; i < ns; i++) {
        u32 o = tab[6] + u32be(d + tab[6] + 8 + 8 * i); if (o + 8 > len) continue;
        u32 fm = u16be(d + o); if (fm == 12) { f->cmap = o; f->fmt12 = true; break; } if (fm == 4) f->cmap = o;
    }
    if (!f->cmap || !f->upem) { kfree(f); return NULL; }
    return f;
}
static int gid(font_t *f, u32 c) {
    const u8 *t = f->d + f->cmap;
    if (f->fmt12) {
        int lo = 0, hi = (int)u32be(t + 12) - 1;
        while (lo <= hi) { int m = (lo + hi) / 2; const u8 *g = t + 16 + 12 * m; if (c < u32be(g)) hi = m - 1; else if (c > u32be(g + 4)) lo = m + 1; else return (int)(u32be(g + 8) + c - u32be(g)); }
        return 0;
    }
    if (c > 0xFFFF) return 0;
    int sc = (int)u16be(t + 6) / 2; const u8 *end = t + 14, *st = end + 2 * sc + 2, *dl = st + 2 * sc, *ro = dl + 2 * sc;
    for (int i = 0; i < sc; i++) if (c <= u16be(end + 2 * i)) {
        u32 s = u16be(st + 2 * i); if (c < s) return 0;
        u32 r = u16be(ro + 2 * i); if (!r) return (int)((c + u16be(dl + 2 * i)) & 0xFFFF);
        const u8 *g = ro + 2 * i + r + 2 * (c - s); if (g + 2 > f->d + f->len) return 0;
        u32 v = u16be(g); return v ? (int)((v + u16be(dl + 2 * i)) & 0xFFFF) : 0;
    }
    return 0;
}
static int adv(font_t *f, int g) { return (int)u16be(f->d + f->hmtx + 4 * MIN(g, f->nhm - 1)); }

/* outline in pixels, y down, appended with offset */
static void outline(font_t *f, int g, float k, float a, float b, float c, float d, float ox, float oy, path_t *o, int depth) {
    if (g < 0 || g >= f->nglyph || depth > 5) return;
    const u8 *l = f->d + f->loca; u32 s = f->longloca ? u32be(l + 4 * g) : u16be(l + 2 * g) * 2, e = f->longloca ? u32be(l + 4 * g + 4) : u16be(l + 2 * g + 2) * 2;
    if (e <= s || f->glyf + e > f->len) return;
    const u8 *p = f->d + f->glyf + s, *pe = f->d + f->glyf + e; int nc = s16be(p); p += 10;
    if (nc < 0) {
        u32 fl; do {
            fl = u16be(p); int gi = (int)u16be(p + 2); p += 4; float dx, dy, m0 = 1, m1 = 0, m2 = 0, m3 = 1;
            if (fl & 1) { dx = (float)s16be(p); dy = (float)s16be(p + 2); p += 4; } else { dx = (float)(i8)p[0]; dy = (float)(i8)p[1]; p += 2; }
            if (!(fl & 2)) dx = dy = 0;
            if (fl & 8) { m0 = m3 = s16be(p) / 16384.0f; p += 2; } else if (fl & 0x40) { m0 = s16be(p) / 16384.0f; m3 = s16be(p + 2) / 16384.0f; p += 4; }
            else if (fl & 0x80) { m0 = s16be(p) / 16384.0f; m1 = s16be(p + 2) / 16384.0f; m2 = s16be(p + 4) / 16384.0f; m3 = s16be(p + 6) / 16384.0f; p += 8; }
            outline(f, gi, k, a * m0 + c * m1, b * m0 + d * m1, a * m2 + c * m3, b * m2 + d * m3, ox + k * (a * dx + c * dy), oy - k * (b * dx + d * dy), o, depth + 1);
        } while ((fl & 0x20) && p + 4 <= pe);
        return;
    }
    const u8 *ends = p; int np = nc ? (int)u16be(p + 2 * nc - 2) + 1 : 0; p += 2 * nc; p += 2 + u16be(p);
    if (np <= 0 || np > 4000) return;
    u8 *fg = kmalloc(np); i16 *xy = kmalloc(np * 4); if (!fg || !xy) goto out;
    for (int i = 0; i < np;) { if (p >= pe) goto out; u8 v = *p++; fg[i++] = v; if (v & 8) for (int r = *p++; r && i < np; r--) fg[i++] = v; }
    for (int ax = 0; ax < 2; ax++) { int v = 0; for (int i = 0; i < np; i++) { int sh = ax ? 4 : 2, sm = ax ? 0x20 : 0x10; if (fg[i] & sh) { int q = *p++; v += fg[i] & sm ? q : -q; } else if (!(fg[i] & sm)) { v += s16be(p); p += 2; } xy[2 * i + ax] = (i16)v; } if (p > pe + 1) goto out; }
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
typedef struct glyph { struct glyph *next; u32 key, key2; i16 x, y, w, h; float adv; u8 *a; } glyph_t;
static glyph_t *cache[1024]; static u32 cache_bytes;
static void cache_flush(void) { for (int i = 0; i < 1024; i++) while (cache[i]) { glyph_t *g = cache[i]; cache[i] = g->next; kfree(g->a); kfree(g); } cache_bytes = 0; }
static glyph_t *glyph(font_t *f, u32 cp, int size4, int phase) {
    u32 k1 = cp | (u32)phase << 24 | (u32)f->id << 26, k2 = (u32)size4, h = (k1 * 2654435761u ^ k2 * 40503u) >> 22;
    for (glyph_t *g = cache[h]; g; g = g->next) if (g->key == k1 && g->key2 == k2) return g;
    if (cache_bytes > 3u << 20) cache_flush();
    glyph_t *g = kzalloc(sizeof *g); if (!g) return NULL;
    float k = size4 / 4.0f / f->upem; int gi = gid(f, cp); g->key = k1; g->key2 = k2; g->adv = adv(f, gi) * k;
    path_t p; path_init(&p); outline(f, gi, k, 1, 0, 0, 1, phase / 4.0f, 0, &p, 0);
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
static float advance(font_t *f, u32 cp, float size) { return adv(f, gid(f, cp)) * size / f->upem; }
float text_w(font_t *f, float size, const char *s, int len) {
    if (!s) return 0;
    const char *e = s + (len < 0 ? (int)strlen(s) : len); float w = 0;
    static struct { u32 cp; int id; i16 a; } memo[256];
    while (s < e) { u32 c = utf8_next(&s, e); if (c == '\n') continue; u32 h = (c ^ c >> 5 ^ f->id * 37) & 255; if (memo[h].cp != c || memo[h].id != f->id) { int a = adv(f, gid(f, c)); u32 fl = irq_save(); memo[h].a = (i16)a; memo[h].cp = c; memo[h].id = f->id; irq_restore(fl); } w += memo[h].a; }
    return w * size / f->upem;
}
void text_path(font_t *f, float size, float x, float y, const char *s, int len, path_t *o) {
    const char *e = s + (len < 0 ? (int)strlen(s) : len); float k = size / f->upem;
    while (s < e) { u32 c = utf8_next(&s, e); int g = gid(f, c); outline(f, g, k, 1, 0, 0, 1, x, y, o, 0); x += adv(f, g) * k; }
}
bool g_text_trace;                                                                      /* automated tests: list the text on screen */
void text_at(gc_t *g, font_t *f, float size, float x, float y, const char *s, int len, u32 c) {
    if (!s || !f) return;
    if (g_text_trace && *s) { int tx = (int)x + g->ox, ty = (int)y + g->oy, n = len < 0 ? (int)strlen(s) : len; if (ty > g->cy0 && ty - size * 0.7f < g->cy1 && tx < g->cx1) kprintf("[t] %d %d %d %.*s\n", tx, (int)(ty - size * 0.35f), (int)text_w(f, size, s, len), MIN(n, 200), s); }
    if (size > 72) { path_t p; path_init(&p); text_path(f, size, x, y, s, len, &p); paint_t pt = solid(c); gfx_fill(g, &p, &pt, false); path_free(&p); return; }
    const char *e = s + (len < 0 ? (int)strlen(s) : len); int s4 = (int)(size * 4 + 0.5f), by = (int)floorf(y + 0.5f) + g->oy; x += g->ox;
    if (by + size < g->cy0 || by - size * 1.5f > g->cy1) return;
    u32 al = (c >> 24) * g->alpha >> 8, cr = c >> 16 & 255, cg = c >> 8 & 255, cb = c & 255; if (!al) return;
    mutex_lock(&lock);
    while (s < e) {
        u32 cp = utf8_next(&s, e); if (cp < 32 && cp != '\t') continue;
        int ix = (int)floorf(x), ph = (int)((x - ix) * 4) & 3; glyph_t *q = glyph(f, cp == '\t' ? ' ' : cp, s4, ph); if (!q) break;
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
        x += q->adv;
    }
    mutex_unlock(&lock);
}
void font_metrics(font_t *f, float size, float *a, float *d, float *g) { float k = size / f->upem; if (a) *a = f->asc * k; if (d) *d = -f->desc * k; if (g) *g = f->gap * k; }
int text_fit(font_t *f, float size, const char *s, int len, float maxw) {
    const char *b = s, *e = s + (len < 0 ? (int)strlen(s) : len); float w = 0;
    while (s < e) { const char *q = s; u32 c = utf8_next(&s, e); w += advance(f, c, size); if (w > maxw) return (int)(q - b); }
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
extern int vfs_read(const char *path, void **buf, u32 *len);
void fonts_unload(void) { font_t **slot[3] = { &F_REG, &F_BOLD, &F_MONO }; mutex_lock(&lock); cache_flush(); for (int i = 0; i < 3; i++) if (*slot[i]) { kfree((void *)(*slot[i])->d); kfree(*slot[i]); *slot[i] = NULL; } mutex_unlock(&lock); }
bool fonts_load(void) {
    static const char *const file[3] = { "/system/fonts/ui-regular.ttf", "/system/fonts/ui-bold.ttf", "/system/fonts/mono.ttf" }; font_t **slot[3] = { &F_REG, &F_BOLD, &F_MONO };
    for (int i = 0; i < 3; i++) {
        void *d; u32 n; if (vfs_read(file[i], &d, &n)) return false;
        font_t *f = font_load(d, n); if (!f) { kfree(d); return false; }
        mutex_lock(&lock); font_t *old = *slot[i]; *slot[i] = f; if (old) { cache_flush(); kfree((void *)old->d); kfree(old); } mutex_unlock(&lock);
    }
    return true;
}
