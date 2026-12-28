#include "res.h"
static u32 r16(const u8 *p) { return p[0] | p[1] << 8; }
static u32 r32(const u8 *p) { return *(const u32 *)p; }

/* ---- string pools ---- */
bool pool_init(pool_t *p, const u8 *d, u32 max) {
    memset(p, 0, sizeof *p); if (max < 28 || r16(d) != 1 || r32(d + 4) > max) return false;
    p->d = d; p->n = r32(d + 8); p->ns = r32(d + 12); p->flags = r32(d + 16); p->off = (const u32 *)(d + r16(d + 2)); p->soff = p->off + p->n; p->str = d + r32(d + 20); p->sty = d + r32(d + 24); return p->n * 4 <= max;
}
int pool_get(const pool_t *p, u32 i, char *o, int cap) {
    if (!p->d || i >= p->n) { if (cap) o[0] = 0; return -1; } const u8 *s = p->str + p->off[i];
    if (p->flags & 256) { if (*s++ & 128) s++; u32 n = *s++; if (n & 128) n = (n & 127) << 8 | *s++; n = MIN(n, (u32)cap - 1); memcpy(o, s, n); o[n] = 0; return (int)n; }
    u32 n = r16(s); s += 2; if (n & 0x8000) { n = (n & 0x7FFF) << 16 | r16(s); s += 2; } int k = 0; for (u32 j = 0; j < n && k < cap - 5; j++) { u32 c = r16(s + 2 * j); if (c >= 0xD800 && c < 0xDC00 && j + 1 < n) { c = 0x10000 + ((c & 1023) << 10) + (r16(s + 2 * ++j) & 1023); } k += utf8_put(o + k, c); } o[k] = 0; return k;
}

/* ---- table files ---- */
rfile_t *rfile_open(const u8 *zip, u32 len, const char *path) {
    rfile_t *f = kzalloc(sizeof *f); if (!f) return NULL; strlcpy(f->path, path, sizeof f->path); if (!zip_open(&f->z, zip, len)) { kfree(f); return NULL; }
    int i = zip_find(&f->z, "resources.arsc"); if (i < 0) return f;
    zent_t *e = &f->z.e[i]; if (e->method == 0 && !((u32)(zip + e->off) & 3)) { f->arsc = (u8 *)zip + e->off; f->alen = e->usize; } else if (!zip_read(&f->z, i, &f->arsc, &f->alen)) f->own_arsc = true; else return f;
    const u8 *d = f->arsc; if (f->alen < 12 || r16(d) != 2) return f;
    for (u32 o = r16(d + 2); o + 8 <= f->alen;) {
        u32 ty = r16(d + o), sz = r32(d + o + 4); if (sz < 8 || o + sz > f->alen) break;
        if (ty == 1 && !f->pool.d) pool_init(&f->pool, d + o, sz);
        else if (ty == 0x200 && f->npkg < 4) {
            rpkg_t *p = kzalloc(sizeof *p); const u8 *c = d + o; p->chunk = c; p->id = r32(c + 8); for (int k = 0; k < 127; k++) p->name[k] = (char)c[12 + 2 * k]; pool_init(&p->types, c + r32(c + 268), sz - r32(c + 268)); pool_init(&p->keys, c + r32(c + 276), sz - r32(c + 276));
            for (u32 q = r16(c + 2); q + 8 <= sz;) { const u8 *t = c + q; u32 t2 = r16(t), s2 = r32(t + 4); if (s2 < 8 || q + s2 > sz) break; if (t2 == 0x202) { rtype_t *y = &p->ty[t[8]]; y->nspec = r32(t + 12); y->spec = t + r16(t + 2); } else if (t2 == 0x201) { rtype_t *y = &p->ty[t[8]]; if (y->nt < 80) y->t[y->nt++] = t; } q += s2; }
            f->pkg[f->npkg++] = p;
        }
        o += sz;
    }
    return f;
}
void rfile_close(rfile_t *f) { if (!f) return; for (int i = 0; i < f->npkg; i++) kfree(f->pkg[i]); if (f->own_arsc) kfree(f->arsc); zip_close(&f->z); kfree(f); }

