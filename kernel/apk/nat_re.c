/* java.util.regex (a backtracking matcher) and java.math.NativeBN (big integers). */
#include "nat.h"

/* ================= regular expressions ================= */
enum { I_CHAR, I_ANY, I_SET, I_SPLIT, I_JMP, I_SAVE, I_BOL, I_EOL, I_BOI, I_EOI, I_EOZ, I_WB, I_NWB, I_REF, I_LOOK, I_ATOM, I_END, I_CHK, I_G };
typedef struct { u16 lo, hi; } rng_t;
typedef struct cset { bool neg; int n, cap, nsub; rng_t *r; struct cset **sub, *and_; } cset_t;      /* ranges and nested sets are joined, then and_ narrows, then neg inverts */
typedef struct { u8 op; bool ic, ml, neg, back; int x, y; cset_t *set; } ins_t;
typedef struct { ins_t *p; int n, cap; cset_t **sets; int ns; int groups, loops, fl; const u16 *s, *e; const char *err; } re_t;
typedef struct { re_t *re; int st, en, pos; bool anch, trans, hit, req; } ma_t;
static int emit(re_t *c, int op, int x, int y) { if (c->n == c->cap) { c->cap = MAX(64, c->cap * 2); c->p = krealloc(c->p, c->cap * sizeof(ins_t)); } c->p[c->n] = (ins_t){ .op = (u8)op, .ic = c->fl & 2, .ml = c->fl & 8, .x = x, .y = y }; return c->n++; }
static cset_t *cset(re_t *c) { cset_t *k = kzalloc(sizeof *k); c->sets = krealloc(c->sets, (c->ns + 1) * 4); c->sets[c->ns++] = k; return k; }
static void radd(cset_t *k, u32 a, u32 b) { if (k->n == k->cap) { k->cap = MAX(8, k->cap * 2); k->r = krealloc(k->r, k->cap * sizeof(rng_t)); } k->r[k->n++] = (rng_t){ (u16)a, (u16)b }; }
static void sadd(cset_t *k, cset_t *q) { k->sub = krealloc(k->sub, (k->nsub + 1) * 4); k->sub[k->nsub++] = q; }
static u32 low(u32 c) { return (c >= 'A' && c <= 'Z') || (c >= 0xC0 && c <= 0xDE && c != 0xD7) || (c >= 0x410 && c <= 0x42F) ? c + 32 : c; }
static u32 upp(u32 c) { return (c >= 'a' && c <= 'z') || (c >= 0xE0 && c <= 0xFE && c != 0xF7) || (c >= 0x430 && c <= 0x44F) ? c - 32 : c; }
static bool in1(const cset_t *k, u32 c) { bool m = false; for (int i = 0; i < k->n && !m; i++) m = c >= k->r[i].lo && c <= k->r[i].hi; for (int i = 0; i < k->nsub && !m; i++) m = in1(k->sub[i], c); if (m && k->and_) m = in1(k->and_, c); return m != k->neg; }
static bool inset_(const cset_t *k, u32 c, bool ic) { return in1(k, c) || (ic && (in1(k, low(c)) || in1(k, upp(c)))); }
static void esc_class(re_t *c, cset_t *k, u32 e) {                                        /* \d \w \s and their opposites */
    cset_t *t = k; u32 l = e | 32; if (e < 'a') { t = cset(c); t->neg = true; sadd(k, t); }
    if (l == 'd') radd(t, '0', '9'); else if (l == 'w') { radd(t, 'a', 'z'); radd(t, 'A', 'Z'); radd(t, '0', '9'); radd(t, '_', '_'); } else { radd(t, ' ', ' '); radd(t, 9, 13); radd(t, 0x85, 0x85); radd(t, 0x2028, 0x2029); }
}
static void prop(re_t *c, cset_t *k) {                                                    /* \p{Lower} \p{L} \p{javaUpperCase} ... */
    char n[40]; int i = 0; if (c->s < c->e && *c->s == '{') { c->s++; while (c->s < c->e && *c->s != '}' && i < 39) n[i++] = (char)*c->s++; if (c->s < c->e) c->s++; } else if (c->s < c->e) n[i++] = (char)*c->s++; n[i] = 0; const char *p = n; if (str_starts(p, "Is")) p += 2; if (str_starts(p, "java")) p += 4;
    if (!stricmp(p, "Lower") || !strcmp(p, "Ll") || !stricmp(p, "LowerCase")) { radd(k, 'a', 'z'); radd(k, 0xDF, 0xF6); radd(k, 0xF8, 0xFF); radd(k, 0x3B1, 0x3C9); radd(k, 0x430, 0x45F); } else if (!stricmp(p, "Upper") || !strcmp(p, "Lu") || !stricmp(p, "UpperCase")) { radd(k, 'A', 'Z'); radd(k, 0xC0, 0xD6); radd(k, 0xD8, 0xDE); radd(k, 0x391, 0x3A9); radd(k, 0x400, 0x42F); }
    else if (!stricmp(p, "Alpha") || !strcmp(p, "L") || !stricmp(p, "Letter") || !stricmp(p, "Alphabetic") || !stricmp(p, "Alnum")) { radd(k, 'a', 'z'); radd(k, 'A', 'Z'); radd(k, 0xC0, 0x24F); radd(k, 0x370, 0x1FFF); radd(k, 0x3040, 0xD7FF); if (!stricmp(p, "Alnum")) radd(k, '0', '9'); } else if (!stricmp(p, "Digit") || !strcmp(p, "N") || !strcmp(p, "Nd")) radd(k, '0', '9'); else if (!stricmp(p, "XDigit")) { radd(k, '0', '9'); radd(k, 'a', 'f'); radd(k, 'A', 'F'); }
    else if (!stricmp(p, "Space") || !strcmp(p, "Z") || !strcmp(p, "Zs") || !stricmp(p, "Whitespace") || !stricmp(p, "White_Space")) { radd(k, 9, 13); radd(k, ' ', ' '); radd(k, 0xA0, 0xA0); radd(k, 0x2000, 0x200A); } else if (!stricmp(p, "Punct") || !strcmp(p, "P")) { radd(k, '!', '/'); radd(k, ':', '@'); radd(k, '[', '`'); radd(k, '{', '~'); radd(k, 0x2010, 0x2027); } else if (!stricmp(p, "ASCII")) radd(k, 0, 127); else if (!stricmp(p, "Cntrl") || !strcmp(p, "Cc")) { radd(k, 0, 31); radd(k, 127, 159); } else if (!stricmp(p, "Blank")) { radd(k, ' ', ' '); radd(k, 9, 9); } else if (!stricmp(p, "Graph")) radd(k, 33, 126); else if (!stricmp(p, "Print")) radd(k, 32, 126); else if (!strcmp(p, "M") || !strcmp(p, "Mn") || !stricmp(p, "InCombiningDiacriticalMarks")) radd(k, 0x300, 0x36F); else c->err = "unknown character property";
}
static int hexn(re_t *c, int n) { int v = 0; while (n-- && c->s < c->e) { int h = *c->s | 32; h = h >= '0' && h <= '9' ? h - '0' : h >= 'a' && h <= 'f' ? h - 'a' + 10 : -1; if (h < 0) break; v = v * 16 + h; c->s++; } return v; }
static int esc_char(re_t *c) { u32 e = *c->s++; switch (e) { case 'n': return '\n'; case 't': return '\t'; case 'r': return '\r'; case 'f': return '\f'; case 'a': return 7; case 'e': return 27; case 'x': return hexn(c, 2); case 'u': return hexn(c, 4); case 'c': return c->s < c->e ? *c->s++ ^ 64 : 0; case '0': { int v = 0; for (int i = 0; i < 3 && c->s < c->e && *c->s >= '0' && *c->s <= '7'; i++) v = v * 8 + *c->s++ - '0'; return v; } default: if ((e | 32) >= 'a' && (e | 32) <= 'z') c->err = "unknown escape"; return (int)e; } }
static cset_t *klass(re_t *c) {                                                           /* after '[' */
    cset_t *k = cset(c); if (c->s < c->e && *c->s == '^') { k->neg = true; c->s++; }
    for (bool first = true;; first = false) {
        if (c->s >= c->e) { c->err = "missing ]"; return k; } u32 x = *c->s++; if (x == ']' && !first) return k;
        if (x == '[') { sadd(k, klass(c)); continue; }
        if (x == '&' && c->s < c->e && *c->s == '&') { c->s++; k->and_ = klass(c); return k; }      /* the rest up to ] is the other side */
        if (x == '\\' && c->s < c->e) { u32 e = *c->s; if (e == 'd' || e == 'w' || e == 's' || e == 'D' || e == 'W' || e == 'S') { c->s++; esc_class(c, k, e); continue; } if (e == 'p' || e == 'P') { c->s++; if (e == 'P') { cset_t *q = cset(c); q->neg = true; prop(c, q); sadd(k, q); } else prop(c, k); continue; } if (e == 'Q') { c->s++; while (c->s < c->e && !(*c->s == '\\' && c->s + 1 < c->e && c->s[1] == 'E')) { radd(k, *c->s, *c->s); c->s++; } c->s += 2; continue; } x = (u32)esc_char(c); }
        u32 y = x; if (c->s + 1 < c->e && *c->s == '-' && c->s[1] != ']' && c->s[1] != '[') { c->s++; y = *c->s++; if (y == '\\') y = (u32)esc_char(c); if (y < x) c->err = "bad range"; } radd(k, x, y);
    }
}
static void alt(re_t *c);
static void shift(re_t *c, int at, int by) { for (int i = 0; i < by; i++) emit(c, I_JMP, 0, 0); memmove(c->p + at + by, c->p + at, (c->n - by - at) * sizeof(ins_t)); for (int i = at + by; i < c->n; i++) { ins_t *q = &c->p[i]; if (q->op == I_SPLIT || q->op == I_JMP) { if (q->x >= at) q->x += by; if (q->op == I_SPLIT && q->y >= at) q->y += by; } else if ((q->op == I_LOOK || q->op == I_ATOM) && q->x >= at) q->x += by; } }
static void dup(re_t *c, int from, int to) { int by = c->n - from; for (int i = from; i < to; i++) { ins_t q = c->p[i]; if (q.op == I_SPLIT || q.op == I_JMP) { q.x += by; if (q.op == I_SPLIT) q.y += by; } else if (q.op == I_LOOK || q.op == I_ATOM) q.x += by; int k = emit(c, 0, 0, 0); c->p[k] = q; } }
static void quant(re_t *c, int at) {
    while (c->s < c->e && !c->err) {
        u32 q = *c->s; int lo, hi; if (q == '*') { lo = 0; hi = -1; } else if (q == '+') { lo = 1; hi = -1; } else if (q == '?') { lo = 0; hi = 1; } else if (q == '{' && c->s + 1 < c->e && c->s[1] >= '0' && c->s[1] <= '9') { const u16 *p = c->s + 1; lo = 0; while (p < c->e && *p >= '0' && *p <= '9') lo = lo * 10 + *p++ - '0'; hi = lo; if (p < c->e && *p == ',') { p++; hi = -1; if (p < c->e && *p >= '0' && *p <= '9') { hi = 0; while (p < c->e && *p >= '0' && *p <= '9') hi = hi * 10 + *p++ - '0'; } } if (p >= c->e || *p != '}') { c->err = "bad {n,m}"; return; } c->s = p; } else return;
        c->s++; bool lazy = false, poss = false; if (c->s < c->e && *c->s == '?') { lazy = true; c->s++; } else if (c->s < c->e && *c->s == '+') { poss = true; c->s++; } if (lo > 1000 || hi > 1000) { c->err = "repeat count too large"; return; }
        int len = c->n - at; if (poss) { shift(c, at, 1); c->p[at] = (ins_t){ .op = I_ATOM }; at++; } int body = at, blen = len;
#define SPL(i, a, b) do { c->p[i].op = I_SPLIT; c->p[i].x = lazy ? (b) : (a); c->p[i].y = lazy ? (a) : (b); } while (0)
        if (lo == 0 && hi == -1) { int g = c->loops++; shift(c, at, 2); SPL(at, at + 1, c->n + 2); c->p[at + 1] = (ins_t){ .op = I_G, .x = g }; emit(c, I_CHK, g, 0); emit(c, I_JMP, at, 0); } else if (lo == 0 && hi == 1) { shift(c, at, 1); SPL(at, at + 1, c->n); }
        else if (lo == 0 && hi == 0) c->n = at; else { for (int i = 1; i < lo; i++) dup(c, body, body + blen); if (hi == -1) { int g = c->loops++, st = c->n; emit(c, I_SPLIT, 0, 0); emit(c, I_G, g, 0); dup(c, body, body + blen); emit(c, I_CHK, g, 0); emit(c, I_JMP, st, 0); SPL(st, st + 1, c->n); } else if (hi > lo) { int fix[1000], nf = 0; if (lo == 0) { shift(c, at, 1); fix[nf++] = at; body++; } for (int i = MAX(lo, 1); i < hi; i++) { fix[nf++] = emit(c, I_SPLIT, 0, 0); dup(c, body, body + blen); } for (int i = 0; i < nf; i++) SPL(fix[i], fix[i] + 1, c->n); } }
        if (poss) { emit(c, I_END, 0, 0); c->p[at - 1].x = c->n; at--; }
    }
}
static void atom(re_t *c) {
    int at = c->n; u32 x = *c->s++;
    if (x == '(') {
        int fl = c->fl, cap = -1, look = -1;
        if (c->s < c->e && *c->s == '?') {
            c->s++; u32 k = c->s < c->e ? *c->s++ : 0; if (k == ':') {} else if (k == '=' || k == '!') { look = emit(c, I_LOOK, 0, 0); c->p[look].neg = k == '!'; } else if (k == '>') look = emit(c, I_ATOM, 0, 0); else if (k == '<' && c->s < c->e && (*c->s == '=' || *c->s == '!')) { look = emit(c, I_LOOK, 0, 0); c->p[look].neg = *c->s++ == '!'; c->p[look].back = true; } else if (k == '<') { while (c->s < c->e && *c->s != '>') c->s++; c->s++; cap = ++c->groups; }
            else { bool on = true; for (;; k = c->s < c->e ? *c->s++ : ')') { int b = k == 'i' ? 2 : k == 'm' ? 8 : k == 's' ? 32 : k == 'x' ? 4 : k == 'u' || k == 'd' || k == 'U' ? 64 : 0; if (k == '-') on = false; else if (b) { if (on) fl |= b; else fl &= ~b; } else if (k == ')') { c->fl = fl; return; } else if (k == ':') { int old = c->fl; c->fl = fl; fl = old; break; } else { c->err = "bad group"; return; } } }
        } else cap = ++c->groups;
        if (cap > 0) emit(c, I_SAVE, cap * 2, 0);
        int inner = c->n; (void)inner; int keep = c->fl; alt(c); (void)keep; if (c->s >= c->e || *c->s != ')') { if (!c->err) c->err = "missing )"; return; } c->s++; c->fl = fl; if (cap > 0) emit(c, I_SAVE, cap * 2 + 1, 0); if (look >= 0) { emit(c, I_END, 0, 0); c->p[look].x = c->n; }
    } else if (x == '[') { int i = emit(c, I_SET, 0, 0); cset_t *k = klass(c); c->p[i].set = k; } else if (x == '.') emit(c, I_ANY, c->fl & 32, 0); else if (x == '^') { emit(c, c->fl & 8 ? I_BOL : I_BOI, 0, 0); return; } else if (x == '$') { emit(c, c->fl & 8 ? I_EOL : I_EOZ, 0, 0); return; }
    else if (x == '\\') {
        if (c->s >= c->e) { c->err = "trailing backslash"; return; } u32 e = *c->s; if (e == 'd' || e == 'w' || e == 's' || e == 'D' || e == 'W' || e == 'S') { c->s++; int i = emit(c, I_SET, 0, 0); cset_t *k = cset(c); esc_class(c, k, e); c->p[i].set = k; } else if (e == 'p' || e == 'P') { c->s++; int i = emit(c, I_SET, 0, 0); cset_t *k = cset(c); k->neg = e == 'P'; prop(c, k); c->p[i].set = k; } else if (e == 'b' || e == 'B') { c->s++; emit(c, e == 'b' ? I_WB : I_NWB, 0, 0); return; } else if (e == 'A' || e == 'G') { c->s++; emit(c, I_BOI, 0, 0); return; } else if (e == 'z') { c->s++; emit(c, I_EOI, 0, 0); return; } else if (e == 'Z') { c->s++; emit(c, I_EOZ, 0, 0); return; }
        else if (e >= '1' && e <= '9') { c->s++; emit(c, I_REF, (int)e - '0', 0); } else if (e == 'Q') { c->s++; while (c->s < c->e && !(*c->s == '\\' && c->s + 1 < c->e && c->s[1] == 'E')) emit(c, I_CHAR, *c->s++, 0); c->s = MIN(c->s + 2, c->e); return; } else if (e == 'E') { c->s++; return; } else emit(c, I_CHAR, esc_char(c), 0);
    } else if (x == '*' || x == '+' || x == '?') { c->err = "nothing to repeat"; return; } else if ((c->fl & 4) && (x == ' ' || x == '\n' || x == '\t' || x == '\r')) return; else if ((c->fl & 4) && x == '#') { while (c->s < c->e && *c->s != '\n') c->s++; return; } else emit(c, I_CHAR, (int)x, 0);
    quant(c, at);
}
static void alt(re_t *c) { int at = c->n, ends[200], ne = 0; for (;;) { while (c->s < c->e && *c->s != '|' && *c->s != ')' && !c->err) atom(c); if (c->s < c->e && *c->s == '|' && !c->err) { c->s++; shift(c, at, 1); c->p[at].op = I_SPLIT; c->p[at].x = at + 1; for (int i = 0; i < ne; i++) ends[i] = ends[i] >= at ? ends[i] + 1 : ends[i]; if (ne < 200) ends[ne++] = emit(c, I_JMP, 0, 0); c->p[at].y = c->n; at = c->n; continue; } break; } for (int i = 0; i < ne; i++) c->p[ends[i]].x = c->n; }
static void re_free(re_t *c) { if (!c) return; for (int i = 0; i < c->ns; i++) { kfree(c->sets[i]->r); kfree(c->sets[i]->sub); kfree(c->sets[i]); } kfree(c->sets); kfree(c->p); kfree(c); }

