/* Path building, stroking and the anti-aliased scanline filler (exact area coverage). */
#include "gfx.h"

bitmap_t *bmp_new(int w, int h) {
    if (w <= 0 || h <= 0 || (u64)w * h > 64u << 20) return NULL;
    bitmap_t *b = kzalloc(sizeof *b); if (!b) return NULL;
    b->w = w; b->h = h; b->stride = w; b->px = kzalloc((size_t)w * h * 4);
    if (!b->px) { kfree(b); return NULL; }
    return b;
}
void bmp_free(bitmap_t *b) { if (b) { kfree(b->px); kfree(b); } }
static inline u32 premul(u32 c) {
    u32 a = c >> 24; if (a == 255) return c; if (!a) return 0;
    u32 rb = (c & 0xFF00FF) * a + 0x800080, g = (c & 0xFF00) * a + 0x8000;
    rb = (rb + (rb >> 8 & 0xFF00FF)) >> 8 & 0xFF00FF; g = (g + (g >> 8 & 0xFF00)) >> 8 & 0xFF00;
    return a << 24 | rb | g;
}
void bmp_fill(bitmap_t *b, u32 c) { memset32(b->px, premul(c), (size_t)b->stride * b->h); }
gc_t gc_for(bitmap_t *b) { return (gc_t){ .bm = b, .cx1 = b->w, .cy1 = b->h, .alpha = 256 }; }
void gc_clip(gc_t *g, rect_t r) {
    int x = r.x + g->ox, y = r.y + g->oy;
    g->cx0 = MAX(g->cx0, x); g->cy0 = MAX(g->cy0, y); g->cx1 = MIN(g->cx1, x + r.w); g->cy1 = MIN(g->cy1, y + r.h);
    if (g->cx1 < g->cx0) g->cx1 = g->cx0;
    if (g->cy1 < g->cy0) g->cy1 = g->cy0;
}

/* ---- path building ---- */
void path_init(path_t *p) { memset(p, 0, sizeof *p); }
void path_free(path_t *p) { kfree(p->p); kfree(p->sub); kfree(p->closed); memset(p, 0, sizeof *p); }
void path_reset(path_t *p) { p->n = p->ns = 0; }
static bool grow(path_t *p) {
    if (p->n < p->cap) return true;
    int c = p->cap ? p->cap * 2 : 64; pt_t *q = krealloc(p->p, c * sizeof *q); if (!q) return false;
    p->p = q; p->cap = c; return true;
}
void path_move(path_t *p, float x, float y) {
    if (p->ns && p->sub[p->ns - 1] == p->n - 1 && !p->closed[p->ns - 1]) { p->p[p->n - 1] = (pt_t){ x, y }; return; }   /* move after move */
    if (p->ns == p->capsub) {
        int c = p->capsub ? p->capsub * 2 : 8; int *q = krealloc(p->sub, c * sizeof *q); u8 *k = krealloc(p->closed, c); if (q) p->sub = q; if (k) p->closed = k;
        if (!q || !k) return;
        p->capsub = c;
    }
    if (!grow(p)) return;
    p->closed[p->ns] = 0; p->sub[p->ns++] = p->n; p->p[p->n++] = (pt_t){ x, y };
}
void path_line(path_t *p, float x, float y) {
    if (!p->ns) { path_move(p, x, y); return; }
    if (p->closed[p->ns - 1]) { pt_t s = p->p[p->sub[p->ns - 1]]; path_move(p, s.x, s.y); }
    if (grow(p)) p->p[p->n++] = (pt_t){ x, y };
}
static pt_t last(path_t *p) { if (!p->n) path_move(p, 0, 0); return p->closed[p->ns - 1] ? p->p[p->sub[p->ns - 1]] : p->p[p->n - 1]; }
float path_quality = 1;                                                                 /* raise while flattening shapes that get scaled up */
static int steps(float d) { int n = (int)(sqrtf(d * path_quality) * 1.2f) + 2; return CLAMP(n, 2, 48); }
void path_quad(path_t *p, float cx, float cy, float x, float y) {
    pt_t a = last(p); int n = steps(fabsf(a.x - 2 * cx + x) + fabsf(a.y - 2 * cy + y));
    for (int i = 1; i <= n; i++) { float t = (float)i / n, u = 1 - t; path_line(p, u * u * a.x + 2 * u * t * cx + t * t * x, u * u * a.y + 2 * u * t * cy + t * t * y); }
}
void path_cubic(path_t *p, float ax, float ay, float bx, float by, float x, float y) {
    pt_t s = last(p); int n = steps((fabsf(s.x - 2 * ax + bx) + fabsf(s.y - 2 * ay + by) + fabsf(ax - 2 * bx + x) + fabsf(ay - 2 * by + y)) * 1.5f);
    for (int i = 1; i <= n; i++) {
        float t = (float)i / n, u = 1 - t, c0 = u * u * u, c1 = 3 * u * u * t, c2 = 3 * u * t * t, c3 = t * t * t;
        path_line(p, c0 * s.x + c1 * ax + c2 * bx + c3 * x, c0 * s.y + c1 * ay + c2 * by + c3 * y);
    }
}
void path_arc(path_t *p, float cx, float cy, float rx, float ry, float a0, float sw, bool connect) {
    float r = MAX(fabsf(rx), fabsf(ry)); int n = (int)(fabsf(sw) * sqrtf(r) * 1.6f) + 2; n = CLAMP(n, 2, 256);
    for (int i = 0; i <= n; i++) { float a = a0 + sw * i / n, x = cx + rx * cosf(a), y = cy + ry * sinf(a); if (!i && !connect) path_move(p, x, y); else path_line(p, x, y); }
}
void path_close(path_t *p) { if (p->ns) p->closed[p->ns - 1] = 1; }
void path_rect(path_t *p, float x, float y, float w, float h) { path_move(p, x, y); path_line(p, x + w, y); path_line(p, x + w, y + h); path_line(p, x, y + h); path_close(p); }
void path_rrect(path_t *p, float x, float y, float w, float h, float rx, float ry) {
    rx = MIN(rx, w / 2); ry = MIN(ry, h / 2);
    if (rx < 0.3f || ry < 0.3f) { path_rect(p, x, y, w, h); return; }
    const float q = (float)M_PI / 2;
    path_arc(p, x + rx, y + ry, rx, ry, 2 * q, q, false); path_arc(p, x + w - rx, y + ry, rx, ry, 3 * q, q, true);
    path_arc(p, x + w - rx, y + h - ry, rx, ry, 0, q, true); path_arc(p, x + rx, y + h - ry, rx, ry, q, q, true); path_close(p);
}
void path_circle(path_t *p, float cx, float cy, float r) { path_arc(p, cx, cy, r, r, 0, 2 * (float)M_PI, false); path_close(p); }
void path_transform(path_t *p, const float m[6]) { for (int i = 0; i < p->n; i++) { pt_t a = p->p[i]; p->p[i] = (pt_t){ m[0] * a.x + m[1] * a.y + m[2], m[3] * a.x + m[4] * a.y + m[5] }; } }

