/* Runs a .sapp: each app has its own thread, script engine and drawing surface. */
#include "script.h"
#include "../ui/shell.h"
#include "../fs/zip.h"
#include "../net/net.h"

typedef struct { char key[48]; str_t t; } fld_t;
typedef struct { char name[64]; bitmap_t *b; } simg_c;
typedef struct {
    surf_t *s; vm_t *vm; pkg_t p; char *code; u32 clen; u8 *data; zip_t z; gc_t g; u32 t0; bool quit, redraw;
    int px, py, dx, dy; bool down, click, moved; char kq[8][8]; bool held[0x140]; fld_t f[12]; int nf, focus; simg_c im[32]; int nim;
} sa_t;
#define SA ((sa_t *)vm->user)
extern int sapp_load(const u8 *d, u32 len, pkginfo_t *o, char **code, u32 *clen, zip_t *z);
extern bool vm_mapdel(omap_t *m, const char *k, int len);

static double N(vm_t *vm, val_t *a, int i) { if (a[i].t != V_NUM) return vm_num(vm, a, i, i + 1, 0); return a[i].n; }
static const char *S(vm_t *vm, val_t *a, int i, char *b, int cap, int *l) { return vm_text(vm, a[i], b, cap, l); }
static u32 C(vm_t *vm, val_t *a, int i, int n, u32 def) {                               /* "#RGB", "#RRGGBB", a name, or a number from rgb() */
    if (i >= n || a[i].t == V_NIL) return def;
    if (a[i].t == V_NUM) { u32 c = (u32)(i64)a[i].n; return c >> 24 ? c : c | 0xFF000000u; }
    if (a[i].t != V_STR) vm_error(vm, "A colour looks like \"#FF8800\"");
    static const struct { const char *n; u32 c; } nm[] = { {"white",0xFFFFFFFF},{"black",0xFF000000},{"red",0xFFE5484D},{"green",0xFF30A46C},{"blue",0xFF3654F0},{"yellow",0xFFFFC53D},{"orange",0xFFF76808},{"purple",0xFF8E4EC6},{"pink",0xFFE93D82},{"gray",0xFF8B8D98},{"grey",0xFF8B8D98},{"cyan",0xFF22C3D6},{"brown",0xFF8D6748} };
    extern u32 parse_color(const char *s, u32 def); const char *s = a[i].s->s; if (*s == '#') return parse_color(s, def);
    for (int k = 0; k < ARRAY_LEN(nm); k++) if (!stricmp(s, nm[k].n)) return nm[k].c;
    vm_error(vm, "Unknown colour \"%s\"", s);
}
static rect_t RC(vm_t *vm, val_t *a, int i) { return R(floor(N(vm, a, i)), floor(N(vm, a, i + 1)), ceil(N(vm, a, i + 2)), ceil(N(vm, a, i + 3))); }
#define F(name) static val_t name(vm_t *vm, val_t *a, int n)

