/* DEX files: parsing, class loading and linking, name resolution. */
#include "vm.h"

u32 uleb(const u8 **p) { u32 r = 0; int s = 0; u8 b; do { b = *(*p)++; r |= (u32)(b & 127) << s; s += 7; } while (b & 128); return r; }
i32 sleb(const u8 **p) { i32 r = 0; int s = 0; u8 b; do { b = *(*p)++; r |= (i32)(b & 127) << s; s += 7; } while (b & 128); if (s < 32 && (b & 64)) r |= -(1 << s); return r; }

/* ---- interned names: equal names share one pointer ---- */
static u32 shash(const char *s, int n) { u32 h = 5381; while (n--) h = h * 33 ^ (u8)*s++; return h; }
const char *sym(jvm *vm, const char *s, int len) {
    if (len < 0) len = strlen(s);
    if (vm->symn * 2 >= vm->symcap) {
        u32 oc = vm->symcap, nc = oc ? oc * 2 : 32768; const char **o = vm->symt, **n = kzalloc(nc * sizeof *n); if (!n) panic("apk: no memory for names");
        for (u32 i = 0; i < oc; i++) if (o[i]) { u32 h = shash(o[i], strlen(o[i])) & (nc - 1); while (n[h]) h = (h + 1) & (nc - 1); n[h] = o[i]; }
        kfree(o); vm->symt = n; vm->symcap = nc;
    }
    u32 h = shash(s, len) & (vm->symcap - 1); while (vm->symt[h]) { if (!strncmp(vm->symt[h], s, len) && !vm->symt[h][len]) return vm->symt[h]; h = (h + 1) & (vm->symcap - 1); }
    char *c = kstrndup(s, len); vm->symt[h] = c; vm->symn++; return c;
}
const char *dex_str(dex_t *d, u32 i) { const u8 *p = d->d + d->sid[i]; uleb(&p); return (const char *)p; }
const char *dex_sym(jvm *vm, dex_t *d, u32 i) { if (!d->sym[i]) d->sym[i] = sym(vm, dex_str(d, i), -1); return d->sym[i]; }
const char *dex_desc(jvm *vm, dex_t *d, u32 t) { return dex_sym(vm, d, d->tid[t]); }
const char *dex_sig(jvm *vm, dex_t *d, u32 p) {
    if (d->sig[p]) return d->sig[p];
    const u32 *q = d->pid + 3 * p; str_t s = {0}; str_putc(&s, '('); if (q[2]) { const u32 *l = (const u32 *)(d->d + q[2]); const u16 *t = (const u16 *)(l + 1); for (u32 i = 0; i < *l; i++) str_puts(&s, dex_str(d, d->tid[t[i]])); }
    str_putc(&s, ')'); str_puts(&s, dex_str(d, d->tid[q[1]])); d->sig[p] = sym(vm, s.s, s.len); str_free(&s); return d->sig[p];
}
bool dex_add(jvm *vm, const u8 *b, u32 len, bool app) {
    if (len < 112 || memcmp(b, "dex\n", 4) || vm->ndex == 8) return false;
    const u32 *h = (const u32 *)b; dex_t *d = kzalloc(sizeof *d); if (!d) return false;
    d->d = b; d->len = len; d->app = app; d->ns = h[14]; d->sid = (void *)(b + h[15]); d->nt = h[16]; d->tid = (void *)(b + h[17]); d->np = h[18]; d->pid = (void *)(b + h[19]); d->nf = h[20]; d->fid = (void *)(b + h[21]); d->nm = h[22]; d->mid = (void *)(b + h[23]); d->nc = h[24]; d->cdef = (void *)(b + h[25]);
    if (h[15] + d->ns * 4 > len || h[25] + d->nc * 32 > len) { kfree(d); return false; }
    u32 n = 16; while (n < d->nc * 2) n *= 2; d->hmask = n - 1;
    d->sym = kzalloc(d->ns * 4 + 4); d->sig = kzalloc(d->np * 4 + 4); d->str = kzalloc(d->ns * 4 + 4); d->cls = kzalloc(d->nt * 4 + 4); d->meth = kzalloc(d->nm * 4 + 4); d->fld = kzalloc(d->nf * 4 + 4); d->hash = kmalloc(n * 4);
    if (!d->sym || !d->sig || !d->str || !d->cls || !d->meth || !d->fld || !d->hash) return false;
    memset(d->hash, 255, n * 4);
    for (u32 i = 0; i < d->nc; i++) { const char *s = dex_str(d, d->tid[d->cdef[i * 8]]); u32 k = shash(s, strlen(s)) & d->hmask; while (d->hash[k] >= 0) k = (k + 1) & d->hmask; d->hash[k] = (int)i; }
    vm->dex[vm->ndex++] = d; return true;
}
static int dex_find(dex_t *d, const char *desc) { u32 k = shash(desc, strlen(desc)) & d->hmask; for (; d->hash[k] >= 0; k = (k + 1) & d->hmask) if (!strcmp(dex_str(d, d->tid[d->cdef[d->hash[k] * 8]]), desc)) return d->hash[k]; return -1; }