/* SVG path data */
static const char *num(const char *s, float *v) {
    while (*s == ' ' || *s == ',' || *s == '\n' || *s == '\t' || *s == '\r') s++;
    char *e; *v = (float)strtod(s, &e);
    return e == s ? NULL : e;
}
static const char *flag(const char *s, float *v) { while (*s == ' ' || *s == ',' || *s == '\n' || *s == '\t') s++; if (*s != '0' && *s != '1') return NULL; *v = (float)(*s - '0'); return s + 1; }
static void svg_arc(path_t *p, pt_t a, float rx, float ry, float rot, bool large, bool sweep, float x, float y) {
    rx = fabsf(rx); ry = fabsf(ry); if (rx < 1e-6f || ry < 1e-6f) { path_line(p, x, y); return; }
    float ph = rot * (float)M_PI / 180, c = cosf(ph), s = sinf(ph), dx = (a.x - x) / 2, dy = (a.y - y) / 2, x1 = c * dx + s * dy, y1 = -s * dx + c * dy;
    float l = x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry); if (l > 1) { l = sqrtf(l); rx *= l; ry *= l; }
    float nu = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1, de = rx * rx * y1 * y1 + ry * ry * x1 * x1, k = de > 0 && nu > 0 ? sqrtf(nu / de) : 0;
    if (large == sweep) k = -k;
    float cx1 = k * rx * y1 / ry, cy1 = -k * ry * x1 / rx, cx = c * cx1 - s * cy1 + (a.x + x) / 2, cy = s * cx1 + c * cy1 + (a.y + y) / 2;
    float t0 = atan2f((y1 - cy1) / ry, (x1 - cx1) / rx), t1 = atan2f((-y1 - cy1) / ry, (-x1 - cx1) / rx), d = t1 - t0;
    if (sweep && d < 0) d += 2 * (float)M_PI;
    if (!sweep && d > 0) d -= 2 * (float)M_PI;
    int n = CLAMP((int)(fabsf(d) * sqrtf(MAX(rx, ry) * path_quality) * 2) + 3, 3, 64);
    for (int i = 1; i <= n; i++) { float t = t0 + d * i / n, ux = rx * cosf(t), uy = ry * sinf(t); path_line(p, c * ux - s * uy + cx, s * ux + c * uy + cy); }
}
bool path_svg(path_t *p, const char *d) {
    static const u8 need[26] = { ['a'-'a'] = 7, ['c'-'a'] = 6, ['h'-'a'] = 1, ['l'-'a'] = 2, ['m'-'a'] = 2, ['q'-'a'] = 4, ['s'-'a'] = 4, ['t'-'a'] = 2, ['v'-'a'] = 1 };
    char cmd = 0; pt_t c = {0,0}, st = {0,0}, ctl = {0,0}; char prev = 0;
    while (*d) {
        while (*d == ' ' || *d == ',' || *d == '\n' || *d == '\t' || *d == '\r') d++;
        if (!*d) break;
        if ((*d >= 'a' && *d <= 'z') || (*d >= 'A' && *d <= 'Z')) cmd = *d++; else if (!cmd) return false;
        char lc = cmd | 32; bool rel = cmd >= 'a'; float v[7];
        if (lc == 'z') { path_close(p); c = st; prev = 'z'; cmd = 0; continue; }
        int n = need[lc - 'a']; if (!n) return false;
        for (int i = 0; i < n; i++) { d = lc == 'a' && (i == 3 || i == 4) ? flag(d, &v[i]) : num(d, &v[i]); if (!d) return false; }
        float ox = rel ? c.x : 0, oy = rel ? c.y : 0;
        switch (lc) {
        case 'm': c = (pt_t){ v[0] + ox, v[1] + oy }; st = c; path_move(p, c.x, c.y); cmd = rel ? 'l' : 'L'; break;
        case 'l': c = (pt_t){ v[0] + ox, v[1] + oy }; path_line(p, c.x, c.y); break;
        case 'h': c.x = v[0] + ox; path_line(p, c.x, c.y); break;
        case 'v': c.y = v[0] + oy; path_line(p, c.x, c.y); break;
        case 'c': path_cubic(p, v[0] + ox, v[1] + oy, v[2] + ox, v[3] + oy, v[4] + ox, v[5] + oy); ctl = (pt_t){ v[2] + ox, v[3] + oy }; c = (pt_t){ v[4] + ox, v[5] + oy }; break;
        case 's': { pt_t r = prev == 'c' || prev == 's' ? (pt_t){ 2 * c.x - ctl.x, 2 * c.y - ctl.y } : c; path_cubic(p, r.x, r.y, v[0] + ox, v[1] + oy, v[2] + ox, v[3] + oy); ctl = (pt_t){ v[0] + ox, v[1] + oy }; c = (pt_t){ v[2] + ox, v[3] + oy }; break; }
        case 'q': path_quad(p, v[0] + ox, v[1] + oy, v[2] + ox, v[3] + oy); ctl = (pt_t){ v[0] + ox, v[1] + oy }; c = (pt_t){ v[2] + ox, v[3] + oy }; break;
        case 't': { pt_t r = prev == 'q' || prev == 't' ? (pt_t){ 2 * c.x - ctl.x, 2 * c.y - ctl.y } : c; path_quad(p, r.x, r.y, v[0] + ox, v[1] + oy); ctl = r; c = (pt_t){ v[0] + ox, v[1] + oy }; break; }
        case 'a': svg_arc(p, c, v[0], v[1], v[2], v[3] != 0, v[4] != 0, v[5] + ox, v[6] + oy); c = (pt_t){ v[5] + ox, v[6] + oy }; break;
        }
        prev = lc;
    }
    return true;
}