/* drawing */
F(f_clear) { gfx_rect(&SA->g, R(0, 0, SA->g.bm->w, SA->g.bm->h), C(vm, a, 0, n, 0xFF000000)); return NIL; }
F(f_rect) { gfx_rrect(&SA->g, RC(vm, a, 0), (float)vm_num(vm, a, 5, n, 0), C(vm, a, 4, n, 0xFFFFFFFF)); return NIL; }
F(f_box) { rect_t r = RC(vm, a, 0); gfx_rrect_line(&SA->g, r, (float)vm_num(vm, a, 6, n, 0), (float)vm_num(vm, a, 5, n, 2), C(vm, a, 4, n, 0xFFFFFFFF)); return NIL; }
F(f_grad) { gfx_rrect_grad(&SA->g, RC(vm, a, 0), (float)vm_num(vm, a, 6, n, 0), C(vm, a, 4, n, 0xFFFFFFFF), C(vm, a, 5, n, 0xFF000000)); return NIL; }
F(f_circle) { float r = (float)N(vm, a, 2); if (r > 0) gfx_circle(&SA->g, (float)N(vm, a, 0), (float)N(vm, a, 1), r, C(vm, a, 3, n, 0xFFFFFFFF)); return NIL; }
F(f_ring) { gfx_ring(&SA->g, (float)N(vm, a, 0), (float)N(vm, a, 1), (float)N(vm, a, 2), (float)N(vm, a, 3), C(vm, a, 4, n, 0xFFFFFFFF)); return NIL; }
F(f_line) { gfx_line(&SA->g, (float)N(vm, a, 0), (float)N(vm, a, 1), (float)N(vm, a, 2), (float)N(vm, a, 3), (float)vm_num(vm, a, 4, n, 2), C(vm, a, 5, n, 0xFFFFFFFF)); return NIL; }
F(f_poly) { if (a[0].t != V_LIST) vm_error(vm, "poly needs a list like [x1, y1, x2, y2, ...]"); int k = a[0].l->n / 2; pt_t p[64]; k = MIN(k, 64); for (int i = 0; i < k; i++) p[i] = (pt_t){ (float)vm_num(vm, a[0].l->v, 2 * i, a[0].l->n, 0), (float)vm_num(vm, a[0].l->v, 2 * i + 1, a[0].l->n, 0) }; if (k > 2) gfx_poly(&SA->g, p, k, C(vm, a, 1, n, 0xFFFFFFFF)); return NIL; }
F(f_text) {
    char b[400]; int l; const char *s = S(vm, a, 0, b, sizeof b, &l); float x = (float)N(vm, a, 1), y = (float)N(vm, a, 2), sz = (float)vm_num(vm, a, 3, n, 20), as, ds; u32 c = C(vm, a, 4, n, 0xFFFFFFFF); font_t *f = F_REG;
    for (int i = 5; i < n; i++) if (a[i].t == V_STR) { if (!strcmp(a[i].s->s, "bold")) f = F_BOLD; else if (!strcmp(a[i].s->s, "mono")) f = F_MONO; }
    sz = CLAMP(sz, 4, 400); float w = text_w(f, sz, s, l); for (int i = 5; i < n; i++) if (a[i].t == V_STR) { if (!strcmp(a[i].s->s, "center")) x -= w / 2; else if (!strcmp(a[i].s->s, "right")) x -= w; }
    font_metrics(f, sz, &as, &ds, NULL); float base = y + (as - ds) / 2; const char *e = s + l;                                         /* y is the middle of the line */
    while (s <= e) { const char *q = memchr_(s, '\n', (int)(e - s)); int k = (int)((q ? q : e) - s); text_at(&SA->g, f, sz, x, base, s, k, c); base += sz * 1.35f; if (!q) break; s = q + 1; } return NIL;
}
F(f_textw) { char b[400]; int l; const char *s = S(vm, a, 0, b, sizeof b, &l); return NUM(text_w(n > 2 ? F_BOLD : F_REG, (float)vm_num(vm, a, 1, n, 20), s, l)); }
static bitmap_t *image(sa_t *s, const char *nm) { for (int i = 0; i < s->nim; i++) if (!strcmp(s->im[i].name, nm)) return s->im[i].b; if (s->nim == 32) return NULL; u8 *d; u32 l; bitmap_t *b = NULL; if (s->z.n && !zip_get(&s->z, nm, &d, &l)) { b = img_decode(d, l); kfree(d); } strlcpy(s->im[s->nim].name, nm, 64); s->im[s->nim++].b = b; return b; }
F(f_image) { char b[64]; int l; const char *s = S(vm, a, 0, b, sizeof b, &l); bitmap_t *m = image(SA, s); if (!m) vm_error(vm, "There is no picture \"%s\" in this app", s); gfx_blit_scaled(&SA->g, m, R(N(vm, a, 1), N(vm, a, 2), vm_num(vm, a, 3, n, m->w), vm_num(vm, a, 4, n, m->h)), 255, 0); return NIL; }
F(f_rgb) { u32 r = (u32)CLAMP(N(vm, a, 0), 0, 255), g = (u32)CLAMP(N(vm, a, 1), 0, 255), b = (u32)CLAMP(N(vm, a, 2), 0, 255), al = (u32)CLAMP(vm_num(vm, a, 3, n, 255), 1, 255); return NUM((double)(al << 24 | r << 16 | g << 8 | b)); }
F(f_hsv) { double h = N(vm, a, 0) / 60, s = N(vm, a, 1), v = N(vm, a, 2); h = h - 6 * floor(h / 6); double c = v * s, x = c * (1 - fabs(fmod(h, 2) - 1)), m = v - c, r = 0, g = 0, b = 0; if (h < 1) { r = c; g = x; } else if (h < 2) { r = x; g = c; } else if (h < 3) { g = c; b = x; } else if (h < 4) { g = x; b = c; } else if (h < 5) { r = x; b = c; } else { r = c; b = x; } return NUM((double)(0xFF000000u | (u32)((r + m) * 255) << 16 | (u32)((g + m) * 255) << 8 | (u32)((b + m) * 255))); }