/* ---- choosing the best configuration ---- */
static bool cmatch(const u8 *c, const rcfg_t *q) {
    u32 sz = r32(c); if (r16(c + 4) && r16(c + 4) != q->mcc) return false; if (r16(c + 6) && r16(c + 6) != q->mnc) return false;
    if (c[8] && (c[8] != (u8)q->lang[0] || c[9] != (u8)q->lang[1])) return false; if (c[8] && c[10] && (c[10] != (u8)q->country[0] || c[11] != (u8)q->country[1])) return false;
    if (sz >= 32) { u8 l = c[28], m = c[29]; if ((l & 0xC0) && (l & 0xC0) != (q->layout & 0xC0)) return false; if ((l & 15) > (q->layout & 15)) return false; if ((l & 0x30) && (l & 0x30) != (q->layout & 0x30)) return false; if ((m & 15) && (m & 15) != (q->uimode & 15)) return false; if ((m & 0x30) && (m & 0x30) != (q->uimode & 0x30)) return false; if (r16(c + 30) > q->swdp) return false; }
    if (sz >= 36) { if (r16(c + 32) > q->wdp || r16(c + 34) > q->hdp) return false; }
    if (sz >= 53 && (c[52] & 3) == 2) return false;                                       /* round screens only */
    if (c[12] && c[12] != q->orient) return false; if (c[13] && c[13] != q->touch) return false; if (c[16] && c[16] != q->kbd && !(c[16] == 1 && q->kbd != 1 ? false : false)) return false; if ((c[18] & 3) && (c[18] & 3) != (q->inflags & 3)) return false; if (c[17] && c[17] != q->nav) return false;
    if (r16(c + 20) > q->w || r16(c + 22) > q->h) return false; if (r16(c + 24) > q->sdk) return false; return true;
}
static bool cbetter(const u8 *a, const u8 *b, const rcfg_t *q, int dens) {                 /* a better than b? */
    if (!b) return true; u32 sa = r32(a), sb = r32(b);
#define PICK(x, y) do { u32 x_ = (x), y_ = (y); if (x_ != y_) return x_ > y_; } while (0)
    PICK(r16(a + 4) != 0, r16(b + 4) != 0); PICK(r16(a + 6) != 0, r16(b + 6) != 0); PICK((a[8] != 0) * 2 + (a[10] != 0), (b[8] != 0) * 2 + (b[10] != 0));
    u8 la = sa >= 32 ? a[28] : 0, lb = sb >= 32 ? b[28] : 0, ma = sa >= 32 ? a[29] : 0, mb = sb >= 32 ? b[29] : 0; PICK((la & 0xC0) != 0, (lb & 0xC0) != 0); PICK(sa >= 32 ? r16(a + 30) : 0, sb >= 32 ? r16(b + 30) : 0);
    u32 wa = sa >= 36 ? r16(a + 32) + r16(a + 34) : 0, wb = sb >= 36 ? r16(b + 32) + r16(b + 34) : 0; PICK(wa, wb); PICK(la & 15, lb & 15); PICK((la & 0x30) != 0, (lb & 0x30) != 0); PICK(a[12] != 0, b[12] != 0); PICK((ma & 15) != 0, (mb & 15) != 0); PICK((ma & 0x30) != 0, (mb & 0x30) != 0);
    int da = (int)r16(a + 14), db = (int)r16(b + 14); if (da != db) { if (!da) da = 160; if (!db) db = 160; if (da == 0xFFFE) return true; if (db == 0xFFFE) return false; if (da == 0xFFFF) da = dens; if (db == 0xFFFF) db = dens; bool g = da > db; int hi = g ? da : db, lo = g ? db : da; if (hi != lo) { if (dens >= hi) return g; if (lo >= dens) return !g; return ((2 * lo) - dens) * hi > dens * dens ? !g : g; } }
    PICK(a[13] != 0, b[13] != 0); PICK(a[16] != 0, b[16] != 0); PICK(a[17] != 0, b[17] != 0); PICK(r16(a + 20) + r16(a + 22), r16(b + 20) + r16(b + 22)); PICK(r16(a + 24), r16(b + 24)); return false;
}
static const u8 *find_entry(rtab_t *t, u32 id, int dens, int *cookie, const u8 **cfg, u32 *flags) {
    u32 pi = id >> 24, ti = id >> 16 & 255, ei = id & 0xFFFF; const u8 *best = NULL, *bc = NULL; if (!dens) dens = t->cfg.density ? t->cfg.density : 160;
    for (int k = t->n - 1; k >= 0; k--) { rfile_t *f = t->f[k]; for (int p = 0; f && p < f->npkg; p++) {
        if (f->pkg[p]->id != pi) continue; rtype_t *y = &f->pkg[p]->ty[ti]; if (ei < y->nspec) *flags |= r32(y->spec + 4 * ei);
        for (int i = 0; i < y->nt; i++) {
            const u8 *c = y->t[i]; u32 cnt = r32(c + 12), es = r32(c + 16), hs = r16(c + 2); const u8 *e = NULL, *cf = c + 20;
            if (c[9] & 1) { const u8 *s = c + hs; for (u32 q = 0; q < cnt; q++) if (r16(s + 4 * q) == ei) { e = c + es + r16(s + 4 * q + 2) * 4; break; } } else if (c[9] & 2) { if (ei < cnt && r16(c + hs + 2 * ei) != 0xFFFF) e = c + es + r16(c + hs + 2 * ei) * 4; } else if (ei < cnt && r32(c + hs + 4 * ei) != 0xFFFFFFFFu) e = c + es + r32(c + hs + 4 * ei);
            if (!e || !cmatch(cf, &t->cfg) || !cbetter(cf, bc, &t->cfg, dens)) continue; best = e; bc = cf; *cookie = k; *cfg = cf;
        }
        if (best) return best;
    } }
    return best;
}
bool res_value(rtab_t *t, u32 id, int dens, rval_t *v) {
    int ck = -1; const u8 *cf = NULL; u32 fl = 0; const u8 *e = find_entry(t, id, dens, &ck, &cf, &fl); if (!e) return false; u32 ef = r16(e + 2); if (ef & 1) return false;
    v->cookie = ck; v->resid = id; v->flags = fl & 0x3FFFFFFF; v->density = (u16)r16(cf + 14); if (ef & 8) { v->type = (u8)(ef >> 8); v->data = r32(e + 4); } else { v->type = e[8 + 3]; v->data = r32(e + 12); } return true;
}
bool res_resolve(rtab_t *t, rval_t *v) { for (int i = 0; i < 20 && v->type == RV_REF && v->data; i++) { rval_t n; u32 id = v->data; if (!res_value(t, id, 0, &n)) { v->resid = id; return false; } n.flags |= v->flags; *v = n; } return true; }
bool res_get(rtab_t *t, u32 id, rval_t *v) { return res_value(t, id, 0, v) && (res_resolve(t, v), true); }
static void bput(bag_t *b, u32 name, const rval_t *v) { int lo = 0, hi = b->n; while (lo < hi) { int m = (lo + hi) / 2; if (b->m[m].name < name) lo = m + 1; else hi = m; } if (lo < b->n && b->m[lo].name == name) { b->m[lo].v = *v; return; } if (b->n == b->cap) { b->cap = MAX(16, b->cap * 2); b->m = krealloc(b->m, b->cap * sizeof(rmap_t)); } memmove(b->m + lo + 1, b->m + lo, (b->n - lo) * sizeof(rmap_t)); b->m[lo] = (rmap_t){ name, *v }; b->n++; }
static bool bag(rtab_t *t, u32 id, bag_t *b, int depth) {
    int ck = -1; const u8 *cf = NULL; u32 fl = 0; if (depth > 30) return false; const u8 *e = find_entry(t, id, 0, &ck, &cf, &fl); if (!e || !(r16(e + 2) & 1)) return false; b->flags |= fl & 0x3FFFFFFF;
    u32 par = r32(e + 8), n = r32(e + 12); if (par) { rval_t v; u32 p = par; for (int i = 0; i < 10 && res_value(t, p, 0, &v) && v.type == RV_REF; i++) p = v.data; bag(t, p, b, depth + 1); }
    const u8 *m = e + r16(e); for (u32 i = 0; i < n; i++, m += 12) { rval_t v = { m[7], r32(m + 8), ck, id, fl & 0x3FFFFFFF, (u16)r16(cf + 14) }; bput(b, r32(m), &v); } return true;
}
bool res_bag(rtab_t *t, u32 id, bag_t *b) { memset(b, 0, sizeof *b); return id && bag(t, id, b, 0); }
bool res_name(rtab_t *t, u32 id, char *pk, char *ty, char *en, int cap) {
    for (int k = t->n - 1; k >= 0; k--) for (int p = 0; t->f[k] && p < t->f[k]->npkg; p++) { rpkg_t *g = t->f[k]->pkg[p]; if (g->id != id >> 24) continue; int ck; const u8 *cf; u32 fl; rcfg_t any = t->cfg; const u8 *e = find_entry(t, id, 0, &ck, &cf, &fl); t->cfg = any; if (!e) continue; if (pk) strlcpy(pk, g->name, cap); if (ty) pool_get(&g->types, (id >> 16 & 255) - 1, ty, cap); if (en) pool_get(&g->keys, r16(e + 2) & 8 ? r16(e) : r32(e + 4), en, cap); return true; } return false;
}
u32 res_id(rtab_t *t, const char *pk, const char *ty, const char *en) {
    char b[200]; for (int k = t->n - 1; k >= 0; k--) for (int p = 0; t->f[k] && p < t->f[k]->npkg; p++) {
        rpkg_t *g = t->f[k]->pkg[p]; if (pk && *pk && strcmp(g->name, pk)) continue; for (u32 i = 0; i < g->types.n; i++) { pool_get(&g->types, i, b, sizeof b); if (strcmp(b, ty)) continue; u32 key = 0xFFFFFFFF; for (u32 q = 0; q < g->keys.n; q++) { pool_get(&g->keys, q, b, sizeof b); if (!strcmp(b, en)) { key = q; break; } } if (key == 0xFFFFFFFF) continue;
            rtype_t *y = &g->ty[i + 1]; for (int q = 0; q < y->nt; q++) { const u8 *c = y->t[q]; u32 cnt = r32(c + 12), es = r32(c + 16), hs = r16(c + 2); if (c[9]) { const u8 *s = c + hs; for (u32 j = 0; j < cnt; j++) { u32 of = c[9] & 1 ? r16(s + 4 * j + 2) : r16(s + 2 * j); if (of == 0xFFFF) continue; const u8 *e = c + es + of * 4; if ((r16(e + 2) & 8 ? r16(e) : r32(e + 4)) == key) return g->id << 24 | (i + 1) << 16 | (c[9] & 1 ? r16(s + 4 * j) : j); } continue; } for (u32 j = 0; j < cnt; j++) { u32 of = r32(c + hs + 4 * j); if (of == 0xFFFFFFFFu) continue; const u8 *e = c + es + of; if ((r16(e + 2) & 8 ? r16(e) : r32(e + 4)) == key) return g->id << 24 | (i + 1) << 16 | j; } } } } return 0;
}
bool res_text(rtab_t *t, const rval_t *v, char *o, int cap) { o[0] = 0; return v->type == RV_STRING && v->cookie >= 0 && pool_get(&t->f[v->cookie]->pool, v->data, o, cap) >= 0; }