/* ---- stroking: every segment and join is emitted as its own positive-area polygon (non-zero union) ---- */
static void emit(path_t *o, const pt_t *q, int n) {
    float a = 0; for (int i = 0; i < n; i++) { pt_t u = q[i], v = q[(i + 1) % n]; a += u.x * v.y - v.x * u.y; }
    if (fabsf(a) < 1e-7f) return;
    for (int i = 0; i < n; i++) { pt_t u = q[a > 0 ? i : n - 1 - i]; if (!i) path_move(o, u.x, u.y); else path_line(o, u.x, u.y); }
    path_close(o);
}
static void dot(path_t *o, pt_t c, float r) { pt_t q[24]; int n = CLAMP((int)(r * 2) + 8, 8, 24); for (int i = 0; i < n; i++) { float a = 2 * (float)M_PI * i / n; q[i] = (pt_t){ c.x + r * cosf(a), c.y + r * sinf(a) }; } emit(o, q, n); }
void path_stroke(const path_t *in, path_t *o, float w, int cap, int join, float miter) {
    float h = w / 2; if (miter < 1) miter = 4;
    for (int s = 0; s < in->ns; s++) {
        const pt_t *p = in->p + in->sub[s]; int n = (s + 1 < in->ns ? in->sub[s + 1] : in->n) - in->sub[s]; bool closed = in->closed[s];
        pt_t *q = kmalloc((n + 1) * sizeof *q); if (!q) return;
        int m = 0; for (int i = 0; i < n; i++) if (!m || fabsf(p[i].x - q[m - 1].x) + fabsf(p[i].y - q[m - 1].y) > 1e-4f) q[m++] = p[i];
        if (closed && m > 1 && fabsf(q[0].x - q[m - 1].x) + fabsf(q[0].y - q[m - 1].y) < 1e-4f) m--;
        if (m == 1) { if (cap == CAP_ROUND) dot(o, q[0], h); else if (cap == CAP_SQUARE) { pt_t z[4] = { { q[0].x - h, q[0].y - h }, { q[0].x + h, q[0].y - h }, { q[0].x + h, q[0].y + h }, { q[0].x - h, q[0].y + h } }; emit(o, z, 4); } }
        int segs = closed ? m : m - 1;
        for (int i = 0; i < segs && m > 1; i++) {
            pt_t a = q[i], b = q[(i + 1) % m]; float dx = b.x - a.x, dy = b.y - a.y, l = sqrtf(dx * dx + dy * dy); dx /= l; dy /= l;
            pt_t a2 = a, b2 = b;
            if (!closed && cap == CAP_SQUARE) { if (!i) { a2.x -= dx * h; a2.y -= dy * h; } if (i == segs - 1) { b2.x += dx * h; b2.y += dy * h; } }
            pt_t z[4] = { { a2.x - dy * h, a2.y + dx * h }, { b2.x - dy * h, b2.y + dx * h }, { b2.x + dy * h, b2.y - dx * h }, { a2.x + dy * h, a2.y - dx * h } }; emit(o, z, 4);
            if (i + 1 < segs || closed) {                                                               /* join at b */
                pt_t c = q[(i + 2) % m]; float ex = c.x - b.x, ey = c.y - b.y, k = sqrtf(ex * ex + ey * ey); ex /= k; ey /= k;
                float cr = dx * ey - dy * ex, dt = dx * ex + dy * ey;
                if (fabsf(cr) < 0.02f && dt > 0) continue;
                if (join == JOIN_ROUND) { if (h > 0.6f) dot(o, b, h); continue; }
                float sg = cr > 0 ? -1 : 1; pt_t u = { b.x - dy * h * sg, b.y + dx * h * sg }, v = { b.x - ey * h * sg, b.y + ex * h * sg };
                float cosh2 = (1 + dt) / 2;
                if (join == JOIN_MITER && cosh2 > 0 && 1 / cosh2 <= miter * miter) { float mx = u.x + v.x - 2 * b.x, my = u.y + v.y - 2 * b.y, f = 1 / (2 * cosh2); pt_t t[4] = { b, u, { b.x + mx * f, b.y + my * f }, v }; emit(o, t, 4); }
                else { pt_t t[3] = { b, u, v }; emit(o, t, 3); }
            }
        }
        if (!closed && cap == CAP_ROUND && m > 1) { dot(o, q[0], h); dot(o, q[m - 1], h); }
        kfree(q);
    }
}