/* touch widgets */
F(f_button) {
    sa_t *s = SA; char b[100]; int l; const char *t = S(vm, a, 0, b, sizeof b, &l); rect_t r = RC(vm, a, 1); u32 c = C(vm, a, 5, n, 0xFF3654F0), tc = C(vm, a, 6, n, 0); bool in = in_rect(r, s->px, s->py), on = s->down && in && !s->moved;
    if (!tc) { int lum = ((c >> 16 & 255) * 3 + (c >> 8 & 255) * 6 + (c & 255)) / 10; tc = lum > 160 ? 0xFF14172B : 0xFFFFFFFF; }
    gfx_rrect(&s->g, r, MIN(r.h / 2.0f, 18), on ? mix(c, 0xFF000000, 50) : c); char q[100]; int k = MIN(l, 99); memcpy(q, t, k); q[k] = 0; text_box(&s->g, F_BOLD, CLAMP(r.h * 0.38f, 12, 30), inset(r, 4), q, TA_CENTER, tc);
    if (s->click && in) { s->click = false; s->redraw = true; return BOOL(true); } return BOOL(false);
}
F(f_input) {                                                                            /* text box remembered under a key */
    sa_t *s = SA; char b[48]; int l; const char *k = S(vm, a, 0, b, sizeof b, &l); rect_t r = RC(vm, a, 1); int i = 0; while (i < s->nf && strcmp(s->f[i].key, k)) i++;
    if (i == s->nf) { if (i == 12) vm_error(vm, "Too many text boxes"); strlcpy(s->f[i].key, k, 48); str_puts(&s->f[i].t, ""); s->nf++; }
    if (s->click && in_rect(r, s->px, s->py)) { s->focus = i + 1; s->click = false; s->s->want_kb = true; s->redraw = true; }
    bool f = s->focus == i + 1; gfx_rrect(&s->g, r, 14, 0xFFFFFFFF); gfx_rrect_line(&s->g, r, 14, 2, f ? 0xFF3654F0 : 0xFFC9CEDD); str_t *t = &s->f[i].t; float fs = CLAMP(r.h * 0.4f, 13, 26); gc_t g = s->g; gc_clip(&g, inset(r, 8)); float w = text_w(F_REG, fs, t->s, t->len), x = r.x + 14 - MAX(0, w - r.w + 34);
    if (!t->len && n > 5) { const char *h = S(vm, a, 5, b, sizeof b, &l); text_at(&g, F_REG, fs, r.x + 14, r.y + r.h / 2 + fs * 0.36f, h, l, 0xFF8A90A6); } else text_at(&g, F_REG, fs, x, r.y + r.h / 2 + fs * 0.36f, t->s, t->len, 0xFF14172B);
    if (f) gfx_rect(&g, R(x + w + 1, r.y + r.h / 2 - fs * 0.6f, 2, fs * 1.2f), 0xFF3654F0); return vm_str(vm, t->s, t->len);
}
F(f_setinput) { sa_t *s = SA; char b[48], c[200]; int l; const char *k = S(vm, a, 0, b, sizeof b, &l), *v; for (int i = 0; i < s->nf; i++) if (!strcmp(s->f[i].key, k)) { v = S(vm, a, 1, c, sizeof c, &l); s->f[i].t.len = 0; str_putn(&s->f[i].t, v, l); } return NIL; }
F(f_tx) { return NUM(SA->px); } F(f_ty) { return NUM(SA->py); } F(f_held) { return BOOL(SA->down); }
F(f_clicked) { sa_t *s = SA; if (!s->click) return BOOL(false); if (n >= 4 && !in_rect(RC(vm, a, 0), s->px, s->py)) return BOOL(false); s->click = false; s->redraw = true; return BOOL(true); }
static int keycode(const char *k) { static const struct { const char *n; int k; } t[] = { {"up",KEY_UP},{"down",KEY_DOWN},{"left",KEY_LEFT},{"right",KEY_RIGHT},{"space",' '},{"enter",KEY_ENTER},{"shift",KEY_SHIFT},{"backspace",KEY_BACKSPACE} }; for (int i = 0; i < ARRAY_LEN(t); i++) if (!stricmp(k, t[i].n)) return t[i].k; return k[0] && !k[1] ? (u8)k[0] : 0; }
F(f_key) { char b[16]; int l; const char *k = S(vm, a, 0, b, sizeof b, &l); int c = keycode(k); return BOOL(c > 0 && c < 0x140 && SA->held[c]); }

/* numbers */
F(f_rnd) { if (!n) return NUM(rand32() / 4294967296.0); double m = N(vm, a, 0); if (n > 1) { double hi = N(vm, a, 1); return NUM(m + floor(rand32() / 4294967296.0 * (hi - m + 1))); } return NUM(floor(rand32() / 4294967296.0 * m)); }
#define M1(nm, ex) F(nm) { double x = N(vm, a, 0); return NUM(ex); }
M1(f_floor, floor(x)) M1(f_ceil, ceil(x)) M1(f_round, round(x)) M1(f_abs, fabs(x)) M1(f_sin, sin(x)) M1(f_cos, cos(x)) M1(f_tan, tan(x)) M1(f_exp, exp(x)) M1(f_sign, x > 0 ? 1 : x < 0 ? -1 : 0)
F(f_sqrt) { double x = N(vm, a, 0); if (x < 0) vm_error(vm, "sqrt needs a number that is not negative"); return NUM(sqrt(x)); }
F(f_log) { double x = N(vm, a, 0); if (x <= 0) vm_error(vm, "log needs a number above 0"); return NUM(log(x)); }
F(f_atan2) { return NUM(atan2(N(vm, a, 0), N(vm, a, 1))); } F(f_pow) { return NUM(pow(N(vm, a, 0), N(vm, a, 1))); }
F(f_min) { if (n == 1 && a[0].t == V_LIST) { n = a[0].l->n; a = a[0].l->v; if (!n) return NIL; } double r = N(vm, a, 0); for (int i = 1; i < n; i++) r = MIN(r, N(vm, a, i)); return NUM(r); }
F(f_max) { if (n == 1 && a[0].t == V_LIST) { n = a[0].l->n; a = a[0].l->v; if (!n) return NIL; } double r = N(vm, a, 0); for (int i = 1; i < n; i++) r = MAX(r, N(vm, a, i)); return NUM(r); }
F(f_clamp) { double x = N(vm, a, 0), l = N(vm, a, 1), h = N(vm, a, 2); return NUM(x < l ? l : x > h ? h : x); }