/* ---- class table ---- */
static void ct_put(jvm *vm, jclass *c) {
    if (vm->ctn * 2 >= vm->ctcap) { u32 oc = vm->ctcap, nc = oc ? oc * 2 : 4096; jclass **o = vm->ct, **n = kzalloc(nc * 4); for (u32 i = 0; i < oc; i++) if (o[i]) { u32 h = ((u32)o[i]->desc >> 4) & (nc - 1); while (n[h]) h = (h + 1) & (nc - 1); n[h] = o[i]; } kfree(o); vm->ct = n; vm->ctcap = nc; }
    u32 h = ((u32)c->desc >> 4) & (vm->ctcap - 1); while (vm->ct[h]) h = (h + 1) & (vm->ctcap - 1); vm->ct[h] = c; vm->ctn++; c->next = vm->all; vm->all = c;
}
static jclass *ct_get(jvm *vm, const char *desc) { if (!vm->ctcap) return NULL; for (u32 h = ((u32)desc >> 4) & (vm->ctcap - 1); vm->ct[h]; h = (h + 1) & (vm->ctcap - 1)) if (vm->ct[h]->desc == desc) return vm->ct[h]; return NULL; }
static jclass *cls_alloc(jvm *vm, const char *desc) { jclass *c = kzalloc(sizeof *c); if (!c) panic("apk: no memory for classes"); c->vm = vm; c->desc = desc; c->cls = vm->c_Class; return c; }
static bool wide(char c) { return c == 'J' || c == 'D'; }

jmethod *method_own(jclass *c, const char *name, const char *sig) { for (int i = 0; i < c->nm; i++) if (!strcmp(c->m[i].name, name) && (!sig || !strcmp(c->m[i].sig, sig))) return &c->m[i]; return NULL; }
static jmethod *own_sym(jclass *c, const char *name, const char *sig) { for (int i = 0; i < c->nm; i++) if (c->m[i].name == name && c->m[i].sig == sig) return &c->m[i]; return NULL; }
jmethod *method_find(jclass *c, const char *name, const char *sig) {
    for (jclass *k = c; k; k = k->super) { jmethod *m = method_own(k, name, sig); if (m) return m; }
    for (int i = 0; i < c->nifs; i++) { jmethod *m = method_own(c->ifs[i], name, sig); if (m) return m; } return NULL;
}
jfield *field_find(jclass *c, const char *name, const char *type) {
    for (jclass *k = c; k; k = k->super) { for (int i = 0; i < k->nf; i++) if (!strcmp(k->f[i].name, name) && (!type || !strcmp(k->f[i].type, type))) return &k->f[i]; }
    for (int q = 0; q < c->nifs; q++) for (int i = 0; i < c->ifs[q]->nf; i++) if (!strcmp(c->ifs[q]->f[i].name, name)) return &c->ifs[q]->f[i]; return NULL;
}
static void add_if(jclass *c, jclass *i, int *cap) { for (int k = 0; k < c->nifs; k++) if (c->ifs[k] == i) return; if (c->nifs == *cap) { *cap = *cap ? *cap * 2 : 8; c->ifs = krealloc(c->ifs, *cap * 4); } c->ifs[c->nifs++] = i; for (int k = 0; k < i->nifs; k++) add_if(c, i->ifs[k], cap); }
int sig_words(const char *s) { int n = 0; for (s++; *s != ')'; s++) { if (wide(*s)) n += 2; else { n++; while (*s == '[') s++; if (*s == 'L') s = strchr(s, ';'); } } return n; }

