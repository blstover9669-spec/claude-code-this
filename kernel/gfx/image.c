/* Image decoders: PNG (all types), JPEG (baseline and progressive), GIF (first frame), BMP. */
#include "gfx.h"
#define MAXPIX (24u << 20)

static u32 be32(const u8 *p) { return (u32)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
static u32 pm(u32 r, u32 g, u32 b, u32 a) { if (a == 255) return 0xFF000000u | r << 16 | g << 8 | b; return a << 24 | (r * a + 127) / 255 << 16 | (g * a + 127) / 255 << 8 | (b * a + 127) / 255; }

/* ---- PNG ---- */
static bitmap_t *png(const u8 *d, u32 len) {
    u32 o = 8, w = 0, h = 0; int bd = 0, ct = 0, il = 0, npal = 0, ntr = 0; u8 pal[768], tr[256]; u8 *z = NULL; u32 zl = 0;
    memset(tr, 255, 256); memset(pal, 0, 768); int key[3] = { -1, -1, -1 };
    while (o + 12 <= len) {
        u32 n = be32(d + o); const u8 *t = d + o + 4, *b = d + o + 8; if (n > len - o - 12) n = len - o - 12;
        if (!memcmp(t, "IHDR", 4) && n >= 13) { w = be32(b); h = be32(b + 4); bd = b[8]; ct = b[9]; il = b[12]; if (!w || !h || w > 16384 || h > 16384 || (u64)w * h > MAXPIX) goto bad; }
        else if (!memcmp(t, "PLTE", 4)) { npal = MIN((int)n / 3, 256); memcpy(pal, b, npal * 3); }
        else if (!memcmp(t, "tRNS", 4)) { ntr = MIN((int)n, 256); if (ct == 3) memcpy(tr, b, ntr); else for (int i = 0; i < 3 && 2 * i + 1 < (int)n; i++) key[i] = b[2 * i] << 8 | b[2 * i + 1]; }
        else if (!memcmp(t, "IDAT", 4)) { if (!z && !(z = kmalloc(len))) goto bad; memcpy(z + zl, b, n); zl += n; }
        else if (!memcmp(t, "IEND", 4)) break;
        o += n + 12;
    }
    static const u8 chn[7] = { 1, 0, 3, 1, 2, 0, 4 };
    if (!z || zl < 6 || ct > 6 || !chn[ct] || (bd != 1 && bd != 2 && bd != 4 && bd != 8 && bd != 16)) goto bad;
    int ch = chn[ct], bpp = MAX(1, ch * bd / 8);
    static const u8 px0[7] = { 0,4,0,2,0,1,0 }, py0[7] = { 0,0,4,0,2,0,1 }, pdx[7] = { 8,8,4,4,2,2,1 }, pdy[7] = { 8,8,8,4,4,2,2 };
    u32 raw = 0; for (int p = 0; p < (il ? 7 : 1); p++) { u32 pw = il ? (w + pdx[p] - 1 - px0[p]) / pdx[p] : w, ph = il ? (h + pdy[p] - 1 - py0[p]) / pdy[p] : h; if (pw && ph) raw += ph * (1 + (pw * ch * bd + 7) / 8); }
    u8 *r = kzalloc(raw + 8); bitmap_t *bm = bmp_new((int)w, (int)h);
    if (!r || !bm) { kfree(r); bmp_free(bm); goto bad; }
    inflate_raw(z + 2, zl - 2, r, raw, NULL); kfree(z); z = NULL;                       /* a truncated file still shows its top part */
    u8 *q = r; bool opaque = true;
    for (int p = 0; p < (il ? 7 : 1); p++) {
        u32 pw = il ? (w + pdx[p] - 1 - px0[p]) / pdx[p] : w, ph = il ? (h + pdy[p] - 1 - py0[p]) / pdy[p] : h, rb = (pw * ch * bd + 7) / 8; if (!pw || !ph) continue;
        u8 *prev = NULL;
        for (u32 y = 0; y < ph; y++) {
            u8 f = *q++, *c = q;
            for (u32 i = 0; i < rb; i++) {
                int a = i >= (u32)bpp ? c[i - bpp] : 0, u = prev ? prev[i] : 0, ul = prev && i >= (u32)bpp ? prev[i - bpp] : 0;
                switch (f) { case 1: c[i] += a; break; case 2: c[i] += u; break; case 3: c[i] += (a + u) / 2; break;
                case 4: { int e = a + u - ul, pa = e > a ? e - a : a - e, pb = e > u ? e - u : u - e, pc = e > ul ? e - ul : ul - e; c[i] += pa <= pb && pa <= pc ? a : pb <= pc ? u : ul; } }
            }
            prev = c; q += rb;
            u32 *out = bm->px + (il ? py0[p] + y * pdy[p] : y) * bm->stride;
            for (u32 x = 0; x < pw; x++) {
                u32 v[4] = {0}; for (int k = 0; k < ch; k++) { if (bd == 8) v[k] = c[x * ch + k]; else if (bd == 16) v[k] = c[2 * (x * ch + k)] << 8 | c[2 * (x * ch + k) + 1]; else v[k] = c[x * bd / 8] >> (8 - bd - (x * bd & 7)) & ((1 << bd) - 1); }
                u32 rr, gg, bb, aa = 255;
                if (ct == 3) { rr = pal[v[0] * 3]; gg = pal[v[0] * 3 + 1]; bb = pal[v[0] * 3 + 2]; aa = tr[v[0]]; }
                else {
                    if (key[0] >= 0 && (int)v[0] == key[0] && (ch < 3 || ((int)v[1] == key[1] && (int)v[2] == key[2]))) aa = 0;
                    if (bd == 16) for (int k = 0; k < ch; k++) v[k] >>= 8; else if (bd < 8) v[0] = v[0] * 255 / ((1 << bd) - 1);
                    if (ch >= 3) { rr = v[0]; gg = v[1]; bb = v[2]; if (ch == 4) aa = v[3]; } else { rr = gg = bb = v[0]; if (ch == 2) aa = v[1]; }
                }
                if (aa != 255) opaque = false;
                out[il ? px0[p] + x * pdx[p] : x] = pm(rr, gg, bb, aa);
            }
        }
    }
    bm->opaque = opaque; kfree(r); return bm;
bad:
    kfree(z); return NULL;
}

/* ---- JPEG ---- */
typedef struct { u8 len[256], sym[256]; u16 fast[512]; int maxc[18], off[17]; bool ok; } jh_t;
typedef struct { int id, hs, vs, tq, td, ta, bw, bh, pred; i16 *co; u8 *px; } jc_t;
typedef struct { const u8 *p, *e; u32 bits; int nb; int marker; jh_t dc[4], ac[4]; u16 q[4][64]; jc_t c[4]; int nc, w, h, hm, vm, mw, mh, ri, eobrun; bool prog; } jpg_t;
static const u8 zz[64] = { 0,1,8,16,9,2,3,10,17,24,32,25,18,11,4,5,12,19,26,33,40,48,41,34,27,20,13,6,7,14,21,28,35,42,49,56,57,50,43,36,29,22,15,23,30,37,44,51,58,59,52,45,38,31,39,46,53,60,61,54,47,55,62,63 };
static void jfill(jpg_t *j) { while (j->nb <= 24) { u32 b = 0; if (!j->marker && j->p < j->e) { b = *j->p++; if (b == 0xFF) { while (j->p < j->e && *j->p == 0xFF) j->p++; u8 m = j->p < j->e ? *j->p++ : 0xD9; if (m) { j->marker = m; b = 0; } } } j->bits |= b << (24 - j->nb); j->nb += 8; } }
static int jbits(jpg_t *j, int n) { if (!n) return 0; if (j->nb < n) jfill(j); u32 v = j->bits >> (32 - n); j->bits <<= n; j->nb -= n; return (int)v; }
static int jext(jpg_t *j, int n) { if (!n) return 0; int v = jbits(j, n); return v < 1 << (n - 1) ? v - (1 << n) + 1 : v; }
static int jhuff(jpg_t *j, jh_t *h) {
    if (j->nb < 16) jfill(j);
    u16 f = h->fast[j->bits >> 23]; if (f) { int l = f >> 8; j->bits <<= l; j->nb -= l; return f & 255; }
    for (int l = 10; l <= 16; l++) { int c = (int)(j->bits >> (32 - l)); if (c < h->maxc[l]) { j->bits <<= l; j->nb -= l; return h->sym[(c + h->off[l]) & 255]; } }
    j->bits = 0; j->nb = 0; return 0;
}
static void jblock(jpg_t *j, jc_t *c, i16 *b, int ss, int se, int ah, int al) {
    jh_t *dc = &j->dc[c->td], *ac = &j->ac[c->ta];
    if (!j->prog) {
        c->pred += jext(j, jhuff(j, dc) & 15); b[0] = (i16)c->pred;
        for (int k = 1; k < 64;) { int rs = jhuff(j, ac), r = rs >> 4, s = rs & 15; if (!s) { if (r < 15) break; k += 16; continue; } k += r; if (k > 63) break; b[zz[k++]] = (i16)jext(j, s); }
        return;
    }
    if (!ss) { if (!ah) { c->pred += jext(j, jhuff(j, dc) & 15); b[0] = (i16)(c->pred * (1 << al)); } else if (jbits(j, 1)) b[0] |= (i16)(1 << al); return; }
    if (!ah) {
        if (j->eobrun) { j->eobrun--; return; }
        for (int k = ss; k <= se;) { int rs = jhuff(j, ac), r = rs >> 4, s = rs & 15; if (!s) { if (r < 15) { j->eobrun = (1 << r) - 1 + (r ? jbits(j, r) : 0); return; } k += 16; continue; } k += r; if (k > 63) return; b[zz[k++]] = (i16)(jext(j, s) * (1 << al)); }
        return;
    }
    int p1 = 1 << al, k = ss;
    if (!j->eobrun) for (; k <= se; k++) {
        int rs = jhuff(j, ac), r = rs >> 4, s = rs & 15, v = 0;
        if (!s) { if (r < 15) { j->eobrun = (1 << r) + (r ? jbits(j, r) : 0); break; } } else v = jbits(j, 1) ? p1 : -p1;
        for (; k <= se; k++) { i16 *q = &b[zz[k]]; if (*q) { if (jbits(j, 1) && !(*q & p1)) *q += (i16)(*q > 0 ? p1 : -p1); } else { if (!r) { if (v) *q = (i16)v; break; } r--; } }
        if (j->marker && j->nb <= 0) return;
    }
    if (j->eobrun) { for (; k <= se; k++) { i16 *q = &b[zz[k]]; if (*q && jbits(j, 1) && !(*q & p1)) *q += (i16)(*q > 0 ? p1 : -p1); } j->eobrun--; }
}
static void idct(const i16 *c, const u16 *q, u8 *o, int st) {
    float t[64]; static const float C1 = 0.98078528f, C2 = 0.92387953f, C3 = 0.83146961f, C5 = 0.55557023f, C6 = 0.38268343f, C7 = 0.19509032f, R2 = 0.70710678f;
    for (int i = 0; i < 8; i++) {
        float s0 = c[i] * q[i], s1 = c[8 + i] * q[8 + i], s2 = c[16 + i] * q[16 + i], s3 = c[24 + i] * q[24 + i], s4 = c[32 + i] * q[32 + i], s5 = c[40 + i] * q[40 + i], s6 = c[48 + i] * q[48 + i], s7 = c[56 + i] * q[56 + i];
        float a = (s0 + s4) * R2, b = (s0 - s4) * R2, e = s2 * C2 + s6 * C6, f = s2 * C6 - s6 * C2, p0 = a + e, p3 = a - e, p1 = b + f, p2 = b - f;
        float o0 = s1 * C1 + s3 * C3 + s5 * C5 + s7 * C7, o1 = s1 * C3 - s3 * C7 - s5 * C1 - s7 * C5, o2 = s1 * C5 - s3 * C1 + s5 * C7 + s7 * C3, o3 = s1 * C7 - s3 * C5 + s5 * C3 - s7 * C1;
        t[i] = p0 + o0; t[56 + i] = p0 - o0; t[8 + i] = p1 + o1; t[48 + i] = p1 - o1; t[16 + i] = p2 + o2; t[40 + i] = p2 - o2; t[24 + i] = p3 + o3; t[32 + i] = p3 - o3;
    }
    for (int i = 0; i < 8; i++) {
        float *s = t + 8 * i, a = (s[0] + s[4]) * R2, b = (s[0] - s[4]) * R2, e = s[2] * C2 + s[6] * C6, f = s[2] * C6 - s[6] * C2, p0 = a + e, p3 = a - e, p1 = b + f, p2 = b - f;
        float o0 = s[1] * C1 + s[3] * C3 + s[5] * C5 + s[7] * C7, o1 = s[1] * C3 - s[3] * C7 - s[5] * C1 - s[7] * C5, o2 = s[1] * C5 - s[3] * C1 + s[5] * C7 + s[7] * C3, o3 = s[1] * C7 - s[3] * C5 + s[5] * C3 - s[7] * C1;
        float v[8] = { p0 + o0, p1 + o1, p2 + o2, p3 + o3, p3 - o3, p2 - o2, p1 - o1, p0 - o0 };
        for (int k = 0; k < 8; k++) { int x = (int)(v[k] * 0.25f + 128.5f); o[i * st + k] = (u8)CLAMP(x, 0, 255); }
    }
}
static bitmap_t *jpeg(const u8 *d, u32 len) {
    jpg_t *j = kzalloc(sizeof *j); bitmap_t *bm = NULL; if (!j) return NULL;
    const u8 *p = d + 2, *e = d + len; bool got = false, fail = false;
    while (p + 4 <= e && !fail) {
        if (*p != 0xFF) { p++; continue; }
        u8 m = p[1]; if (m == 0xFF || !m || (m >= 0xD0 && m <= 0xD8)) { p += m == 0xFF ? 1 : 2; continue; }
        if (m == 0xD9) break;
        u32 l = p[2] << 8 | p[3]; const u8 *s = p + 4, *se = p + 2 + l; if (se > e) break;
        p = se;
        if (m == 0xDB) while (s < se) { int pq = *s >> 4, t = *s++ & 3; for (int i = 0; i < 64 && s < se; i++) { j->q[t][zz[i]] = pq ? s[0] << 8 | s[1] : s[0]; s += pq ? 2 : 1; } }
        else if (m == 0xC4) while (s + 17 <= se) {
            jh_t *h = (*s >> 4 ? j->ac : j->dc) + (*s & 3); s++; int n = 0, code = 0, k = 0; memset(h->fast, 0, sizeof h->fast); const u8 *cn = s; s += 16;
            for (int i = 0; i < 16; i++) n += cn[i]; if (n > 256 || s + n > se) { fail = true; break; } memcpy(h->sym, s, n); s += n;
            for (int b = 1; b <= 16; b++) { h->off[b] = k - code; for (int i = 0; i < cn[b - 1]; i++, k++, code++) if (b <= 9) for (int f = 0; f < 1 << (9 - b); f++) h->fast[((code << (9 - b)) | f) & 511] = (u16)(b << 8 | h->sym[k]); h->maxc[b] = code; code <<= 1; }
        }
        else if (m == 0xDD) j->ri = s[0] << 8 | s[1];
        else if (m == 0xC0 || m == 0xC1 || m == 0xC2) {
            if (j->nc) { fail = true; break; }
            j->prog = m == 0xC2; j->h = s[1] << 8 | s[2]; j->w = s[3] << 8 | s[4]; j->nc = s[5]; if (s[0] != 8 || (j->nc != 1 && j->nc != 3 && j->nc != 4) || !j->w || !j->h || (u32)j->w * j->h > MAXPIX) { fail = true; break; }
            for (int i = 0; i < j->nc; i++) { jc_t *c = &j->c[i]; c->id = s[6 + 3 * i]; c->hs = s[7 + 3 * i] >> 4; c->vs = s[7 + 3 * i] & 15; c->tq = s[8 + 3 * i] & 3; if (!c->hs || !c->vs || c->hs > 4 || c->vs > 4) fail = true; j->hm = MAX(j->hm, c->hs); j->vm = MAX(j->vm, c->vs); }
            if (fail) break;
            j->mw = (j->w + 8 * j->hm - 1) / (8 * j->hm); j->mh = (j->h + 8 * j->vm - 1) / (8 * j->vm);
            for (int i = 0; i < j->nc; i++) { jc_t *c = &j->c[i]; c->bw = j->mw * c->hs; c->bh = j->mh * c->vs; if (!(c->co = kzalloc((u32)c->bw * c->bh * 128))) fail = true; }
        } else if (m == 0xDA && j->nc) {
            int n = s[0]; jc_t *sc[4]; int ns = 0;
            for (int i = 0; i < n && i < 4; i++) for (int k = 0; k < j->nc; k++) if (j->c[k].id == s[1 + 2 * i]) { j->c[k].td = s[2 + 2 * i] >> 4 & 3; j->c[k].ta = s[2 + 2 * i] & 3; sc[ns++] = &j->c[k]; break; }
            if (!ns) break;
            int ss = s[1 + 2 * n], sen = s[2 + 2 * n], ah = s[3 + 2 * n] >> 4, al = s[3 + 2 * n] & 15; if (sen > 63) sen = 63;
            j->p = p; j->e = e; j->bits = 0; j->nb = 0; j->marker = 0; j->eobrun = 0; for (int i = 0; i < 4; i++) j->c[i].pred = 0;
            int mx = j->mw, my = j->mh; bool single = ns == 1; if (single) { mx = (((j->w * sc[0]->hs + j->hm - 1) / j->hm) + 7) / 8; my = (((j->h * sc[0]->vs + j->vm - 1) / j->vm) + 7) / 8; }
            int cnt = 0; got = true;
            for (int y = 0; y < my; y++) for (int x = 0; x < mx; x++) {
                if (j->ri && cnt && cnt % j->ri == 0) {                                 /* restart marker */
                    if (!j->marker) while (j->p + 1 < j->e && !(j->p[0] == 0xFF && j->p[1] >= 0xD0 && j->p[1] <= 0xD7)) j->p++;
                    if (!j->marker && j->p + 1 < j->e) j->p += 2;
                    j->marker = 0; j->bits = 0; j->nb = 0; j->eobrun = 0; for (int i = 0; i < 4; i++) j->c[i].pred = 0;
                }
                cnt++;
                if (single) jblock(j, sc[0], sc[0]->co + 64 * (y * sc[0]->bw + x), ss, sen, ah, al);
                else for (int i = 0; i < ns; i++) for (int v = 0; v < sc[i]->vs; v++) for (int h = 0; h < sc[i]->hs; h++) jblock(j, sc[i], sc[i]->co + 64 * ((y * sc[i]->vs + v) * sc[i]->bw + x * sc[i]->hs + h), ss, sen, ah, al);
            }
            p = j->marker ? j->p - 2 : j->p; while (p + 1 < e && !(p[0] == 0xFF && p[1] && p[1] != 0xFF && !(p[1] >= 0xD0 && p[1] <= 0xD7))) p++;
        }
    }
    if (got && !fail) {
        for (int i = 0; i < j->nc && !fail; i++) { jc_t *c = &j->c[i]; if (!(c->px = kmalloc((u32)c->bw * c->bh * 64))) { fail = true; break; } for (int y = 0; y < c->bh; y++) for (int x = 0; x < c->bw; x++) idct(c->co + 64 * (y * c->bw + x), j->q[c->tq], c->px + y * 8 * c->bw * 8 + x * 8, c->bw * 8); }
        if (!fail && (bm = bmp_new(j->w, j->h))) {
            bm->opaque = true;
            for (int y = 0; y < j->h; y++) { const u8 *r[4]; int xs[4]; for (int i = 0; i < j->nc; i++) { r[i] = j->c[i].px + (y * j->c[i].vs / j->vm) * j->c[i].bw * 8; xs[i] = j->c[i].hs; }
                u32 *o = bm->px + y * bm->stride;
                for (int x = 0; x < j->w; x++) {
                    int Y = r[0][x * xs[0] / j->hm]; if (j->nc == 1) { o[x] = 0xFF000000u | Y * 0x10101; continue; }
                    int cb = r[1][x * xs[1] / j->hm] - 128, cr = r[2][x * xs[2] / j->hm] - 128;
                    int R_ = Y + ((91881 * cr + 32768) >> 16), G = Y - ((22554 * cb + 46802 * cr + 32768) >> 16), B = Y + ((116130 * cb + 32768) >> 16);
                    R_ = CLAMP(R_, 0, 255); G = CLAMP(G, 0, 255); B = CLAMP(B, 0, 255);
                    if (j->nc == 4) { int K = r[3][x * xs[3] / j->hm]; R_ = R_ * K / 255; G = G * K / 255; B = B * K / 255; }
                    o[x] = 0xFF000000u | (u32)R_ << 16 | (u32)G << 8 | (u32)B;
                } }
        }
    }
    for (int i = 0; i < 4; i++) { kfree(j->c[i].co); kfree(j->c[i].px); }
    kfree(j); return bm;
}

/* ---- GIF (first frame) ---- */
static bitmap_t *gif(const u8 *d, u32 len) {
    if (len < 14) return NULL;
    int W = d[6] | d[7] << 8, H = d[8] | d[9] << 8, tr = -1; u32 o = 13; const u8 *gp = NULL; if (d[10] & 0x80) { gp = d + 13; o += 3u << ((d[10] & 7) + 1); }
    while (o + 10 < len) {
        if (d[o] == 0x21) { if (d[o + 1] == 0xF9 && (d[o + 3] & 1)) tr = d[o + 6]; o += 2; while (o < len && d[o]) o += d[o] + 1; o++; continue; }
        if (d[o] != 0x2C) return NULL;
        int x0 = d[o + 1] | d[o + 2] << 8, y0 = d[o + 3] | d[o + 4] << 8, w = d[o + 5] | d[o + 6] << 8, h = d[o + 7] | d[o + 8] << 8, fl = d[o + 9]; const u8 *pal = gp; o += 10;
        if (fl & 0x80) { pal = d + o; o += 3u << ((fl & 7) + 1); }
        if (!pal || o >= len || !w || !h) return NULL;
        bitmap_t *b = bmp_new(W, H); u16 *pre = kmalloc(4096 * 2); u8 *suf = kmalloc(4096), *stk = kmalloc(4097); if (!b || !pre || !suf || !stk) { bmp_free(b); kfree(pre); kfree(suf); kfree(stk); return NULL; }
        int mc = d[o++], clr = 1 << mc, cs = mc + 1, nx = clr + 2, old = -1, first = 0, n = 0, blk = 0, x = 0, y = 0, pass = 0; u32 bits = 0;
        for (int i = 0; i < clr && i < 4096; i++) suf[i] = (u8)i;
        static const u8 is[4] = { 0, 4, 2, 1 }, in[4] = { 8, 8, 4, 2 };
        for (;;) {
            while (n < cs) { if (!blk) { if (o >= len || !(blk = d[o++])) goto done; } if (o >= len) goto done; bits |= (u32)d[o++] << n; n += 8; blk--; }
            int c = (int)(bits & ((1u << cs) - 1)); bits >>= cs; n -= cs;
            if (c == clr) { cs = mc + 1; nx = clr + 2; old = -1; continue; }
            if (c == clr + 1) break;
            int sp = 0, k = c; if (old < 0) { if (c >= clr) break; first = c; stk[sp++] = (u8)c; } else { if (c >= nx) { if (c > nx) break; stk[sp++] = (u8)first; k = old; } while (k >= clr && sp < 4096) { stk[sp++] = suf[k]; k = pre[k]; } first = suf[k]; stk[sp++] = (u8)first; if (nx < 4096) { pre[nx] = (u16)old; suf[nx++] = (u8)first; if (nx == 1 << cs && cs < 12) cs++; } }
            old = c;
            while (sp) { int v = stk[--sp]; if (y < h) { int px = x0 + x, py = y0 + y; if (px < W && py < H && v != tr) b->px[py * b->stride + px] = 0xFF000000u | pal[3 * v] << 16 | pal[3 * v + 1] << 8 | pal[3 * v + 2]; }
                if (++x == w) { x = 0; if (fl & 0x40) { y += in[pass]; while (y >= h && pass < 3) y = is[++pass]; } else y++; } }
        }
    done:
        kfree(pre); kfree(suf); kfree(stk); return b;
    }
    return NULL;
}
static bitmap_t *bmpf(const u8 *d, u32 len) {
    if (len < 54) return NULL;
    u32 off = *(u32 *)(d + 10); int w = *(i32 *)(d + 18), h = *(i32 *)(d + 22), bpp = d[28]; bool up = h > 0; if (!up) h = -h;
    if ((bpp != 24 && bpp != 32) || w <= 0 || w > 16384 || h > 16384) return NULL;
    u32 st = (w * bpp / 8 + 3) & ~3u; if ((u64)off + (u64)st * h > len) return NULL;
    bitmap_t *b = bmp_new(w, h); if (!b) return NULL; b->opaque = true;
    for (int y = 0; y < h; y++) { const u8 *s = d + off + (up ? h - 1 - y : y) * st; for (int x = 0; x < w; x++, s += bpp / 8) b->px[y * b->stride + x] = 0xFF000000u | s[2] << 16 | s[1] << 8 | s[0]; }
    return b;
}
bitmap_t *img_decode(const u8 *d, u32 n) {
    if (n > 24 && !memcmp(d, "\x89PNG", 4)) return png(d, n);
    if (n > 24 && d[0] == 0xFF && d[1] == 0xD8) return jpeg(d, n);
    if (n > 24 && !memcmp(d, "GIF8", 4)) return gif(d, n);
    if (n > 54 && d[0] == 'B' && d[1] == 'M') return bmpf(d, n);
    if (n > 30 && !memcmp(d, "RIFF", 4)) return webp_decode(d, n);
    return NULL;
}
bitmap_t *img_scale(const bitmap_t *s, int w, int h) {                                  /* box filter down, bilinear up */
    bitmap_t *b = bmp_new(w, h); if (!b) return NULL; b->opaque = s->opaque;
    if (w >= s->w && h >= s->h) { gc_t g = gc_for(b); gfx_blit_scaled(&g, s, R(0, 0, w, h), 255, 0); return b; }
    for (int y = 0; y < h; y++) {
        int y0 = y * s->h / h, y1 = MAX(y0 + 1, (y + 1) * s->h / h);
        for (int x = 0; x < w; x++) {
            int x0 = x * s->w / w, x1 = MAX(x0 + 1, (x + 1) * s->w / w); u32 a[4] = {0}, n = 0;
            for (int v = y0; v < y1; v++) for (int u = x0; u < x1; u++, n++) { u32 c = s->px[v * s->stride + u]; for (int k = 0; k < 4; k++) a[k] += c >> (8 * k) & 255; }
            b->px[y * b->stride + x] = (a[3] + n / 2) / n << 24 | (a[2] + n / 2) / n << 16 | (a[1] + n / 2) / n << 8 | (a[0] + n / 2) / n;
        }
    }
    return b;
}

/* ---- PNG writer ---- */
static void put32(str_t *o, u32 v) { char b[4] = { (char)(v >> 24), (char)(v >> 16), (char)(v >> 8), (char)v }; str_putn(o, b, 4); }
static void chunk(str_t *o, const char *ty, const void *d, u32 n) { put32(o, n); int at = o->len; str_putn(o, ty, 4); str_putn(o, d, (int)n); put32(o, crc32(0, o->s + at, n + 4)); }
bool img_png(const bitmap_t *b, str_t *o) {                                               /* appends a PNG file */
    u32 bpp = b->opaque ? 3 : 4, row = b->w * bpp + 1; u8 *raw = kmalloc(row * b->h + 8), *z; if (!raw) return false; for (int y = 0; y < b->h; y++) { u8 *q = raw + y * row; *q++ = 1; u8 pv[4] = {0}; for (int x = 0; x < b->w; x++) { u32 c = b->px[y * b->stride + x], a = b->opaque ? 255 : c >> 24; u8 v[4] = { (u8)(c >> 16), (u8)(c >> 8), (u8)c, (u8)a }; if (a && a < 255) for (int k = 0; k < 3; k++) v[k] = (u8)MIN((v[k] * 255 + a / 2) / a, 255u); for (u32 k = 0; k < bpp; k++) { *q++ = (u8)(v[k] - pv[k]); pv[k] = v[k]; } } }
    int n = deflate_raw(raw, row * b->h, &z); u32 s1 = 1, s2 = 0; for (u32 i = 0; i < row * b->h; i++) { s1 = (s1 + raw[i]) % 65521; s2 = (s2 + s1) % 65521; } kfree(raw); if (n < 0) return false; u8 *zz = kmalloc(n + 6); if (!zz) { kfree(z); return false; } zz[0] = 0x78; zz[1] = 0x01; memcpy(zz + 2, z, n); u32 ad = s2 << 16 | s1; for (int i = 0; i < 4; i++) zz[n + 2 + i] = (u8)(ad >> (24 - 8 * i)); kfree(z);
    str_putn(o, "\x89PNG\r\n\x1a\n", 8); u8 h[13] = { (u8)(b->w >> 24), (u8)(b->w >> 16), (u8)(b->w >> 8), (u8)b->w, (u8)(b->h >> 24), (u8)(b->h >> 16), (u8)(b->h >> 8), (u8)b->h, 8, (u8)(bpp == 4 ? 6 : 2), 0, 0, 0 }; chunk(o, "IHDR", h, 13); chunk(o, "IDAT", zz, (u32)n + 6); chunk(o, "IEND", "", 0); kfree(zz); return true;
}