/* lists, maps, text */
F(f_len) { if (a[0].t == V_LIST) return NUM(a[0].l->n); if (a[0].t == V_MAP) return NUM(a[0].m->n); if (a[0].t == V_STR) { int c = 0; const char *p = a[0].s->s, *e = p + a[0].s->len; while (p < e) { utf8_next(&p, e); c++; } return NUM(c); } vm_error(vm, "len needs a list, a map or a text"); }
static olist_t *L(vm_t *vm, val_t *a, int i) { if (a[i].t != V_LIST) vm_error(vm, "Value %d must be a list", i + 1); return a[i].l; }
F(f_push) { olist_t *l = L(vm, a, 0); for (int i = 1; i < n; i++) vm_push(vm, l, a[i]); return a[0]; } F(f_pop) { olist_t *l = L(vm, a, 0); return l->n ? l->v[--l->n] : NIL; }
F(f_insert) { olist_t *l = L(vm, a, 0); int i = CLAMP((int)N(vm, a, 1), 0, l->n); vm_push(vm, l, NIL); memmove(l->v + i + 1, l->v + i, (l->n - 1 - i) * sizeof(val_t)); l->v[i] = a[2]; return a[0]; }
F(f_remove) { if (a[0].t == V_MAP) { char b[64]; int l; const char *k = S(vm, a, 1, b, sizeof b, &l); return BOOL(vm_mapdel(a[0].m, k, l)); } olist_t *l = L(vm, a, 0); int i = (int)N(vm, a, 1); if (i < 0) i += l->n; if (i < 0 || i >= l->n) vm_error(vm, "Position %d is outside the list", i); val_t v = l->v[i]; memmove(l->v + i, l->v + i + 1, (l->n - i - 1) * sizeof(val_t)); l->n--; return v; }
F(f_list) { int k = (int)CLAMP(vm_num(vm, a, 0, n, 0), 0, 1000000); val_t r = vm_list(vm); vm->st[vm->sp++] = r; for (int i = 0; i < k; i++) vm_push(vm, r.l, n > 1 ? a[1] : NUM(0)); vm->sp--; return r; }
F(f_copy) { if (a[0].t == V_LIST) { val_t r = vm_list(vm); vm->st[vm->sp++] = r; for (int i = 0; i < a[0].l->n; i++) vm_push(vm, r.l, a[0].l->v[i]); vm->sp--; return r; } if (a[0].t == V_MAP) { val_t r = vm_map(vm); vm->st[vm->sp++] = r; for (int i = 0; i < a[0].m->n; i++) vm_mapset(vm, r.m, a[0].m->e[i].k->s, a[0].m->e[i].v); vm->sp--; return r; } return a[0]; }
F(f_keys) { if (a[0].t != V_MAP) vm_error(vm, "keys needs a map"); val_t r = vm_list(vm); vm->st[vm->sp++] = r; for (int i = 0; i < a[0].m->n; i++) vm_push(vm, r.l, (val_t){ .t = V_STR, .s = a[0].m->e[i].k }); vm->sp--; return r; }
F(f_has) { char b[64]; int l; const char *k = S(vm, a, 1, b, sizeof b, &l); return BOOL(a[0].t == V_MAP && vm_mapget(a[0].m, k, l)); }
static int vcmp(val_t x, val_t y) { if (x.t == V_STR && y.t == V_STR) return strcmp(x.s->s, y.s->s); double p = x.t == V_NUM ? x.n : 0, q = y.t == V_NUM ? y.n : 0; return p < q ? -1 : p > q; }
F(f_find) { if (a[0].t == V_STR) { char b[200]; int l; const char *t = S(vm, a, 1, b, sizeof b, &l); const char *p = strstr(a[0].s->s, t); if (!p) return NUM(-1); int c = 0; for (const char *q = a[0].s->s; q < p; c++) utf8_next(&q, p); return NUM(c); } olist_t *l = L(vm, a, 0); for (int i = 0; i < l->n; i++) if (l->v[i].t == a[1].t && (a[1].t <= V_STR ? (a[1].t == V_NIL || (a[1].t == V_BOOL ? a[1].b == l->v[i].b : !vcmp(l->v[i], a[1]))) : l->v[i].o == a[1].o)) return NUM(i); return NUM(-1); }
F(f_sort) { olist_t *l = L(vm, a, 0); for (int g = l->n / 2; g; g /= 2) for (int i = g; i < l->n; i++) { val_t t = l->v[i]; int j = i; for (; j >= g && vcmp(l->v[j - g], t) > 0; j -= g) l->v[j] = l->v[j - g]; l->v[j] = t; } return a[0]; }
F(f_shuffle) { olist_t *l = L(vm, a, 0); for (int i = l->n - 1; i > 0; i--) { int j = (int)(rand32() % (u32)(i + 1)); val_t t = l->v[i]; l->v[i] = l->v[j]; l->v[j] = t; } return a[0]; }
F(f_str) { char b[400]; int l; const char *s = S(vm, a, 0, b, sizeof b, &l); if (n > 1 && a[0].t == V_NUM) { l = fmt_fixed(b, sizeof b, a[0].n, (int)N(vm, a, 1)); s = b; } return vm_str(vm, s, l); }
F(f_num) { if (a[0].t == V_NUM) return a[0]; if (a[0].t == V_BOOL) return NUM(a[0].b); if (a[0].t != V_STR) return NIL; char *e; double v = strtod(a[0].s->s, &e); return e == a[0].s->s ? NIL : NUM(v); }
F(f_sub) { if (a[0].t != V_STR) vm_error(vm, "sub needs a text"); const char *p = a[0].s->s, *e = p + a[0].s->len; int i = (int)N(vm, a, 1), k = (int)vm_num(vm, a, 2, n, 1e9); while (i-- > 0 && p < e) utf8_next(&p, e); const char *q = p; while (k-- > 0 && q < e) utf8_next(&q, e); return vm_str(vm, p, (int)(q - p)); }
F(f_split) { if (a[0].t != V_STR || a[1].t != V_STR) vm_error(vm, "split needs two texts"); val_t r = vm_list(vm); vm->st[vm->sp++] = r; const char *p = a[0].s->s; int sl = a[1].s->len; for (;;) { const char *q = sl ? strstr(p, a[1].s->s) : *p ? (q = p, utf8_next(&q, p + strlen(p)), *q ? q : NULL) : NULL; val_t s = vm_str(vm, p, q ? (int)(q - p) : (int)strlen(p)); vm_push(vm, r.l, s); if (!q) break; p = q + sl; } vm->sp--; return r; }
F(f_join) { olist_t *l = L(vm, a, 0); str_t o = {0}; char b[200], c[40]; int k, m; const char *sep = n > 1 ? S(vm, a, 1, c, sizeof c, &m) : (m = 0, ""); str_puts(&o, ""); for (int i = 0; i < l->n; i++) { if (i) str_putn(&o, sep, m); const char *s = vm_text(vm, l->v[i], b, sizeof b, &k); str_putn(&o, s, k); } char *t = o.s; k = o.len; val_t r = vm_str(vm, t, k); str_free(&o); return r; }
static val_t cased(vm_t *vm, val_t *a, bool up) { char b[400]; int l; const char *s = S(vm, a, 0, b, sizeof b, &l); val_t r = vm_str(vm, s, l); char *t = kstrndup(s, l); for (int i = 0; t && i < l; i++) if (up ? t[i] >= 'a' && t[i] <= 'z' : t[i] >= 'A' && t[i] <= 'Z') t[i] ^= 32; if (t) { r = vm_str(vm, t, l); kfree(t); } return r; }
F(f_upper) { return cased(vm, a, true); } F(f_lower) { return cased(vm, a, false); }
F(f_char) { char b[5]; int k = utf8_put(b, (u32)N(vm, a, 0)); return vm_str(vm, b, k); } F(f_code) { if (a[0].t != V_STR || !a[0].s->len) return NUM(0); const char *p = a[0].s->s; return NUM(utf8_next(&p, p + a[0].s->len)); }