/* ---- pixel blending ---- */
static inline u32 scale8(u32 c, u32 a) {                                                /* c * a / 255 per channel */
    u32 rb = (c & 0xFF00FF) * a + 0x800080, ag = (c >> 8 & 0xFF00FF) * a + 0x800080;
    rb = (rb + (rb >> 8 & 0xFF00FF)) >> 8 & 0xFF00FF; ag = (ag + (ag >> 8 & 0xFF00FF)) & 0xFF00FF00;
    return rb | ag;
}
static inline u32 over(u32 d, u32 s) { u32 a = s >> 24; return a == 255 ? s : a == 0 ? d : s + scale8(d, 255 - a); }
static inline u32 addsat(u32 a, u32 b) { u32 r = 0; for (int i = 0; i < 32; i += 8) { u32 v = (a >> i & 255) + (b >> i & 255); r |= MIN(v, 255u) << i; } return r; }
static u32 blend(int m, u32 d, u32 s) {
    u32 sa = s >> 24, da = d >> 24;
    switch (m) {
    case BLEND_SRC: return s; case BLEND_CLEAR: return 0; case BLEND_ADD: return addsat(d, s);
    case BLEND_MULTIPLY: { u32 r = 0; for (int i = 0; i < 32; i += 8) { u32 a = s >> i & 255, b = d >> i & 255; u32 v = i == 24 ? a + b - a * b / 255 : (a * b + a * (255 - da) + b * (255 - sa)) / 255; r |= MIN(v, 255u) << i; } return r; }
    case BLEND_SCREEN: { u32 r = 0; for (int i = 0; i < 32; i += 8) { u32 a = s >> i & 255, b = d >> i & 255; r |= (a + b - a * b / 255) << i; } return r; }
    case BLEND_SRC_IN: return scale8(s, da); case BLEND_DST_IN: return scale8(d, sa); case BLEND_DST_OUT: return scale8(d, 255 - sa); case BLEND_SRC_OUT: return scale8(s, 255 - da);
    case BLEND_SRC_ATOP: return scale8(s, da) + scale8(d, 255 - sa); case BLEND_DST_ATOP: return scale8(d, sa) + scale8(s, 255 - da);
    case BLEND_DST_OVER: return addsat(d, scale8(s, 255 - da)); case BLEND_XOR: return addsat(scale8(s, 255 - da), scale8(d, 255 - sa));
    default: return over(d, s);
    }
}