void link_vtable(jclass *c) {                                                             /* also used for proxies */
    jclass *s = c->super; int cap = (s ? s->nvt : 0) + c->nm + 8; c->vt = kmalloc(cap * 4); if (s) memcpy(c->vt, s->vt, s->nvt * 4); c->nvt = s ? s->nvt : 0;
    for (int i = 0; i < c->nm; i++) {
        jmethod *m = &c->m[i]; m->vidx = -1; if ((m->flags & (ACC_STATIC | ACC_PRIVATE | ACC_CTOR)) || m->name[0] == '<') continue;
        for (int k = 0; s && k < s->nvt; k++) if (s->vt[k]->name == m->name && s->vt[k]->sig == m->sig) { c->vt[k] = m; m->vidx = k; break; }
        if (m->vidx < 0) { m->vidx = c->nvt; c->vt[c->nvt++] = m; }
    }
    if (c->flags & ACC_INTERFACE) return;
    for (int q = 0; q < c->nifs; q++) for (int i = 0; i < c->ifs[q]->nm; i++) {           /* default methods, and abstract ones an abstract class leaves open */
        jmethod *m = &c->ifs[q]->m[i]; if (m->flags & (ACC_STATIC | ACC_PRIVATE)) continue;
        int k = 0; while (k < c->nvt && !(c->vt[k]->name == m->name && c->vt[k]->sig == m->sig)) k++;
        if (k < c->nvt) { if ((c->vt[k]->cls->flags & ACC_INTERFACE) && (m->insns ? (!c->vt[k]->insns || is_sub(m->cls, c->vt[k]->cls)) : false)) c->vt[k] = m; continue; }
        if (c->nvt == cap) { cap *= 2; c->vt = krealloc(c->vt, cap * 4); } c->vt[c->nvt++] = m;
    }
}
static void set_const(jthread *t, dex_t *d, const u8 **p, jfield *f, u32 *st) {           /* encoded_value into a static field */
    u8 h = *(*p)++; int ty = h & 31, n = (h >> 5) + 1; u64 v = 0; if (ty == 0x1E) return; if (ty == 0x1F) { st[f->slot] = h >> 5; return; }
    if (ty == 0x1C) { u32 k = uleb(p); while (k--) set_const(t, d, p, NULL, NULL); return; }
    for (int i = 0; i < n; i++) v |= (u64)*(*p)++ << (8 * i); if (!f) return;
    int sh = 64 - 8 * n;
    switch (ty) {
    case 0: case 2: case 4: st[f->slot] = (u32)((i64)(v << sh) >> sh); break; case 3: st[f->slot] = (u32)v; break; case 6: RJ(st + f->slot, (i64)(v << sh) >> sh); break;
    case 0x10: st[f->slot] = (u32)(v << (32 - 8 * n)); break; case 0x11: RJ(st + f->slot, (i64)(v << sh)); break;
    case 0x17: st[f->slot] = (u32)res_string(t, d, (u32)v); break; case 0x18: st[f->slot] = (u32)res_type(t, d, (u32)v); break; }
}
static jclass *define(jthread *t, dex_t *d, int def, const char *desc) {
    jvm *vm = t->vm; const u32 *cd = d->cdef + 8 * def; jclass *c = cls_alloc(vm, desc); c->dex = d; c->def = def; c->flags = cd[1]; t->depth++;
    if (cd[2] != 0xFFFFFFFF) { c->super = res_type(t, d, cd[2]); if (!c->super) { kfree(c); t->depth--; return NULL; } c->nslots = c->super->nslots; c->is_ref = c->super->is_ref; c->has_fin = c->super->has_fin; }
    int cap = 0; if (c->super) for (int i = 0; i < c->super->nifs; i++) add_if(c, c->super->ifs[i], &cap);
    if (cd[3]) { const u32 *l = (const u32 *)(d->d + cd[3]); const u16 *ti = (const u16 *)(l + 1); for (u32 i = 0; i < *l; i++) { jclass *k = res_type(t, d, ti[i]); if (!k) { kfree(c); t->depth--; return NULL; } add_if(c, k, &cap); } }
    jclass *again = ct_get(vm, desc); if (again) { kfree(c); t->depth--; return again; }    /* loaded while loading its parents */
    if (cd[6]) {
        const u8 *p = d->d + cd[6]; u32 ns = uleb(&p), ni = uleb(&p), nd = uleb(&p), nv = uleb(&p); c->nf = (int)(ns + ni); c->f = kzalloc(c->nf * sizeof(jfield) + 4); c->nm = (int)(nd + nv); c->m = kzalloc(c->nm * sizeof(jmethod) + 4); if (!c->f || !c->m) panic("apk: no memory for classes");
        c->refs = kmalloc((ni + (c->super ? c->super->nrefs : 0)) * 2 + 4); if (c->super) { memcpy(c->refs, c->super->refs, c->super->nrefs * 2); c->nrefs = c->super->nrefs; } c->srefs = kmalloc(ns * 2 + 4);
        for (u32 i = 0, id = 0; i < ns + ni; i++) {
            if (i == ns) id = 0; id += uleb(&p); jfield *f = &c->f[i]; const u16 *q = (const u16 *)(d->fid + 2 * id); f->cls = c; f->idx = id; f->type = dex_desc(vm, d, q[1]); f->name = dex_sym(vm, d, d->fid[2 * id + 1]); f->flags = uleb(&p); bool ref = f->type[0] == 'L' || f->type[0] == '['; u32 *n = i < ns ? &c->nst : &c->nslots;
            f->slot = *n; *n += wide(f->type[0]) ? 2 : 1; if (ref) { if (i < ns) c->srefs[c->nsrefs++] = (u16)f->slot; else c->refs[c->nrefs++] = (u16)f->slot; }
        }
        c->st = kzalloc(c->nst * 4 + 8);
        for (u32 i = 0, id = 0; i < nd + nv; i++) {
            if (i == nd) id = 0; id += uleb(&p); jmethod *m = &c->m[i]; const u16 *q = (const u16 *)(d->mid + 2 * id); m->cls = c; m->dex = d; m->idx = id; m->sig = dex_sig(vm, d, q[1]); m->name = dex_sym(vm, d, d->mid[2 * id + 1]); m->flags = uleb(&p); u32 co = uleb(&p);
            if (co) { const u16 *h = (const u16 *)(d->d + co); m->nregs = h[0]; m->nins = h[1]; m->nouts = h[2]; m->ntries = h[3]; m->ninsns = *(const u32 *)(h + 6); m->insns = h + 8; m->code = d->d + co; }
            else { m->nins = (u16)(sig_words(m->sig) + !(m->flags & ACC_STATIC)); m->nregs = m->nins; }
            if (!strcmp(m->name, "finalize") && !strcmp(m->sig, "()V") && c->super) c->has_fin = m->code && m->ninsns > 1;
        }
    } else if (c->super) { c->refs = kmalloc(c->super->nrefs * 2 + 4); memcpy(c->refs, c->super->refs, c->super->nrefs * 2); c->nrefs = c->super->nrefs; }
    link_vtable(c); c->loader = d->app ? (jobj *)1 : NULL; ct_put(vm, c); if (!strcmp(desc, "Ljava/lang/ref/Reference;")) c->is_ref = 1; t->depth--;
    if (cd[7] && c->st) { const u8 *p = d->d + cd[7]; u32 n = uleb(&p); for (u32 i = 0; i < n && !t->exc; i++) set_const(t, d, &p, &c->f[i], c->st); }
    return c;
}
jclass *array_of(jthread *t, jclass *e) {
    if (e->arr) return e->arr;
    jvm *vm = t->vm; char b[300]; snprintf(b, sizeof b, "[%s", e->desc); jclass *c = cls_alloc(vm, sym(vm, b, -1)); c->super = vm->c_Object; c->elem = e; c->flags = (e->flags & 7) | ACC_FINAL | ACC_ABSTRACT; c->state = CS_READY; c->loader = e->loader;
    c->shift = e->prim ? (e->prim == 'Z' || e->prim == 'B' ? 0 : e->prim == 'C' || e->prim == 'S' ? 1 : wide(e->prim) ? 3 : 2) : 2; c->vt = vm->c_Object->vt; c->nvt = vm->c_Object->nvt; c->refs = kmalloc(4);
    e->arr = c; ct_put(vm, c); int cap = 0; jclass *a = cls(t, "java/lang/Cloneable"), *s = cls(t, "java/io/Serializable"); if (a) add_if(c, a, &cap); if (s) add_if(c, s, &cap); return c;
}
jclass *class_get(jthread *t, const char *desc) {
    jvm *vm = t->vm; desc = sym(vm, desc, -1); jclass *c = ct_get(vm, desc); if (c) return c;
    if (desc[0] == '[') { jclass *e = class_get(t, desc + 1); return e ? array_of(t, e) : NULL; }
    if (desc[0] != 'L') { static const char k[] = "ZBCSIJFDV"; const char *p = strchr(k, desc[0]); return p && *p && !desc[1] ? vm->prims[p - k] : NULL; }
    if (t->depth > 200) { jthrow(t, "java/lang/ClassCircularityError", "%s", desc); return NULL; }
    for (int i = 0; i < vm->ndex; i++) { int k = dex_find(vm->dex[i], desc); if (k >= 0) return define(t, vm->dex[i], k, desc); }
    if (!strcmp(desc, "Ljava/lang/NoClassDefFoundError;")) panic("apk: framework is incomplete");
    char b[200]; strlcpy(b, desc + 1, sizeof b); if (b[0]) b[strlen(b) - 1] = 0; jthrow(t, "java/lang/NoClassDefFoundError", "%s", b); return NULL;
}
jclass *cls(jthread *t, const char *name) { char b[260]; snprintf(b, sizeof b, "L%s;", name); return class_get(t, b); }
bool is_sub(jclass *c, jclass *of) {
    if (c == of || !of->super) { if (c == of || !(of->flags & ACC_INTERFACE)) return !of->prim || c == of; }
    if (of->flags & ACC_INTERFACE && !of->elem) { for (int i = 0; i < c->nifs; i++) if (c->ifs[i] == of) return true; return false; }
    if (of->elem) { return c->elem && (c->elem->prim || of->elem->prim ? c->elem == of->elem : is_sub(c->elem, of->elem)); }
    for (; c; c = c->super) if (c == of) return true; return false;
}
bool class_ready(jthread *t, jclass *c) {
    if (c->state == CS_READY) return true;
    if (c->state == CS_ERROR) { jthrow(t, "java/lang/NoClassDefFoundError", "%s failed to start", c->desc); return false; }
    while (c->state == CS_INITING) { if (c->initer == t) return true; gil_unlock(t); sleep_ms(1); gil_lock(t); if (*t->vm->stop) return false; }
    if (c->state == CS_READY) return true;
    c->state = CS_INITING; c->initer = t; if (c->super && !class_ready(t, c->super)) { c->state = CS_ERROR; return false; }
    jmethod *m = method_own(c, "<clinit>", "()V"); if (m && !jcall(t, m, NULL, 0, NULL)) {
        c->state = CS_ERROR; char b[300]; exc_text(t, t->exc, b, sizeof b); kprintf("apk: <clinit> of %s failed: %s\n", c->desc, b); jobj *e = t->exc; t->exc = NULL; jclass *er = cls(t, "java/lang/Error");
        if (er && is_sub(e->cls, er)) t->exc = e; else { t->exc = NULL; jobj *x = jnew(t, "java/lang/ExceptionInInitializerError", "(Ljava/lang/Throwable;)V", e); if (x) t->exc = x; } return false;
    }
    c->state = CS_READY; c->initer = NULL; return true;
}