/* system */
F(f_time) { return NUM((now_ms() - SA->t0) / 1000.0); }
F(f_date) { datetime_t d; rtc_now(&d); val_t m = vm_map(vm); vm->st[vm->sp++] = m; vm_mapset(vm, m.m, "year", NUM(d.year)); vm_mapset(vm, m.m, "month", NUM(d.month)); vm_mapset(vm, m.m, "day", NUM(d.day)); vm_mapset(vm, m.m, "hour", NUM(d.hour)); vm_mapset(vm, m.m, "min", NUM(d.min)); vm_mapset(vm, m.m, "sec", NUM(d.sec)); vm_mapset(vm, m.m, "wday", NUM(d.wday)); vm->sp--; return m; }
F(f_toast) { char b[180]; int l; const char *s = S(vm, a, 0, b, sizeof b, &l); toast("%.*s", MIN(l, 180), s); return NIL; }
F(f_print) { char b[300]; int l; for (int i = 0; i < n; i++) { const char *s = S(vm, a, i, b, sizeof b, &l); kprintf("%s%.*s", i ? " " : "sapp: ", MIN(l, 300), s); } kprintf("\n"); return NIL; }
F(f_beep) { snd_tone((int)N(vm, a, 0), (int)vm_num(vm, a, 1, n, 100), n > 2 && a[2].t == V_STR ? (!strcmp(a[2].s->s, "noise") ? 2 : !strcmp(a[2].s->s, "square") ? 1 : 0) : 0); return NIL; }
F(f_quit) { SA->quit = true; return NIL; } F(f_redraw) { SA->redraw = true; return NIL; }
/* values are saved as JSON-like text */
static void ser(vm_t *vm, str_t *o, val_t v, int d) {
    char b[40]; int l; if (d > 20) vm_error(vm, "Cannot save a list that contains itself");
    if (v.t == V_STR) { str_putc(o, '"'); for (int i = 0; i < v.s->len; i++) { char c = v.s->s[i]; if (c == '"' || c == '\\') str_putc(o, '\\'); if (c == '\n') str_puts(o, "\\n"); else str_putc(o, c); } str_putc(o, '"'); }
    else if (v.t == V_LIST) { str_putc(o, '['); for (int i = 0; i < v.l->n; i++) { if (i) str_putc(o, ','); ser(vm, o, v.l->v[i], d + 1); } str_putc(o, ']'); }
    else if (v.t == V_MAP) { str_putc(o, '{'); for (int i = 0; i < v.m->n; i++) { if (i) str_putc(o, ','); ser(vm, o, (val_t){ .t = V_STR, .s = v.m->e[i].k }, d + 1); str_putc(o, ':'); ser(vm, o, v.m->e[i].v, d + 1); } str_putc(o, '}'); }
    else if (v.t == V_NUM) { fmt_double(b, sizeof b, v.n); str_puts(o, b); } else { const char *s = vm_text(vm, v, b, sizeof b, &l); str_putn(o, s, l); }
}
static val_t des(vm_t *vm, const char **p) {
    while (**p == ' ' || **p == '\n' || **p == '\t' || **p == '\r') (*p)++;
    char c = **p; if (vm->sp > 19000) vm_error(vm, "The data is nested too deeply");
    if (c == '"') { str_t o = {0}; str_puts(&o, ""); (*p)++; while (**p && **p != '"') { char d = *(*p)++; if (d == '\\') { d = *(*p)++; if (d == 'n') d = '\n'; else if (d == 't') d = '\t'; else if (d == 'u') { u32 u = 0; for (int i = 0; i < 4 && **p; i++) { int h = *(*p)++ | 32; u = u * 16 + (u32)(h >= 'a' ? h - 'a' + 10 : h - '0'); } char t[5]; int k = utf8_put(t, u); str_putn(&o, t, k); continue; } } str_putc(&o, d); } if (**p) (*p)++; char *t = o.s; val_t r = vm_str(vm, t, o.len); str_free(&o); return r; }
    if (c == '[' || c == '{') { val_t r = c == '[' ? vm_list(vm) : vm_map(vm); vm->st[vm->sp++] = r; (*p)++; for (;;) { while (**p == ' ' || **p == ',' || **p == '\n' || **p == '\t' || **p == '\r') (*p)++; if (!**p || **p == ']' || **p == '}') { if (**p) (*p)++; break; } val_t k = des(vm, p); if (c == '[') { vm_push(vm, r.l, k); continue; } vm->st[vm->sp++] = k; while (**p == ' ' || **p == ':') (*p)++; val_t v = des(vm, p); if (k.t == V_STR) vm_mapset(vm, r.m, k.s->s, v); vm->sp--; } vm->sp--; return r; }
    char *e; double v = strtod(*p, &e); if (e != *p) { *p = e; return NUM(v); } if (!strncmp(*p, "true", 4)) { *p += 4; return BOOL(true); } if (!strncmp(*p, "false", 5)) { *p += 5; return BOOL(false); } if (!strncmp(*p, "nil", 3) || !strncmp(*p, "null", 4)) { *p += c == 'n' && (*p)[1] == 'u' ? 4 : 3; return NIL; } if (**p) (*p)++; return NIL;
}
static void savepath(vm_t *vm, val_t *a, char *o, int cap) { char b[64]; int l; const char *k = S(vm, a, 0, b, sizeof b, &l); char t[64]; strlcpy(t, k, sizeof t); for (char *p = t; *p; p++) if (*p == '/' || *p == '.') *p = '_'; snprintf(o, cap, "/data/user/%s/%s", SA->p.id, t); }
F(f_save) { char p[230]; savepath(vm, a, p, sizeof p); str_t o = {0}; ser(vm, &o, a[1], 0); int r = vfs_write(p, o.s, o.len); str_free(&o); return BOOL(!r); }
F(f_load) { char p[230]; savepath(vm, a, p, sizeof p); void *b; u32 l; if (vfs_read(p, &b, &l)) return n > 1 ? a[1] : NIL; const char *q = b; val_t r = des(vm, &q); kfree(b); return r; }
F(f_json) { if (a[0].t == V_STR) { const char *q = a[0].s->s; return des(vm, &q); } str_t o = {0}; ser(vm, &o, a[0], 0); char *t = o.s; val_t r = vm_str(vm, t, o.len); str_free(&o); return r; }
F(f_fetch) { http_t *h = kzalloc(sizeof *h); if (!h) return NIL; char b[16]; int l; strlcpy(h->url, S(vm, a, 0, b, sizeof b, &l), sizeof h->url); h->max = 4u << 20; int r = http_get(h); val_t v = NIL; if (!r && h->body) v = vm_str(vm, (char *)h->body, (int)h->len); http_free(h); kfree(h); return v; }