/* the matcher: explicit stack of choices, so long texts cannot overflow the C stack */
typedef struct { int pc, pos, slot, old; } bt_t;
typedef struct { const u16 *s; int st, en, lo, hi; int *cap; int nslot; bt_t *b; int nb, capb; ma_t *m; u32 steps; bool dead; } run_t;
static void pushb(run_t *r, int pc, int pos, int slot, int old) { if (r->nb == r->capb) { if (r->capb > 4000000) { r->dead = true; return; } r->capb = MAX(256, r->capb * 2); r->b = krealloc(r->b, r->capb * sizeof(bt_t)); if (!r->b) { r->dead = true; r->capb = r->nb = 0; return; } } r->b[r->nb++] = (bt_t){ pc, pos, slot, old }; }
static bool word(u32 c) { return (c | 32) - 'a' < 26u || c - '0' < 10u || c == '_' || (c >= 0xC0 && c < 0x2000 && c != 0xD7 && c != 0xF7); }
static bool nl(u32 c) { return c == '\n' || c == '\r' || c == 0x85 || c == 0x2028 || c == 0x2029; }
static int go(run_t *r, const ins_t *p, int pc, int i, int stop) {                        /* returns the end position or -1; stop: pc of I_END that finishes this level */
    int base = r->nb; const u16 *s = r->s;
#define FAIL goto fail
#define SET(sl, v) do { pushb(r, -1, 0, sl, r->cap[sl]); r->cap[sl] = (v); } while (0)
    for (;;) {
        if (r->dead) return -1; const ins_t *q = &p[pc];
        switch (q->op) {
        case I_CHAR: if (i >= r->en) { r->m->hit = true; FAIL; } if (s[i] != q->x && !(q->ic && low(s[i]) == low((u32)q->x))) FAIL; i++; pc++; continue;
        case I_ANY: if (i >= r->en) { r->m->hit = true; FAIL; } if (!q->x && nl(s[i])) FAIL; i++; if (s[i - 1] >= 0xD800 && s[i - 1] < 0xDC00 && i < r->en && s[i] >= 0xDC00 && s[i] < 0xE000) i++; pc++; continue;
        case I_SET: if (i >= r->en) { r->m->hit = true; FAIL; } if (!inset_(q->set, s[i], q->ic)) FAIL; i++; pc++; continue;
        case I_SPLIT: pushb(r, q->y, i, -1, 0); pc = q->x; continue; case I_JMP: pc = q->x; continue; case I_SAVE: SET(q->x, i); pc++; continue;
        case I_G: SET(r->nslot + q->x, i); pc++; continue; case I_CHK: if (r->cap[r->nslot + q->x] == i) { pc += 2; continue; } pc++; continue;      /* an empty round ends the loop */
        case I_BOI: if (i != r->lo) FAIL; pc++; continue; case I_EOI: if (i != r->hi) FAIL; r->m->hit = true; pc++; continue; case I_EOZ: if (i == r->hi || (i == r->hi - 1 && nl(s[i])) || (i == r->hi - 2 && s[i] == '\r' && s[i + 1] == '\n')) { r->m->hit = r->m->req = true; pc++; continue; } FAIL;
        case I_BOL: if (i == r->lo || (nl(s[i - 1]) && i < r->hi && !(s[i - 1] == '\r' && s[i] == '\n'))) { pc++; continue; } FAIL; case I_EOL: if (i == r->hi || nl(s[i])) { pc++; continue; } FAIL;
        case I_WB: case I_NWB: { bool a = i > r->lo && word(s[i - 1]), b = i < r->hi && word(s[i]); if ((a != b) != (q->op == I_WB)) FAIL; pc++; continue; }
        case I_REF: { int a = r->cap[q->x * 2], b = r->cap[q->x * 2 + 1]; if (q->x * 2 + 1 >= r->nslot || a < 0 || b < 0) FAIL; if (i + b - a > r->en) FAIL; for (int k = 0; k < b - a; k++) if (s[a + k] != s[i + k] && !(q->ic && low(s[a + k]) == low(s[i + k]))) goto fail; i += b - a; pc++; continue; }
        case I_LOOK: { int e = -1; if (q->back) { int en = r->en; r->en = i; for (int k = i; k >= r->lo && e < 0; k--) { int z = go(r, p, pc + 1, k, q->x - 1); if (z == i) e = z; } r->en = en; } else e = go(r, p, pc + 1, i, q->x - 1); if ((e >= 0) == q->neg) FAIL; pc = q->x; continue; }
        case I_ATOM: { int e = go(r, p, pc + 1, i, q->x - 1); if (e < 0) FAIL; i = e; pc = q->x; continue; }
        case I_END: if (pc == stop) { int k = base; for (int z = base; z < r->nb; z++) if (r->b[z].slot >= 0) r->b[k++] = r->b[z]; r->nb = k; return i; } pc++; continue;      /* keep capture undo records only */
        }
    fail:
        if (++r->steps > 50000000u) { r->dead = true; return -1; }
        for (;;) { if (r->nb == base) return -1; bt_t b = r->b[--r->nb]; if (b.slot >= 0) { r->cap[b.slot] = b.old; continue; } pc = b.pc; i = b.pos; break; }
    }
}
static bool attempt(ma_t *m, const u16 *s, int len, int from, int mode, i32 *out) {       /* mode 0 find, 1 lookingAt, 2 matches */
    re_t *re = m->re; int ns = (re->groups + 1) * 2; run_t r = { .s = s, .st = m->st, .en = m->en, .m = m, .nslot = ns }; r.lo = m->anch ? m->st : 0; r.hi = m->anch ? m->en : len; r.cap = kmalloc((ns + re->loops) * 4); m->hit = m->req = false; int e = -1, i = from;
    for (; i <= m->en; i++) { for (int k = 0; k < ns + re->loops; k++) r.cap[k] = -1; r.nb = 0; e = go(&r, re->p, 0, i, re->n - 1 - (mode == 2 ? 0 : 1)); if (e >= 0 || mode || r.dead) break; }
    if (e >= 0) { r.cap[0] = i; r.cap[1] = e; for (int k = 0; k < ns; k++) out[k] = r.cap[k]; for (int k = 0; k < ns; k += 2) if (out[k] < 0 || out[k + 1] < 0) out[k] = out[k + 1] = -1; m->pos = e == i ? e + 1 : e; } kfree(r.cap); kfree(r.b); return e >= 0;
}
N(p_compile) {
    jobj *s = REF(a[0]); re_t *c = kzalloc(sizeof *c); u32 n = str_len(s); u16 *x = kmalloc(n * 2 + 2); memcpy(x, str_ch(s), n * 2); c->s = x; c->e = x + n; c->fl = (int)a[1]; if (a[1] & 16) while (c->s < c->e) emit(c, I_CHAR, *c->s++, 0); else alt(c); if (c->s < c->e && !c->err) c->err = "unmatched )"; int at = (int)(c->s - x); kfree(x);
    if (c->err) { volatile u32 d = (u32)str_new8(t, c->err); re_free(c); jobj *e = jnew(t, "java/util/regex/PatternSyntaxException", "(Ljava/lang/String;Ljava/lang/String;I)V", d, a[0], at); if (e) t->exc = e; return; }
    emit(c, I_END, 0, 0); emit(c, I_EOI, 0, 0); emit(c, I_END, 0, 0);                     /* find stops at the first END, matches() must also reach the end */
    RJ(r, (u32)c);
}
N(p_close) { re_free(PTR(re_t, 0)); } N(m_open) { ma_t *m = kzalloc(sizeof *m); m->re = PTR(re_t, 0); m->anch = true; RJ(r, (u32)m); } N(m_close) { kfree(PTR(ma_t, 0)); }
N(m_input) { ma_t *m = PTR(ma_t, 0); m->st = (int)a[3]; m->en = (int)a[4]; m->pos = m->st; } N(m_find) { ma_t *m = PTR(ma_t, 0); jobj *s = REF(a[2]); if (a[3] > str_len(s)) return; r[0] = attempt(m, str_ch(s), (int)str_len(s), (int)a[3], 0, ARR(a[4])->i); } N(m_next) { ma_t *m = PTR(ma_t, 0); jobj *s = REF(a[2]); if (m->pos > m->en) return; r[0] = attempt(m, str_ch(s), (int)str_len(s), m->pos, 0, ARR(a[3])->i); }
N(m_look) { ma_t *m = PTR(ma_t, 0); jobj *s = REF(a[2]); r[0] = attempt(m, str_ch(s), (int)str_len(s), m->st, 1, ARR(a[3])->i); }
N(m_match) { ma_t *m = PTR(ma_t, 0); jobj *s = REF(a[2]); re_t *re = m->re; int n = re->n; re->p[n - 3].op = I_JMP; re->p[n - 3].x = n - 2; r[0] = attempt(m, str_ch(s), (int)str_len(s), m->st, 2, ARR(a[3])->i); re->p[n - 3].op = I_END; }
N(m_count) { r[0] = (u32)PTR(ma_t, 0)->re->groups; } N(m_hit) { r[0] = PTR(ma_t, 0)->hit; } N(m_req) { r[0] = PTR(ma_t, 0)->req; } N(m_anch) { PTR(ma_t, 0)->anch = a[2]; } N(m_trans) { PTR(ma_t, 0)->trans = a[2]; }