/* ---- shaders: write n premultiplied pixels for device span (x, y) ---- */
static u32 grad_color(const paint_t *p, float t) {
    if (p->tile == 1) t -= floorf(t); else if (p->tile == 2) { t = fabsf(t); float k = floorf(t); t -= k; if ((int)k & 1) t = 1 - t; }
    t = CLAMP(t, 0.0f, 1.0f); int n = p->ns; if (n < 1) return 0;
    if (n == 1) return p->cols[0];
    for (int i = 1; i < n; i++) {
        float a = p->pos ? p->pos[i - 1] : (float)(i - 1) / (n - 1), b = p->pos ? p->pos[i] : (float)i / (n - 1);
        if (t <= b || i == n - 1) { if (t <= a) return p->cols[i - 1]; return mix(p->cols[i - 1], p->cols[i], b > a ? (int)(CLAMP((t - a) / (b - a), 0.0f, 1.0f) * 256) : 256); }
    }
    return p->cols[n - 1];
}
static inline int wrap(int v, int n, int tile) { if (v >= 0 && v < n) return v; if (tile == 0) return v < 0 ? 0 : n - 1; int m = v % (tile == 2 ? 2 * n : n); if (m < 0) m += tile == 2 ? 2 * n : n; return m >= n ? 2 * n - 1 - m : m; }
static inline u32 lerp4(u32 a, u32 b, u32 t) { u32 rb = ((a & 0xFF00FF) * (256 - t) + (b & 0xFF00FF) * t) >> 8 & 0xFF00FF, ag = ((a >> 8 & 0xFF00FF) * (256 - t) + (b >> 8 & 0xFF00FF) * t) & 0xFF00FF00; return rb | ag; }
static void shade(const paint_t *p, int x, int y, int n, u32 *out) {
    if (p->kind == PAINT_SOLID) { memset32(out, premul(p->color), n); return; }
    float fx = x + 0.5f, fy = y + 0.5f, dx = 1, dy = 0;
    if (p->has_inv) { float tx = p->inv[0] * fx + p->inv[1] * fy + p->inv[2]; fy = p->inv[3] * fx + p->inv[4] * fy + p->inv[5]; fx = tx; dx = p->inv[0]; dy = p->inv[3]; }
    if (p->kind == PAINT_BITMAP) {
        const bitmap_t *b = p->bm;
        for (int i = 0; i < n; i++, fx += dx, fy += dy) {
            if (p->filter) {
                float u = fx - 0.5f, v = fy - 0.5f; int iu = (int)floorf(u), iv = (int)floorf(v); u32 tu = (u32)((u - iu) * 256), tv = (u32)((v - iv) * 256);
                int x0 = wrap(iu, b->w, p->tile), x1 = wrap(iu + 1, b->w, p->tile), y0 = wrap(iv, b->h, p->tile_y), y1 = wrap(iv + 1, b->h, p->tile_y);
                out[i] = lerp4(lerp4(b->px[y0 * b->stride + x0], b->px[y0 * b->stride + x1], tu), lerp4(b->px[y1 * b->stride + x0], b->px[y1 * b->stride + x1], tu), tv);
            } else out[i] = b->px[wrap((int)floorf(fy), b->h, p->tile_y) * b->stride + wrap((int)floorf(fx), b->w, p->tile)];
        }
    } else if (p->kind == PAINT_LINEAR) {
        float vx = p->x1 - p->x0, vy = p->y1 - p->y0, l = vx * vx + vy * vy, k = l > 0 ? 1 / l : 0, t = ((fx - p->x0) * vx + (fy - p->y0) * vy) * k, dt = (dx * vx + dy * vy) * k;
        if (fabsf(dt) < 1e-7f) memset32(out, premul(grad_color(p, t)), n); else for (int i = 0; i < n; i++, t += dt) out[i] = premul(grad_color(p, t));
    } else for (int i = 0; i < n; i++, fx += dx, fy += dy) {
        float ax = fx - p->x0, ay = fy - p->y0, t = p->kind == PAINT_RADIAL ? sqrtf(ax * ax + ay * ay) / MAX(p->r, 1e-6f) : atan2f(ay, ax) / (2 * (float)M_PI);
        if (p->kind == PAINT_SWEEP && t < 0) t += 1;
        out[i] = premul(grad_color(p, t));
    }
    if (p->alpha < 255) for (int i = 0; i < n; i++) out[i] = scale8(out[i], p->alpha);
}
static void span(gc_t *g, int y, int x0, int n, const paint_t *p, const u8 *cov, u32 full) {      /* full: constant coverage when cov NULL */
    u32 *d = g->bm->px + y * g->bm->stride + x0; u32 ga = (u32)g->alpha;
    u32 sc = p->kind == PAINT_SOLID ? premul(p->alpha < 255 ? with_a(p->color, (int)(p->color >> 24) * p->alpha / 255) : p->color) : 0;
    if (ga < 256 && p->kind == PAINT_SOLID) sc = scale8(sc, ga * 255 / 256);
    if (p->kind == PAINT_SOLID && p->blend == BLEND_OVER) {
        if (!cov) { u32 s = full == 255 ? sc : scale8(sc, full), a = s >> 24; if (a == 255) memset32(d, s, n); else if (a) for (int i = 0; i < n; i++) d[i] = s + scale8(d[i], 255 - a); return; }
        for (int i = 0; i < n; i++) { u32 c = cov[i]; if (!c) continue; u32 s = c == 255 ? sc : scale8(sc, c); d[i] = s + scale8(d[i], 255 - (s >> 24)); }
        return;
    }
    u32 buf[256];
    while (n > 0) {
        int k = MIN(n, 256);
        if (p->kind == PAINT_SOLID) memset32(buf, sc, k); else { shade(p, x0 - g->ox, y - g->oy, k, buf); if (ga < 256) for (int i = 0; i < k; i++) buf[i] = scale8(buf[i], ga * 255 / 256); }
        if (p->blend == BLEND_OVER) for (int i = 0; i < k; i++) { u32 c = cov ? cov[i] : full; if (c) d[i] = over(d[i], c == 255 ? buf[i] : scale8(buf[i], c)); }
        else for (int i = 0; i < k; i++) { u32 c = cov ? cov[i] : full; if (!c) continue; u32 r = blend(p->blend, d[i], buf[i]); d[i] = c == 255 ? r : scale8(r, c) + scale8(d[i], 255 - c); }
        n -= k; x0 += k; d += k; if (cov) cov += k;
    }
}
void gfx_fill_noaa(gc_t *g, rect_t r, const paint_t *p) {
    int x0 = MAX(r.x + g->ox, g->cx0), y0 = MAX(r.y + g->oy, g->cy0), x1 = MIN(r.x + g->ox + r.w, g->cx1), y1 = MIN(r.y + g->oy + r.h, g->cy1);
    if (x0 < x1) for (int y = y0; y < y1; y++) span(g, y, x0, x1 - x0, p, NULL, 255);
}