static const natdef_t NAT[] = {
    {"clear",f_clear,0,1},{"rect",f_rect,4,6},{"box",f_box,4,7},{"gradient",f_grad,6,7},{"circle",f_circle,3,4},{"ring",f_ring,4,5},{"line",f_line,4,6},{"poly",f_poly,1,2},{"text",f_text,3,8},{"textw",f_textw,1,3},{"image",f_image,3,5},{"rgb",f_rgb,3,4},{"hsv",f_hsv,3,3},
    {"button",f_button,5,7},{"input",f_input,5,6},{"setinput",f_setinput,2,2},{"touchx",f_tx,0,0},{"touchy",f_ty,0,0},{"touching",f_held,0,0},{"clicked",f_clicked,0,4},{"keydown",f_key,1,1},
    {"rnd",f_rnd,0,2},{"floor",f_floor,1,1},{"ceil",f_ceil,1,1},{"round",f_round,1,1},{"abs",f_abs,1,1},{"sin",f_sin,1,1},{"cos",f_cos,1,1},{"tan",f_tan,1,1},{"exp",f_exp,1,1},{"sign",f_sign,1,1},{"sqrt",f_sqrt,1,1},{"log",f_log,1,1},{"atan2",f_atan2,2,2},{"pow",f_pow,2,2},{"min",f_min,1,-1},{"max",f_max,1,-1},{"clamp",f_clamp,3,3},
    {"len",f_len,1,1},{"push",f_push,2,-1},{"pop",f_pop,1,1},{"insert",f_insert,3,3},{"remove",f_remove,2,2},{"list",f_list,0,2},{"copy",f_copy,1,1},{"keys",f_keys,1,1},{"has",f_has,2,2},{"find",f_find,2,2},{"sort",f_sort,1,1},{"shuffle",f_shuffle,1,1},{"str",f_str,1,2},{"num",f_num,1,1},{"sub",f_sub,2,3},{"split",f_split,2,2},{"join",f_join,1,2},{"upper",f_upper,1,1},{"lower",f_lower,1,1},{"char",f_char,1,1},{"code",f_code,1,1},
    {"time",f_time,0,0},{"date",f_date,0,0},{"toast",f_toast,1,1},{"print",f_print,0,-1},{"beep",f_beep,1,3},{"quit",f_quit,0,0},{"redraw",f_redraw,0,0},{"save",f_save,2,2},{"load",f_load,1,2},{"json",f_json,1,1},{"fetch",f_fetch,1,1},
};
static bool surfaces(sa_t *a) {
    surf_t *s = a->s; int w = s->w, h = s->h; if (s->front && s->front->w == w && s->front->h == h) return true;
    bitmap_t *f = bmp_new(w, h), *b = bmp_new(w, h); if (!f || !b) { bmp_free(f); bmp_free(b); return s->front; }
    f->opaque = b->opaque = true; bmp_fill(f, 0xFF000000); bmp_fill(b, 0xFF000000); mutex_lock(&s->lock); bmp_free(s->front); bmp_free(s->back); s->front = f; s->back = b; mutex_unlock(&s->lock);
    vm_setglobal(a->vm, "W", NUM(w)); vm_setglobal(a->vm, "H", NUM(h)); a->redraw = true; return true;
}
static val_t VS(sa_t *a, const char *s) { return vm_str(a->vm, s, -1); }
static bool dispatch(sa_t *a, event_t *e) {                                             /* false on a script error */
    vm_t *vm = a->vm; val_t v[3], r; a->redraw = true;
    if (e->type == EV_DOWN || e->type == EV_MOVE || e->type == EV_UP) {
        a->px = e->x; a->py = e->y; if (e->type == EV_DOWN) { a->down = true; a->moved = false; a->dx = e->x; a->dy = e->y; } if (ABS_(e->x - a->dx) > 14 || ABS_(e->y - a->dy) > 14) a->moved = true;
        if (e->type == EV_UP) { a->down = false; a->click = !a->moved; if (a->click && a->focus) { a->focus = 0; a->s->want_kb = false; } }
        if (!vm_has(vm, "touch")) return true;
        v[0] = VS(a, e->type == EV_DOWN ? "down" : e->type == EV_UP ? "up" : "move"); vm->st[vm->sp++] = v[0]; v[1] = NUM(e->x); v[2] = NUM(e->y); bool ok = vm_call(vm, "touch", v, 3, NULL); vm->sp--; return ok;
    }
    if (e->type == EV_KEYUP) { if (e->key < 0x140) a->held[e->key] = false; return true; }
    if (e->type != EV_KEY) return true;
    if (e->key == KEY_ESC) { if (a->focus) { a->focus = 0; a->s->want_kb = false; return true; } if (vm_has(vm, "back")) { if (!vm_call(vm, "back", NULL, 0, &r)) return false; if (vm_truthy(r)) return true; } a->quit = true; return true; }
    if (e->key < 0x140) a->held[e->key] = true;
    if (a->focus) { str_t *t = &a->f[a->focus - 1].t; if (e->key == KEY_BACKSPACE) { t->len = utf8_prev(t->s, t->len); t->s[t->len] = 0; return true; } if (e->key == KEY_ENTER) { a->focus = 0; a->s->want_kb = false; } else if (e->ch >= 32) { char b[5]; int k = utf8_put(b, e->ch); str_putn(t, b, k); return true; } }
    if (!vm_has(vm, "key")) return true;
    char b[8]; const char *n = b; static const struct { int k; const char *n; } t[] = { {KEY_UP,"up"},{KEY_DOWN,"down"},{KEY_LEFT,"left"},{KEY_RIGHT,"right"},{KEY_ENTER,"enter"},{KEY_BACKSPACE,"backspace"},{KEY_TAB,"tab"},{KEY_DEL,"delete"},{KEY_SHIFT,"shift"} }; b[0] = 0;
    for (int i = 0; i < ARRAY_LEN(t); i++) if (e->key == t[i].k) n = t[i].n;
    if (n == b) { if (e->ch == ' ') n = "space"; else if (e->ch >= 32) b[utf8_put(b, e->ch)] = 0; else return true; }
    v[0] = VS(a, n); vm->st[vm->sp++] = v[0]; bool ok = vm_call(vm, "key", v, 1, NULL); vm->sp--; return ok;
}
static void sapp_main(void *arg) {
    sa_t *a = arg; surf_t *s = a->s; vm_t *vm = a->vm; bool ok = true; pkginfo_t in = {0}; u32 len = 0;
    int r = vfs_read(a->p.path, (void **)&a->data, &len); if (r) { snprintf(s->crash, sizeof s->crash, "Cannot read the app: %s", err_text(r)); goto end; }
    if (sapp_load(a->data, len, &in, &a->code, &a->clen, &a->z)) { strlcpy(s->crash, in.err, sizeof s->crash); goto end; }
    vm->user = a; vm->stop = &s->quit; surfaces(a); a->t0 = now_ms(); a->g = gc_for(s->back);
    ok = vm_compile(vm, a->code, (int)a->clen) && vm_run_main(vm) && vm_call(vm, "start", NULL, 0, NULL);
    bool ticks = ok && vm_has(vm, "tick"), draws = ok && vm_has(vm, "draw"); u32 last = now_ms();
    if (ok && !draws) { strlcpy(vm->err, "This app has no draw function: fn draw() { ... }", sizeof vm->err); ok = false; }
    while (ok && !s->quit && !a->quit) {
        u32 now = now_ms(); event_t e; bool vis = now - s->seen < 400;
        if (!ticks || !vis) { if (!a->redraw && surf_poll(s, &e, 200)) ok = dispatch(a, &e); last = now_ms(); }
        while (ok && surf_poll(s, &e, 0)) { ok = dispatch(a, &e); if (a->click) break; }                                          /* draw between clicks */
        if (!ok || s->quit || a->quit) break;
        surfaces(a);
        if (ticks && vis) { now = now_ms(); val_t dt = NUM(MIN((now - last) / 1000.0, 0.1)); last = now; ok = vm_call(vm, "tick", &dt, 1, NULL); a->redraw = true; if (!ok) break; }
        if (a->redraw) { a->redraw = false; a->g = gc_for(s->back); ok = vm_call(vm, "draw", NULL, 0, NULL); a->click = false; if (!ok) break; surf_show(s); memcpy(s->back->px, s->front->px, (u32)s->front->stride * s->front->h * 4); }
        if (ticks) { u32 el = now_ms() - last; if (el < 16) sleep_ms(16 - el); }
    }
    if (ok && !s->quit) vm_call(vm, "stop", NULL, 0, NULL);
end:
    if (!ok && !s->quit) { strlcpy(s->crash, vm->err, sizeof s->crash); }
    vm_free(vm); zip_close(&a->z); kfree(a->data); kfree(a->code); bmp_free(in.p.icon); str_free(&in.perms); str_free(&in.notes); for (int i = 0; i < a->nim; i++) bmp_free(a->im[i].b); for (int i = 0; i < a->nf; i++) str_free(&a->f[i].t); kfree(a);
    s->th = NULL; s->dead = true; ev_kick();
}
surf_t *sapp_start(pkg_t *p, int w, int h) {
    surf_t *s = kzalloc(sizeof *s); sa_t *a = kzalloc(sizeof *a); if (!s || !a) { kfree(s); kfree(a); return NULL; }
    s->w = w; s->h = h; s->seen = now_ms(); a->s = s; a->p = *p; a->p.icon = NULL; a->vm = vm_new(NAT, ARRAY_LEN(NAT)); if (!a->vm) { kfree(s); kfree(a); return NULL; }
    s->th = thread_new("sapp", sapp_main, a, PRIO_APP, 256 << 10); if (!s->th) { vm_free(a->vm); kfree(s); kfree(a); return NULL; }
    s->th->app = s; return s;
}