/* ---- resolution with per-file caches ---- */
jclass *res_type(jthread *t, dex_t *d, u32 i) { jclass *c = d->cls[i]; if (!c) { c = class_get(t, dex_desc(t->vm, d, i)); d->cls[i] = c; } return c; }
jobj *res_string(jthread *t, dex_t *d, u32 i) { jobj *s = d->str[i]; if (!s) { s = str_new8(t, dex_str(d, i)); if (s) s = str_intern(t, s); d->str[i] = s; } return s; }
jmethod *res_method(jthread *t, dex_t *d, u32 i) {
    if (d->meth[i]) return d->meth[i];
    const u16 *q = (const u16 *)(d->mid + 2 * i); jclass *c = res_type(t, d, q[0]); if (!c) return NULL;
    const char *n = dex_sym(t->vm, d, d->mid[2 * i + 1]), *s = dex_sig(t->vm, d, q[1]); jmethod *m = NULL; for (jclass *k = c; k && !m; k = k->super) m = own_sym(k, n, s);
    for (int j = 0; j < c->nifs && !m; j++) m = own_sym(c->ifs[j], n, s);
    if (!m) { jthrow(t, "java/lang/NoSuchMethodError", "%s->%s%s", c->desc, n, s); return NULL; }
    return d->meth[i] = m;
}
jfield *res_field(jthread *t, dex_t *d, u32 i, bool st) {
    if (d->fld[i]) return d->fld[i];
    const u16 *q = (const u16 *)(d->fid + 2 * i); jclass *c = res_type(t, d, q[0]); if (!c) return NULL;
    const char *n = dex_sym(t->vm, d, d->fid[2 * i + 1]), *ty = dex_desc(t->vm, d, q[1]); jfield *f = NULL;
    for (jclass *k = c; k && !f; k = k->super) { for (int j = 0; j < k->nf && !f; j++) if (k->f[j].name == n && k->f[j].type == ty) f = &k->f[j]; for (int x = 0; x < k->nifs && !f; x++) for (int j = 0; j < k->ifs[x]->nf; j++) if (k->ifs[x]->f[j].name == n) { f = &k->ifs[x]->f[j]; break; } }
    if (!f || !!(f->flags & ACC_STATIC) != st) { jthrow(t, "java/lang/NoSuchFieldError", "%s->%s", c->desc, n); return NULL; }
    if (st && !class_ready(t, f->cls)) return NULL;
    if (!st || f->cls->state == CS_READY) d->fld[i] = f; return f;                        /* cached statics never need an init check again */
}
jmethod *iface_method(jclass *c, jmethod *m) {
    u32 h = ((u32)m >> 5) & 31; if (c->imt[h].key == m) return c->imt[h].val;
    jmethod *r = NULL; for (int i = c->nvt - 1; i >= 0; i--) if (c->vt[i]->name == m->name && c->vt[i]->sig == m->sig) { r = c->vt[i]; break; }
    if (r) { c->imt[h].key = m; c->imt[h].val = r; } return r;
}