/* ---- scanline filler: signed area accumulation per row ---- */
typedef struct { float x, dxdy, y0, y1; float dir; } edge_t;
static int ecmp(const edge_t *a, const edge_t *b) { return a->y0 < b->y0 ? -1 : a->y0 > b->y0; }
static void esort(edge_t *e, int n) {                                                   /* heapsort: no recursion, no extra memory */
    for (int s = n / 2 - 1, end = n; end > 1;) {
        int r; if (s >= 0) r = s--; else { end--; edge_t t = e[0]; e[0] = e[end]; e[end] = t; r = 0; }
        for (int c; (c = 2 * r + 1) < end; r = c) { if (c + 1 < end && ecmp(&e[c], &e[c + 1]) < 0) c++; if (ecmp(&e[r], &e[c]) >= 0) break; edge_t t = e[r]; e[r] = e[c]; e[c] = t; }
    }
}
static inline void acc_line(float *a, int w, float x0, float x1, float h) {              /* one edge piece inside a row; h signed height */
    if (x0 > x1) { float t = x0; x0 = x1; x1 = t; }
    if (x1 <= 0) { a[0] += h; return; }
    if (x0 >= w) return;
    if (x0 < 0 || x1 > w) {                                                             /* split at the clip borders */
        float d = h / (x1 - x0);
        if (x0 < 0) { a[0] += -x0 * d; h -= -x0 * d; x0 = 0; }
        if (x1 > w) { h -= (x1 - w) * d; x1 = (float)w; }
    }
    int i0 = (int)x0, i1 = (int)x1; if (i0 >= w) return;
    if (i0 == i1 || x1 - x0 < 1e-6f) { float m = (x0 + x1) * 0.5f - i0; a[i0] += h * (1 - m); a[i0 + 1] += h * m; return; }
    float d = h / (x1 - x0), f = i0 + 1 - x0, area = 0.5f * d * f * f;
    a[i0] += area; float cum = area;
    if (i1 == i0 + 1) { float g = x1 - i1; float v = h - 0.5f * d * g * g; a[i0 + 1] += v - cum; a[i0 + 2] += h - v; return; }
    float v = d * (f + 0.5f); a[i0 + 1] += v - cum; cum = v;
    for (int i = i0 + 2; i < i1; i++) { a[i] += d; cum += d; }
    float g = x1 - i1; v = h - 0.5f * d * g * g; a[i1] += v - cum; a[i1 + 1] += h - v;
}
void gfx_fill(gc_t *g, const path_t *p, const paint_t *pt, bool evenodd) {
    if (p->n < 2 || g->cx0 >= g->cx1 || g->cy0 >= g->cy1) return;
    float minx = 1e9f, miny = 1e9f, maxx = -1e9f, maxy = -1e9f;
    for (int i = 0; i < p->n; i++) { minx = MIN(minx, p->p[i].x); maxx = MAX(maxx, p->p[i].x); miny = MIN(miny, p->p[i].y); maxy = MAX(maxy, p->p[i].y); }
    if (!(maxx - minx < 1e7f && maxy - miny < 1e7f)) return;
    int x0 = MAX((int)floorf(minx) + g->ox, g->cx0), x1 = MIN((int)ceilf(maxx) + g->ox, g->cx1), y0 = MAX((int)floorf(miny) + g->oy, g->cy0), y1 = MIN((int)ceilf(maxy) + g->oy, g->cy1);
    int w = x1 - x0; if (w <= 0 || y1 <= y0) return;
    edge_t *e = kmalloc((p->n + p->ns) * sizeof *e); float *a = kzalloc((w + 3) * sizeof *a); u8 *cov = kmalloc(w); int *act = kmalloc((p->n + p->ns) * sizeof *act);
    if (!e || !a || !cov || !act) goto out;
    int ne = 0; float ox = (float)(g->ox - x0), oy = (float)g->oy;
    for (int s = 0; s < p->ns; s++) {
        int b = p->sub[s], en = s + 1 < p->ns ? p->sub[s + 1] : p->n;
        for (int i = b; i < en; i++) {
            pt_t u = p->p[i], v = p->p[i + 1 < en ? i + 1 : b]; if (u.y == v.y) continue;
            float dir = 1; if (u.y > v.y) { pt_t t = u; u = v; v = t; dir = -1; }
            u.y += oy; v.y += oy; if (v.y <= y0 || u.y >= y1) continue;
            float k = (v.x - u.x) / (v.y - u.y); u.x += ox;
            if (u.y < y0) { u.x += k * (y0 - u.y); u.y = (float)y0; }
            e[ne++] = (edge_t){ u.x, k, u.y, MIN(v.y, (float)y1), dir };
        }
    }
    esort(e, ne);
    int na = 0, nx = 0;
    for (int y = y0; y < y1; y++) {
        while (nx < ne && e[nx].y0 < y + 1) act[na++] = nx++;
        if (!na) { if (nx >= ne) break; continue; }
        for (int i = 0; i < na;) {
            edge_t *q = &e[act[i]]; float ya = MAX(q->y0, (float)y), yb = MIN(q->y1, (float)(y + 1));
            if (yb > ya) { float xa = q->x + q->dxdy * (ya - q->y0), xb = q->x + q->dxdy * (yb - q->y0); acc_line(a, w, xa, xb, (yb - ya) * q->dir); }
            if (q->y1 <= y + 1) act[i] = act[--na]; else i++;
        }
        float c = 0; int run = 0, rs = 0;                                               /* solid runs go through the fast path */
        for (int i = 0; i < w; i++) {
            float d = a[i]; a[i] = 0;
            if (d == 0 && i && run) { cov[i] = cov[i - 1]; run++; continue; }
            c += d; float t = fabsf(c); if (evenodd) { t = fmodf(t, 2); if (t > 1) t = 2 - t; }
            u8 v = t >= 0.998f ? 255 : (u8)(t * 255 + 0.5f);
            if (run >= 16) { if (i - run > rs) span(g, y, x0 + rs, i - run - rs, pt, cov + rs, 0); if (cov[i - 1]) span(g, y, x0 + i - run, run, pt, NULL, cov[i - 1]); rs = i; }
            cov[i] = v; run = 1;
        }
        if (run >= 16) { if (w - run > rs) span(g, y, x0 + rs, w - run - rs, pt, cov + rs, 0); if (cov[w - 1]) span(g, y, x0 + w - run, run, pt, NULL, cov[w - 1]); }
        else if (w > rs) span(g, y, x0 + rs, w - rs, pt, cov + rs, 0);
        a[w] = a[w + 1] = a[w + 2] = 0;
    }
out:
    kfree(e); kfree(a); kfree(cov); kfree(act);
}