/* ---- binary XML ---- */
axml_t *axml_open(u8 *d, u32 len) {
    axml_t *x = kzalloc(sizeof *x); if (!x) return NULL; x->data = d; x->len = len; if (len < 8 || r16(d) != 3) { kfree(d); kfree(x); return NULL; }
    for (u32 o = r16(d + 2); o + 8 <= len;) { u32 ty = r16(d + o), s = r32(d + o + 4); if (s < 8 || o + s > len) break; if (ty == 1) pool_init(&x->pool, d + o, s); else if (ty == 0x180) { x->map = (const u32 *)(d + o + r16(d + o + 2)); x->nmap = (s - r16(d + o + 2)) / 4; } else if (ty >= 0x100 && ty < 0x180) { x->start = d + o; break; } o += s; } return x;
}
void axml_close(axml_t *x) { if (x) { kfree(x->data); kfree(x); } }
int axp_next(axp_t *p) {
    if (!p->x->start || p->ev == AX_END_DOC) return p->ev = AX_END_DOC;
    for (;;) { p->cur = p->cur ? p->cur + r32(p->cur + 4) : p->x->start; if (p->cur + 8 > p->x->data + p->x->len || r32(p->cur + 4) < 8) return p->ev = AX_END_DOC; switch (r16(p->cur)) { case 0x102: p->depth++; return p->ev = AX_START; case 0x103: p->depth--; return p->ev = AX_END; case 0x104: return p->ev = AX_TEXT; default: continue; } }
}
int axp_attrs(const axp_t *p) { return p->ev == AX_START ? (int)r16(p->cur + 28) : 0; }
const u8 *axp_attr(const axp_t *p, int i) { return p->cur + 16 + r16(p->cur + 24) + i * r16(p->cur + 26); }
u32 axp_attr_res(const axp_t *p, int i) { u32 n = r32(axp_attr(p, i) + 4); return n < p->x->nmap ? p->x->map[n] : 0; }
int axp_find(const axp_t *p, u32 id) { for (int i = 0, n = axp_attrs(p); i < n; i++) if (axp_attr_res(p, i) == id) return i; return -1; }