/* ---- debug info and annotations ---- */
int line_of(jmethod *m, const u16 *pc) {
    if (!m->code) return -2; u32 off = *(const u32 *)(m->code + 8); if (!off) return -1;
    const u8 *p = m->dex->d + off; u32 line = uleb(&p), at = 0, best = line, tgt = (u32)(pc - m->insns); u32 n = uleb(&p); while (n--) uleb(&p);
    for (;;) { u8 o = *p++; if (o == 0) break; if (o == 1) at += uleb(&p); else if (o == 2) line += (u32)sleb(&p); else if (o == 3 || o == 4) { uleb(&p); uleb(&p); uleb(&p); if (o == 4) uleb(&p); } else if (o == 5 || o == 6) uleb(&p); else if (o == 9) uleb(&p); else if (o >= 10) { o -= 10; at += o / 15; line += (u32)(o % 15 - 4); if (at > tgt) break; best = line; } }
    return (int)best;
}
const char *source_of(jclass *c) { if (!c->dex) return NULL; u32 s = c->dex->cdef[8 * c->def + 4]; return s == 0xFFFFFFFF ? NULL : dex_str(c->dex, s); }
const u8 *dex_annot(dex_t *d, int def, int kind, u32 idx, const char *type) {
    u32 o = d->cdef[8 * def + 5]; if (!o) return NULL; const u32 *dir = (const u32 *)(d->d + o); u32 set = 0;
    if (kind == 0) set = dir[0]; else { const u32 *e = dir + 4; u32 n[3] = { dir[1], dir[2], dir[3] }; for (int k = 1; k <= 3; k++) { for (u32 i = 0; i < n[k - 1]; i++, e += 2) if (k == kind && e[0] == idx) set = e[1]; } }
    if (!set) return NULL; if (kind == 3) return d->d + set;
    const u32 *s = (const u32 *)(d->d + set); if (!type) return (const u8 *)s;             /* whole annotation_set */
    for (u32 i = 0; i < s[0]; i++) { const u8 *p = d->d + s[1 + i] + 1, *q = p; if (!strcmp(dex_str(d, d->tid[uleb(&q)]), type)) return p; } return NULL;
}
u32 get_i(jobj *o, const char *n, const char *ty) { jfield *f = field_find(o->cls, n, ty); return f ? o->f[f->slot] : 0; }
void set_i(jobj *o, const char *n, const char *ty, u32 v) { jfield *f = field_find(o->cls, n, ty); if (f) o->f[f->slot] = v; else kprintf("apk: no field %s in %s\n", n, o->cls->desc); }