/* ================= big integers: magnitude words, least significant first ================= */
typedef struct { u32 *w; int n, cap; bool neg; } bn_t;
static void bfit(bn_t *b, int n) { if (n > b->cap) { b->cap = n + 4; b->w = krealloc(b->w, b->cap * 4); } } static void btrim(bn_t *b) { while (b->n && !b->w[b->n - 1]) b->n--; if (!b->n) b->neg = false; }
static void bset(bn_t *d, const bn_t *s) { if (d == s) return; bfit(d, s->n); memcpy(d->w, s->w, s->n * 4); d->n = s->n; d->neg = s->neg; } static void bzero_(bn_t *b) { kfree(b->w); memset(b, 0, sizeof *b); }
static int mcmp(const bn_t *a, const bn_t *b) { if (a->n != b->n) return a->n < b->n ? -1 : 1; for (int i = a->n - 1; i >= 0; i--) if (a->w[i] != b->w[i]) return a->w[i] < b->w[i] ? -1 : 1; return 0; } static int bcmp_(const bn_t *a, const bn_t *b) { if (a->neg != b->neg) return a->neg ? -1 : 1; int c = mcmp(a, b); return a->neg ? -c : c; }
static void madd(bn_t *r, const bn_t *a, const bn_t *b) { int n = MAX(a->n, b->n); bn_t o = {0}; bfit(&o, n + 1); u64 c = 0; for (int i = 0; i < n; i++) { c += (u64)(i < a->n ? a->w[i] : 0) + (i < b->n ? b->w[i] : 0); o.w[i] = (u32)c; c >>= 32; } o.w[n] = (u32)c; o.n = n + 1; o.neg = r->neg; bool g = r->neg; bzero_(r); *r = o; r->neg = g; btrim(r); }
static void msub(bn_t *r, const bn_t *a, const bn_t *b) { bn_t o = {0}; bfit(&o, a->n); i64 c = 0; for (int i = 0; i < a->n; i++) { c += (i64)a->w[i] - (i < b->n ? b->w[i] : 0); o.w[i] = (u32)c; c >>= 32; } o.n = a->n; bool g = r->neg; bzero_(r); *r = o; r->neg = g; btrim(r); }
static void baddx(bn_t *r, const bn_t *a, const bn_t *b, bool bneg) { bool an = a->neg; bn_t x = {0}, y = {0}; bset(&x, a); bset(&y, b); if (an == bneg) { madd(r, &x, &y); r->neg = an; } else { int c = mcmp(&x, &y); if (c >= 0) { msub(r, &x, &y); r->neg = an; } else { msub(r, &y, &x); r->neg = bneg; } } btrim(r); bzero_(&x); bzero_(&y); }
static void bmul(bn_t *r, const bn_t *a, const bn_t *b) { bn_t o = {0}; bfit(&o, a->n + b->n + 1); memset(o.w, 0, o.cap * 4); for (int i = 0; i < a->n; i++) { u64 c = 0; for (int j = 0; j < b->n; j++) { c += (u64)a->w[i] * b->w[j] + o.w[i + j]; o.w[i + j] = (u32)c; c >>= 32; } o.w[i + b->n] = (u32)c; } o.n = a->n + b->n; o.neg = a->neg != b->neg; btrim(&o); bzero_(r); *r = o; }
static u32 bdivw(bn_t *b, u32 d) { u64 c = 0; for (int i = b->n - 1; i >= 0; i--) { c = c << 32 | b->w[i]; b->w[i] = (u32)(c / d); c %= d; } btrim(b); return (u32)c; } static void bmulw(bn_t *b, u32 m, u32 add) { u64 c = add; for (int i = 0; i < b->n; i++) { c += (u64)b->w[i] * m; b->w[i] = (u32)c; c >>= 32; } if (c) { bfit(b, b->n + 1); b->w[b->n++] = (u32)c; } }
static int bbits(const bn_t *b) { return b->n ? b->n * 32 - __builtin_clz(b->w[b->n - 1]) : 0; }
static void bshift(bn_t *r, const bn_t *a, int s) { bn_t o = {0}; if (s >= 0) { int w = s / 32, k = s % 32; bfit(&o, a->n + w + 1); memset(o.w, 0, o.cap * 4); for (int i = 0; i < a->n; i++) { o.w[i + w] |= a->w[i] << k; if (k) o.w[i + w + 1] |= a->w[i] >> (32 - k); } o.n = a->n + w + 1; } else { int w = -s / 32, k = -s % 32; if (a->n > w) { bfit(&o, a->n - w); for (int i = w; i < a->n; i++) o.w[i - w] = a->w[i] >> k | (k && i + 1 < a->n ? a->w[i + 1] << (32 - k) : 0); o.n = a->n - w; } } o.neg = a->neg; btrim(&o); bzero_(r); *r = o; }
static void bdivmod(bn_t *q, bn_t *m, const bn_t *a, const bn_t *b) {                     /* truncated, like Java */
    bn_t x = {0}, y = {0}, z = {0}; bset(&x, a); bset(&y, b); bool an = a->neg, bnn = b->neg; x.neg = y.neg = false; if (mcmp(&x, &y) < 0) {} else if (y.n == 1) { u32 rm = bdivw(&x, y.w[0]); bset(&z, &x); bfit(&x, 1); x.w[0] = rm; x.n = 1; btrim(&x); }
    else { int s = bbits(&x) - bbits(&y); bn_t d = {0}; bshift(&d, &y, s); bfit(&z, s / 32 + 1); memset(z.w, 0, z.cap * 4); z.n = s / 32 + 1; for (; s >= 0; s--) { if (mcmp(&x, &d) >= 0) { msub(&x, &x, &d); z.w[s / 32] |= 1u << (s % 32); } for (int i = 0; i < d.n; i++) d.w[i] = d.w[i] >> 1 | (i + 1 < d.n ? d.w[i + 1] << 31 : 0); btrim(&d); } btrim(&z); bzero_(&d); }
    if (q) { bset(q, &z); q->neg = q->n && an != bnn; } if (m) { bset(m, &x); m->neg = m->n && an; } bzero_(&x); bzero_(&y); bzero_(&z);
}
static void bnnmod(bn_t *r, const bn_t *a, const bn_t *m) { bn_t x = {0}, y = {0}; bset(&y, m); bdivmod(NULL, &x, a, &y); if (x.neg) baddx(&x, &x, &y, false); bset(r, &x); bzero_(&x); bzero_(&y); }
#define B(w) PTR(bn_t, w)
N(b_new) { RJ(r, (u32)kzalloc(sizeof(bn_t))); } N(b_cmp) { r[0] = (u32)bcmp_(B(0), B(2)); } N(b_copy) { bset(B(0), B(2)); } static void setl(bn_t *b, u64 v, bool neg) { bfit(b, 2); b->w[0] = (u32)v; b->w[1] = (u32)(v >> 32); b->n = 2; b->neg = neg; btrim(b); } N(b_putl) { i64 v = J(a + 2); setl(B(0), v < 0 ? 0 - (u64)v : (u64)v, v < 0); } N(b_putul) { setl(B(0), (u64)J(a + 2), a[4]); }
static int parse(bn_t *b, const char *s, int base) { bool neg = *s == '-'; if (neg) s++; b->n = 0; int k = 0; for (; *s; s++, k++) { int h = *s | 32, v = h >= '0' && h <= '9' ? h - '0' : h >= 'a' && h <= 'f' ? h - 'a' + 10 : 99; if (v >= base) break; bmulw(b, (u32)base, (u32)v); } btrim(b); b->neg = neg && b->n; return k + neg; } N(b_dec) { char *s = str_dup8(REF(a[2])); r[0] = (u32)parse(B(0), s, 10); kfree(s); } N(b_hex) { char *s = str_dup8(REF(a[2])); r[0] = (u32)parse(B(0), s, 16); kfree(s); }
static void frombe(bn_t *b, const u8 *p, int n) { bfit(b, n / 4 + 1); memset(b->w, 0, b->cap * 4); for (int i = 0; i < n; i++) b->w[i / 4] |= (u32)p[n - 1 - i] << (8 * (i % 4)); b->n = n / 4 + 1; b->neg = false; btrim(b); } N(b_bin) { frombe(B(3), ARR(a[0])->b, (int)a[1]); B(3)->neg = a[2] && B(3)->n; } N(b_lit) { bn_t *b = B(3); int n = (int)a[1]; bfit(b, n + 1); memcpy(b->w, ARR(a[0])->u, n * 4); b->n = n; b->neg = a[2]; btrim(b); }
N(b_twos) { int n = (int)a[1]; const u8 *p = ARR(a[0])->b; bn_t *b = B(2); if (n && p[0] & 128) { u8 *q = kmalloc(n); int c = 1; for (int i = n - 1; i >= 0; i--) { int v = (p[i] ^ 255) + c; q[i] = (u8)v; c = v >> 8; } frombe(b, q, n); b->neg = b->n > 0; kfree(q); } else frombe(b, p, n); } N(b_long) { bn_t *b = B(0); u64 v = (b->n ? b->w[0] : 0) | (u64)(b->n > 1 ? b->w[1] : 0) << 32; RJ(r, b->neg ? (i64)(0 - v) : (i64)v); }
N(b_todec) { bn_t x = {0}; bset(&x, B(0)); int cap = x.n * 10 + 12; char *s = kmalloc(cap), *p = s + cap - 1; *p = 0; if (!x.n) *--p = '0'; while (x.n) { u32 d = bdivw(&x, 1000000000u); for (int i = 0; i < 9 && (x.n || d); i++) { *--p = (char)('0' + d % 10); d /= 10; } } if (B(0)->neg) *--p = '-'; r[0] = (u32)str_new8(t, p); kfree(s); bzero_(&x); }
N(b_ints) { bn_t *b = B(0); jarr *x = arr_prim(t, 'I', b->n); if (x) memcpy(x->u, b->w, b->n * 4); r[0] = (u32)x; } N(b_sign) { r[0] = (u32)(!B(0)->n ? 0 : B(0)->neg ? -1 : 1); } N(b_setneg) { bn_t *b = B(0); b->neg = (i32)a[2] != 0 && b->n; } N(b_len) { r[0] = (u32)bbits(B(0)); } N(b_isset) { bn_t *b = B(0); u32 i = a[2]; r[0] = (int)(i / 32) < b->n && (b->w[i / 32] >> (i % 32) & 1); } N(b_shift) { bshift(B(0), B(2), (int)a[4]); }
N(b_addw) { bn_t x = {0}; i32 v = (i32)a[2]; setl(&x, v < 0 ? 0 - (u64)(i64)v : (u64)v, v < 0); baddx(B(0), B(0), &x, x.neg); bzero_(&x); } N(b_mulw) { bmulw(B(0), a[2], 0); } N(b_modw) { bn_t x = {0}; bset(&x, B(0)); r[0] = bdivw(&x, a[2]); bzero_(&x); } N(b_add) { baddx(B(0), B(2), B(4), B(4)->neg); } N(b_sub) { baddx(B(0), B(2), B(4), !B(4)->neg); } N(b_mul) { bmul(B(0), B(2), B(4)); } N(b_div) { bn_t q = {0}, m = {0}; bdivmod(&q, &m, B(4), B(6)); if (a[0]) bset(B(0), &q); if (a[2]) bset(B(2), &m); bzero_(&q); bzero_(&m); } N(b_nnmod) { bnnmod(B(0), B(2), B(4)); }
N(b_gcd) { bn_t x = {0}, y = {0}, z = {0}; bset(&x, B(2)); bset(&y, B(4)); x.neg = y.neg = false; while (y.n) { bdivmod(NULL, &z, &x, &y); bset(&x, &y); bset(&y, &z); } bset(B(0), &x); bzero_(&x); bzero_(&y); bzero_(&z); }
static void modexp(bn_t *r, const bn_t *g, const bn_t *e, const bn_t *m) { bn_t x = {0}, o = {0}; if (m) bnnmod(&x, g, m); else bset(&x, g); setl(&o, 1, false); for (int i = 0, n = bbits(e); i < n; i++) { if (e->w[i / 32] >> (i % 32) & 1) { bmul(&o, &o, &x); if (m) bnnmod(&o, &o, m); } if (i + 1 < n) { bmul(&x, &x, &x); if (m) bnnmod(&x, &x, m); } } if (m) bnnmod(&o, &o, m); bset(r, &o); bzero_(&x); bzero_(&o); } N(b_exp) { modexp(B(0), B(2), B(4), NULL); } N(b_modexp) { modexp(B(0), B(2), B(4), B(6)); }
N(b_inv) { bn_t r0 = {0}, r1 = {0}, s0 = {0}, s1 = {0}, q = {0}, z = {0}; bset(&r0, B(4)); bnnmod(&r1, B(2), B(4)); setl(&s1, 1, false); while (r1.n) { bdivmod(&q, &z, &r0, &r1); bset(&r0, &r1); bset(&r1, &z); bmul(&z, &q, &s1); baddx(&z, &s0, &z, !z.neg); bset(&s0, &s1); bset(&s1, &z); } if (r0.n == 1 && r0.w[0] == 1) bnnmod(B(0), &s0, B(4)); else jthrow(t, "java/lang/ArithmeticException", "BigInteger not invertible"); bzero_(&r0); bzero_(&r1); bzero_(&s0); bzero_(&s1); bzero_(&q); bzero_(&z); }
static bool prime(const bn_t *n) { if (!n->n || n->neg) return false; if (n->n == 1 && n->w[0] < 4) return n->w[0] > 1; if (!(n->w[0] & 1)) return false; static const u16 sp[] = { 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37 }; bn_t one = {0}, m1 = {0}, d = {0}, x = {0}, g = {0}; setl(&one, 1, false); baddx(&m1, n, &one, true); int s = 0; bset(&d, &m1); while (!(d.w[0] & 1)) { bshift(&d, &d, -1); s++; } bool ok = true; for (int i = 0; i < 11 && ok; i++) { bset(&x, n); if (!bdivw(&x, sp[i])) { ok = n->n == 1 && n->w[0] == sp[i]; break; } setl(&g, sp[i], false); modexp(&x, &g, &d, n); if (!mcmp(&x, &one) || !mcmp(&x, &m1)) continue; int k = 1; for (; k < s; k++) { bmul(&x, &x, &x); bnnmod(&x, &x, n); if (!mcmp(&x, &m1)) break; } ok = k < s; } bzero_(&one); bzero_(&m1); bzero_(&d); bzero_(&x); bzero_(&g); return ok; } N(b_isprime) { r[0] = prime(B(0)); } N(b_genprime) { bn_t *b = B(0); int n = (int)a[2]; bfit(b, n / 32 + 1); do { b->n = (n + 31) / 32; rand_bytes(b->w, b->n * 4); if (n % 32) b->w[b->n - 1] &= (1u << (n % 32)) - 1; b->w[(n - 1) / 32] |= 1u << ((n - 1) % 32); b->w[0] |= 1; b->neg = false; } while (!prime(b)); }