/* ---- shapes ---- */
paint_t grad_v(int y0, int y1, const u32 cols[2]) { return (paint_t){ .kind = PAINT_LINEAR, .alpha = 255, .y0 = (float)y0, .y1 = (float)y1, .ns = 2, .cols = cols }; }
void gfx_rect(gc_t *g, rect_t r, u32 c) { paint_t p = solid(c); gfx_fill_noaa(g, r, &p); }
static void fill1(gc_t *g, path_t *p, u32 c) { paint_t s = solid(c); gfx_fill(g, p, &s, false); path_free(p); }
void gfx_rrect(gc_t *g, rect_t r, float rad, u32 c) { if (r.w <= 0 || r.h <= 0) return; if (rad < 0.5f) { gfx_rect(g, r, c); return; } path_t p; path_init(&p); path_rrect(&p, r.x, r.y, r.w, r.h, rad, rad); fill1(g, &p, c); }
void gfx_rrect_grad(gc_t *g, rect_t r, float rad, u32 top, u32 bot) { u32 cs[2] = { top, bot }; paint_t s = grad_v(r.y, r.y + r.h, cs); path_t p; path_init(&p); path_rrect(&p, r.x, r.y, r.w, r.h, rad, rad); gfx_fill(g, &p, &s, false); path_free(&p); }
void gfx_rrect_line(gc_t *g, rect_t r, float rad, float w, u32 c) {
    path_t p; path_init(&p); path_rrect(&p, r.x, r.y, r.w, r.h, rad, rad); path_rrect(&p, r.x + w, r.y + w, r.w - 2 * w, r.h - 2 * w, MAX(rad - w, 0), MAX(rad - w, 0));
    paint_t s = solid(c); gfx_fill(g, &p, &s, true); path_free(&p);
}
void gfx_circle(gc_t *g, float x, float y, float r, u32 c) { path_t p; path_init(&p); path_circle(&p, x, y, r); fill1(g, &p, c); }
void gfx_ring(gc_t *g, float x, float y, float r, float w, u32 c) { path_t p; path_init(&p); path_circle(&p, x, y, r + w / 2); path_circle(&p, x, y, MAX(r - w / 2, 0)); paint_t s = solid(c); gfx_fill(g, &p, &s, true); path_free(&p); }
void gfx_arc(gc_t *g, float x, float y, float r, float w, float a0, float sw, u32 c) { path_t p, q; path_init(&p); path_init(&q); path_arc(&p, x, y, r, r, a0, sw, false); path_stroke(&p, &q, w, CAP_ROUND, JOIN_ROUND, 4); path_free(&p); fill1(g, &q, c); }
void gfx_line(gc_t *g, float x0, float y0, float x1, float y1, float w, u32 c) { path_t p, q; path_init(&p); path_init(&q); path_move(&p, x0, y0); path_line(&p, x1, y1); path_stroke(&p, &q, w, CAP_ROUND, JOIN_ROUND, 4); path_free(&p); fill1(g, &q, c); }
void gfx_poly(gc_t *g, const pt_t *v, int n, u32 c) { path_t p; path_init(&p); for (int i = 0; i < n; i++) if (i) path_line(&p, v[i].x, v[i].y); else path_move(&p, v[i].x, v[i].y); path_close(&p); fill1(g, &p, c); }
void gfx_shadow(gc_t *g, rect_t r, float rad, int spread, int alpha) { int n = MIN(spread, 8); for (int i = n; i > 0; i--) { int d = spread * i / n; gfx_rrect(g, R(r.x - d, r.y - d + spread / 3, r.w + 2 * d, r.h + 2 * d), rad + d, with_a(0, MAX(alpha / (n + 1), 1))); } }
void gfx_blit(gc_t *g, const bitmap_t *b, int x, int y, int alpha) {
    int al = alpha * g->alpha >> 8; if (al <= 0 || !b) return;
    int dx = x + g->ox, dy = y + g->oy, x0 = MAX(dx, g->cx0), y0 = MAX(dy, g->cy0), x1 = MIN(dx + b->w, g->cx1), y1 = MIN(dy + b->h, g->cy1);
    for (int yy = y0; yy < y1 && x0 < x1; yy++) {
        const u32 *s = b->px + (yy - dy) * b->stride + x0 - dx; u32 *d = g->bm->px + yy * g->bm->stride + x0; int n = x1 - x0;
        if (al >= 255 && b->opaque) memcpy(d, s, n * 4);
        else if (al >= 255) for (int i = 0; i < n; i++) d[i] = over(d[i], s[i]);
        else for (int i = 0; i < n; i++) d[i] = over(d[i], scale8(s[i], al));
    }
}
void gfx_blit_scaled(gc_t *g, const bitmap_t *b, rect_t r, int alpha, float rad) {
    if (!b || r.w <= 0 || r.h <= 0) return;
    if (r.w == b->w && r.h == b->h && rad < 0.5f) { gfx_blit(g, b, r.x, r.y, alpha); return; }
    float sx = (float)b->w / r.w, sy = (float)b->h / r.h;
    paint_t p = { .kind = PAINT_BITMAP, .alpha = MIN(alpha, 255), .bm = b, .filter = true, .has_inv = true, .inv = { sx, 0, -r.x * sx, 0, sy, -r.y * sy } };
    if (rad < 0.5f) { gfx_fill_noaa(g, r, &p); return; }
    path_t q; path_init(&q); path_rrect(&q, r.x, r.y, r.w, r.h, rad, rad); gfx_fill(g, &q, &p, false); path_free(&q);
}