#define PA "java/util/regex/Pattern"
#define MT "java/util/regex/Matcher"
#define BN "java/math/NativeBN"
const natdef_j NAT_RE[] = {
    { PA, "compileImpl", p_compile }, { PA, "closeImpl", p_close }, { MT, "openImpl", m_open }, { MT, "closeImpl", m_close }, { MT, "setInputImpl", m_input }, { MT, "findImpl", m_find }, { MT, "findNextImpl", m_next }, { MT, "lookingAtImpl", m_look }, { MT, "matchesImpl", m_match }, { MT, "groupCountImpl", m_count }, { MT, "hitEndImpl", m_hit }, { MT, "requireEndImpl", m_req }, { MT, "useAnchoringBoundsImpl", m_anch }, { MT, "useTransparentBoundsImpl", m_trans },
    { BN, "BN_new", b_new }, { BN, "BN_cmp", b_cmp }, { BN, "BN_copy", b_copy }, { BN, "putLongInt", b_putl }, { BN, "putULongInt", b_putul }, { BN, "BN_dec2bn", b_dec }, { BN, "BN_hex2bn", b_hex }, { BN, "BN_bin2bn", b_bin }, { BN, "litEndInts2bn", b_lit }, { BN, "twosComp2bn", b_twos }, { BN, "longInt", b_long }, { BN, "BN_bn2dec", b_todec }, { BN, "bn2litEndInts", b_ints }, { BN, "sign", b_sign }, { BN, "BN_set_negative", b_setneg }, { BN, "bitLength", b_len }, { BN, "BN_is_bit_set", b_isset }, { BN, "BN_shift", b_shift }, { BN, "BN_add_word", b_addw }, { BN, "BN_mul_word", b_mulw }, { BN, "BN_mod_word", b_modw }, { BN, "BN_add", b_add }, { BN, "BN_sub", b_sub }, { BN, "BN_gcd", b_gcd }, { BN, "BN_mul", b_mul }, { BN, "BN_exp", b_exp }, { BN, "BN_div", b_div }, { BN, "BN_nnmod", b_nnmod }, { BN, "BN_mod_exp", b_modexp }, { BN, "BN_mod_inverse", b_inv }, { BN, "BN_is_prime_ex", b_isprime }, { BN, "BN_generate_prime_ex", b_genprime },
};
const int NAT_RE_N = ARRAY_LEN(NAT_RE);
