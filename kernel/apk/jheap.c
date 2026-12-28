/* Object memory for APK apps: size-class blocks, a conservative-stack mark and sweep collector,
 * strings, monitors, and the lock that lets one Java thread run at a time. */
#include "vm.h"

typedef struct blk { struct blk *next; u32 osize, count, nfree; u8 *base; int head; u8 st[]; } blk_t;      /* st: 0 free, 1 used, 2 reached */
typedef struct big { struct big *next; u32 size; u8 mark; u8 pad[7]; } big_t;             /* 16-byte header before large objects */
#define BLK 65536u

/* ---- allocation ---- */
static u8 *chunk_block(jvm *vm) {
    static const u32 N = 16;
    if (!vm->nchunk || !vm->part[0]) {                                                    /* part[0] holds the list of never-used blocks */
        u8 *c = kmalloc((N + 1) * BLK); if (!c) return NULL;
        vm->chunks = krealloc(vm->chunks, (vm->nchunk + 1) * 4); vm->chunks[vm->nchunk++] = c; u8 *a = (u8 *)ALIGN_UP((u32)c, BLK);
        for (u32 i = 0; i < N; i++) { blk_t *b = (blk_t *)(a + i * BLK); b->next = vm->part[0]; vm->part[0] = b; }
    }
    blk_t *b = vm->part[0]; vm->part[0] = b->next; return (u8 *)b;
}
static void *small_alloc(jvm *vm, u32 cl) {
    blk_t *b = vm->part[cl]; while (b && !b->nfree) { vm->part[cl] = b->next; b->next = NULL; b = vm->part[cl]; }
    if (!b) {
        b = (blk_t *)chunk_block(vm); if (!b) return NULL;
        u32 sz = cl * 16, n = (BLK - sizeof(blk_t) - 16) / (sz + 1); b->osize = sz; b->count = b->nfree = n; b->base = (u8 *)ALIGN_UP((u32)b->st + n, 16u); while (b->base + n * sz > (u8 *)b + BLK) { n--; b->count = b->nfree = n; }
        memset(b->st, 0, n); for (u32 i = 0; i < n; i++) *(int *)(b->base + i * sz) = i + 1 < n ? (int)i + 1 : -1; b->head = 0; b->next = NULL; vm->part[cl] = b; vm->blkmap[(u32)b >> 16] = b;
    }
    u8 *p = b->base + (u32)b->head * b->osize; b->st[b->head] = 1; b->head = *(int *)p; b->nfree--; return p;
}
static void big_index(jvm *vm) {
    u32 n = 256; while (n < vm->nbig * 3) n *= 2;
    if (n != vm->bigcap) { kfree(vm->bigh); vm->bigh = kmalloc(n * 4); vm->bigcap = n; } memset(vm->bigh, 0, vm->bigcap * 4);
    for (big_t *b = vm->bigs; b; b = b->next) { u32 h = ((u32)b >> 4) * 2654435761u & (vm->bigcap - 1); while (vm->bigh[h]) h = (h + 1) & (vm->bigcap - 1); vm->bigh[h] = b; }
}
static void *raw_alloc(jvm *vm, u32 n) {
    n = MAX(ALIGN_UP(n, 16u), 16u);
    if (n <= 1024) { void *p = small_alloc(vm, n / 16); if (p) { memset(p, 0, n); vm->used += n; } return p; }
    big_t *b = kmalloc(n + 16); if (!b) return NULL;
    memset(b, 0, n + 16); b->size = n; b->next = vm->bigs; vm->bigs = b; vm->nbig++; vm->used += n;
    if (vm->nbig * 2 >= vm->bigcap) big_index(vm); else { u32 h = ((u32)b >> 4) * 2654435761u & (vm->bigcap - 1); while (vm->bigh[h]) h = (h + 1) & (vm->bigcap - 1); vm->bigh[h] = b; } return b + 1;
}
/* mark byte of an object, or NULL when p is not the start of a live object */
static inline u8 *state(jvm *vm, u32 p) {
    if ((p & 15) || p < 0x100000) return NULL;
    blk_t *b = vm->blkmap[p >> 16]; if (b) { u32 o = p - (u32)b->base; if (p < (u32)b->base) return NULL; u32 i = o / b->osize; return i < b->count && i * b->osize == o && b->st[i] ? &b->st[i] : NULL; }
    if (!vm->bigcap) return NULL;
    big_t *g = (big_t *)p - 1; for (u32 h = ((u32)g >> 4) * 2654435761u & (vm->bigcap - 1); vm->bigh[h]; h = (h + 1) & (vm->bigcap - 1)) if (vm->bigh[h] == g) return &g->mark; return NULL;
}
static void push(jvm *vm, jobj *o) { if (vm->nms == vm->capms) { vm->capms = MAX(4096, vm->capms * 2); vm->ms = krealloc(vm->ms, vm->capms * 4); if (!vm->ms) panic("apk: collector out of memory"); } vm->ms[vm->nms++] = o; }
static inline void mark(jvm *vm, u32 p) { u8 *s = state(vm, p); if (s && *s < 2) { *s = 2; push(vm, (jobj *)p); } }
static void add(jobj ***l, int *n, int *cap, jobj *o) { if (*n == *cap) { *cap = MAX(64, *cap * 2); *l = krealloc(*l, *cap * 4); } (*l)[(*n)++] = o; }
static void trace(jvm *vm) {
    while (vm->nms) {
        jobj *o = vm->ms[--vm->nms]; jclass *c = o->cls; if (!c) continue;
        if (c->elem) { if (!c->elem->prim) { jarr *a = (jarr *)o; for (u32 i = 0; i < a->len; i++) if (a->u[i]) mark(vm, a->u[i]); } continue; }
        for (int i = 0; i < c->nrefs; i++) { u32 s = c->refs[i]; if (c->is_ref && (int)s == vm->ref_slot) { if (o->f[s]) add(&vm->weak, &vm->nweak, &vm->capweak, o); continue; } if (o->f[s]) mark(vm, o->f[s]); }
    }
}
static void clear_weak(jvm *vm) { for (int i = 0; i < vm->nweak; i++) { jobj *r = vm->weak[i]; u8 *s = state(vm, r->f[vm->ref_slot]); if (s && *s < 2) { r->f[vm->ref_slot] = 0; if (vm->refq_slot >= 0 && r->f[vm->refq_slot]) add(&vm->refq, &vm->nrefq, &vm->caprefq, r); } } vm->nweak = 0; }
static void scan(jvm *vm, const void *lo, const void *hi) { for (const u32 *p = (const u32 *)ALIGN_UP((u32)lo, 4u); p < (const u32 *)hi; p++) mark(vm, *p); }
static u32 sweep_all(jvm *vm) {
    u32 freed = 0; for (int i = 1; i < 80; i++) vm->part[i] = NULL;
    for (u32 k = 0; k < 65536; k++) {
        blk_t *b = vm->blkmap[k]; if (!b) continue; u32 live = 0;
        for (u32 i = 0; i < b->count; i++) { if (b->st[i] == 2) { b->st[i] = 1; live++; } else if (b->st[i] == 1) { u8 *p = b->base + i * b->osize; jmon *m = ((jobj *)p)->mon; if (m) kfree(m); b->st[i] = 0; *(int *)p = b->head; b->head = (int)i; b->nfree++; freed += b->osize; } }
        if (!live) { vm->blkmap[k] = NULL; b->next = vm->part[0]; vm->part[0] = b; } else if (b->nfree) { b->next = vm->part[b->osize / 16]; vm->part[b->osize / 16] = b; }
    }
    for (big_t **p = &vm->bigs; *p;) { big_t *b = *p; if (b->mark == 2) { b->mark = 0; p = &b->next; } else { *p = b->next; jmon *m = ((jobj *)(b + 1))->mon; if (m) kfree(m); vm->nbig--; freed += b->size; kfree(b); } }
    big_index(vm); return freed;
}
static void __attribute__((noinline)) collect(jthread *t) {
    jvm *vm = t->vm; u32 t0 = now_ms(), was = vm->used; void *sp = __builtin_frame_address(0); vm->nweak = 0; for (big_t *b = vm->bigs; b; b = b->next) b->mark = 1;
    for (jthread *k = vm->threads; k; k = k->next) {
        mark(vm, (u32)k->obj); mark(vm, (u32)k->exc); mark(vm, (u32)k->caught); mark(vm, k->ret[0]); mark(vm, (u32)k->wait_obj);
        if (k->fp) { u32 *top = k->fp->v + MAX(k->fp->m->nregs, k->fp->m->nins) + 48; scan(vm, k->stk, MIN(top, k->stk_end)); }
        scan(vm, k == t ? sp : k->c_sp, k->c_hi);
    }
    for (jclass *c = vm->all; c; c = c->next) { for (int i = 0; i < c->nsrefs; i++) mark(vm, c->st[c->srefs[i]]); for (int i = 0; i < 6; i++) mark(vm, c->jf[i]); for (int i = 0; i < c->nm; i++) if (c->m[i].refl) mark(vm, (u32)c->m[i].refl); }
    for (u32 i = 0; i < vm->capistr; i++) if (vm->istr[i]) mark(vm, (u32)vm->istr[i]);
    for (int i = 0; i < vm->npins; i++) mark(vm, (u32)vm->pins[i]);
    for (int i = 0; i < vm->nfinq; i++) mark(vm, (u32)vm->finq[i]);
    for (int i = 0; i < vm->nrefq; i++) mark(vm, (u32)vm->refq[i]);
    trace(vm); clear_weak(vm);
    int keep = 0; for (int i = 0; i < vm->nfin; i++) { jobj *o = vm->fin[i]; u8 *s = state(vm, (u32)o); if (s && *s == 2) vm->fin[keep++] = o; else if (s) { add(&vm->finq, &vm->nfinq, &vm->capfinq, o); } } vm->nfin = keep;
    for (int i = 0; i < vm->nfinq; i++) mark(vm, (u32)vm->finq[i]); trace(vm); clear_weak(vm);    /* objects with finalize() live until it has run */
    vm->used -= sweep_all(vm); vm->gc_at = MIN(vm->limit, MAX(vm->used * 2, vm->used + (6u << 20))); vm->gcs++;
    if (now_ms() - t0 > 60) kprintf("apk: collection %u: %u KB -> %u KB in %u ms\n", vm->gcs, was >> 10, vm->used >> 10, now_ms() - t0);
    if (vm->nfinq || vm->nrefq) wake(&vm->finq);
}
void __attribute__((noinline)) gc_run(jthread *t) { __asm__ volatile("" ::: "ebx", "esi", "edi", "memory"); collect(t); }      /* spills registers to the stack first */
static void *galloc(jthread *t, u32 n) {
    jvm *vm = t->vm; if (vm->used + n > vm->gc_at) gc_run(t);
    void *p = vm->used + n > vm->limit ? NULL : raw_alloc(vm, n); if (!p) { gc_run(t); p = vm->used + n > vm->limit ? NULL : raw_alloc(vm, n); }
    if (!p) { static bool in; if (in) { strlcpy(vm->fatal, "out of memory", sizeof vm->fatal); vm->dying = true; return NULL; } in = true; u32 l = vm->limit; vm->limit += 1 << 20; jthrow(t, "java/lang/OutOfMemoryError", "Failed to allocate %u bytes", n); vm->limit = l; in = false; }
    return p;
}
jobj *obj_new(jthread *t, jclass *c) { jobj *o = galloc(t, 8 + c->nslots * 4); if (!o) return NULL; o->cls = c; if (c->has_fin) add(&t->vm->fin, &t->vm->nfin, &t->vm->capfin, o); return o; }
jarr *arr_new(jthread *t, jclass *ac, u32 n) { if (n > 0x10000000u) { jthrow(t, "java/lang/OutOfMemoryError", "array of %u elements", n); return NULL; } jarr *a = galloc(t, 16 + (n << ac->shift)); if (!a) return NULL; a->cls = ac; a->len = n; return a; }
jarr *arr_prim(jthread *t, char k, u32 n) { char d[2] = { k, 0 }; jclass *e = class_get(t, d); return arr_new(t, array_of(t, e), n); }
void pin(jvm *vm, jobj *o) { if (o) add(&vm->pins, &vm->npins, &vm->cappins, o); }
void unpin(jvm *vm, jobj *o) { for (int i = vm->npins - 1; i >= 0 && o; i--) if (vm->pins[i] == o) { vm->pins[i] = vm->pins[--vm->npins]; return; } }

/* ---- strings ---- */
jobj *str_new16(jthread *t, const u16 *s, u32 n) { jarr *a = arr_new(t, t->vm->c_chars, n); if (!a) return NULL; if (s) memcpy(a->c, s, n * 2); volatile u32 keep = (u32)a; jobj *o = obj_new(t, t->vm->c_String); if (!o) return NULL; o->f[2] = keep; o->f[0] = n; return o; }
jobj *str_newn(jthread *t, const char *s, int len) {
    const char *p = s, *e = s + len; u32 n = 0; while (p < e) { int c = (u8)*p; if (c < 0x80) { p++; n++; } else { c = utf8_next(&p, e); n += c > 0xFFFF ? 2 : 1; } }
    jobj *o = str_new16(t, NULL, n); if (!o) return NULL; u16 *d = ((jarr *)o->f[2])->c; p = s; while (p < e) { int c = (u8)*p; if (c < 0x80) { p++; *d++ = (u16)c; } else { c = utf8_next(&p, e); if (c > 0xFFFF) { c -= 0x10000; *d++ = (u16)(0xD800 | c >> 10); *d++ = (u16)(0xDC00 | (c & 1023)); } else *d++ = (u16)c; } } return o;
}
/* class-file strings store U+0000 as C0 80 and surrogates one by one; decode those here */
jobj *str_new8(jthread *t, const char *s) {
    u32 n = 0; for (const u8 *p = (const u8 *)s; *p; n++) p += *p < 0x80 ? 1 : *p < 0xE0 ? 2 : *p < 0xF0 ? 3 : 4; jobj *o = str_new16(t, NULL, n); if (!o) return NULL; u16 *d = ((jarr *)o->f[2])->c;
    for (const u8 *p = (const u8 *)s; *p;) { if (*p < 0x80) *d++ = *p++; else if (*p < 0xE0) { *d++ = (u16)((p[0] & 31) << 6 | (p[1] & 63)); p += 2; } else if (*p < 0xF0) { *d++ = (u16)((p[0] & 15) << 12 | (p[1] & 63) << 6 | (p[2] & 63)); p += 3; } else { *d++ = '?'; p += 4; } } return o;
}
int str_utf8(jobj *s, char *b, int cap) {
    int n = 0; if (!s) return (int)strlcpy(b, "null", cap); const u16 *c = str_ch(s); u32 l = str_len(s);
    for (u32 i = 0; i < l && n < cap - 5; i++) { u32 x = c[i]; if (x >= 0xD800 && x < 0xDC00 && i + 1 < l && c[i + 1] >= 0xDC00 && c[i + 1] < 0xE000) { x = 0x10000 + ((x & 1023) << 10) + (c[i + 1] & 1023); i++; } n += utf8_put(b + n, x); } b[n] = 0; return n;
}
char *str_dup8(jobj *s) { u32 n = s ? str_len(s) * 3 + 8 : 8; char *b = kmalloc(n); if (b) str_utf8(s, b, (int)n); return b; }
jobj *str_intern(jthread *t, jobj *s) {
    jvm *vm = t->vm; const u16 *c = str_ch(s); u32 n = str_len(s), h = 0; for (u32 i = 0; i < n; i++) h = h * 31 + c[i];
    if (vm->nistr * 2 >= vm->capistr) { u32 oc = vm->capistr, nc = oc ? oc * 2 : 8192; jobj **o = vm->istr, **q = kzalloc(nc * 4); for (u32 i = 0; i < oc; i++) if (o[i]) { u32 k = 0; const u16 *z = str_ch(o[i]); for (u32 j = 0; j < str_len(o[i]); j++) k = k * 31 + z[j]; k &= nc - 1; while (q[k]) k = (k + 1) & (nc - 1); q[k] = o[i]; } kfree(o); vm->istr = q; vm->capistr = nc; }
    for (h &= vm->capistr - 1; vm->istr[h]; h = (h + 1) & (vm->capistr - 1)) if (str_len(vm->istr[h]) == n && !memcmp(str_ch(vm->istr[h]), c, n * 2)) return vm->istr[h];
    vm->istr[h] = s; vm->nistr++; return s;
}

/* ---- one Java thread runs at a time ---- */
jthread *jself(void) { return thread_cur() ? thread_cur()->user : NULL; }
void gil_lock(jthread *t) { t->vm->want++; mutex_lock(&t->vm->gil); t->vm->want--; t->in_vm = true; }
void __attribute__((noinline)) gil_unlock(jthread *t) { __asm__ volatile("" ::: "ebx", "esi", "edi", "memory"); t->c_sp = __builtin_frame_address(0); t->c_sp = (u8 *)t->c_sp - 64; t->in_vm = false; mutex_unlock(&t->vm->gil); }
void safepoint(jthread *t) { t->budget = 20000; if (*t->vm->stop) return; if (t->vm->want > 0) { gil_unlock(t); yield(); gil_lock(t); } }

/* ---- monitors ---- */
static jmon *mon_of(jvm *vm, jobj *o) { if (!o->mon) { o->mon = kzalloc(sizeof(jmon)); if (!o->mon) panic("apk: no memory for a lock"); } return o->mon; }
static void drop(jobj *o) { jmon *m = o->mon; if (m && !m->owner && !m->waiting && !m->blocked) { o->mon = NULL; kfree(m); } }
bool mon_enter(jthread *t, jobj *o) {
    jmon *m = mon_of(t->vm, o); if (m->owner == t) { m->count++; return true; }
    if (m->owner) { m->blocked++; t->wait_obj = o; while (m->owner) { u32 f = irq_save(); gil_unlock(t); wait_on(m, 50); irq_restore(f); gil_lock(t); if (*t->vm->stop) { m->blocked--; return false; } } m->blocked--; t->wait_obj = NULL; }
    m->owner = t; m->count = 1; return true;
}
bool mon_exit(jthread *t, jobj *o) {
    jmon *m = o->mon; if (!m || m->owner != t) { jthrow(t, "java/lang/IllegalMonitorStateException", "object not locked by thread"); return false; }
    if (--m->count == 0) { m->owner = NULL; if (m->blocked) wake(m); drop(o); } return true;
}
void mon_wait(jthread *t, jobj *o, u32 ms) {
    jmon *m = o->mon; if (!m || m->owner != t) { jthrow(t, "java/lang/IllegalMonitorStateException", "object not locked by thread before wait()"); return; }
    if (t->interrupted) { t->interrupted = false; jthrow(t, "java/lang/InterruptedException", "interrupted"); return; }
    int c = m->count; m->count = 0; m->owner = NULL; m->waiting++; if (m->blocked) wake(m); t->wait_obj = o;
    u32 f = irq_save(); gil_unlock(t); wait_on(&m->waiting, ms); irq_restore(f); gil_lock(t);
    m->waiting--; while (m->owner && !*t->vm->stop) { m->blocked++; f = irq_save(); gil_unlock(t); wait_on(m, 50); irq_restore(f); gil_lock(t); m->blocked--; }
    m->owner = t; m->count = c; t->wait_obj = NULL; if (t->interrupted) { t->interrupted = false; jthrow(t, "java/lang/InterruptedException", "interrupted"); }
}
void mon_notify(jthread *t, jobj *o) { jmon *m = o->mon; if (!m || m->owner != t) { jthrow(t, "java/lang/IllegalMonitorStateException", "object not locked by thread before notify()"); return; } wake(&m->waiting); }

/* ---- threads and lifetime ---- */
jthread *thread_attach(jvm *vm, const char *name, u32 words) {
    jthread *t = kzalloc(sizeof *t); if (!t) return NULL; t->stk = kmalloc(words * 4); if (!t->stk) { kfree(t); return NULL; }
    t->vm = vm; t->stk_end = t->stk + words; t->budget = 20000; t->id = ++vm->nthread; vm->nlive++; strlcpy(t->tname, name, sizeof t->tname); t->kt = thread_cur(); if (t->kt) t->kt->user = t; t->c_hi = t->kt && t->kt->stack ? t->kt->stack + t->kt->stack_size : (u8 *)__builtin_frame_address(0) + 256; t->c_sp = t->c_hi;
    gil_lock(t); t->next = vm->threads; vm->threads = t; return t;
}
void thread_detach(jthread *t) { t->vm->nlive--; jvm *vm = t->vm; for (jthread **p = &vm->threads; *p; p = &(*p)->next) if (*p == t) { *p = t->next; break; } gil_unlock(t); wake(&vm->threads); kfree(t->stk); kfree(t); }
void heap_free_all(jvm *vm) {
    for (u32 k = 0; k < 65536; k++) { blk_t *b = vm->blkmap[k]; for (u32 i = 0; b && i < b->count; i++) if (b->st[i]) kfree(((jobj *)(b->base + i * b->osize))->mon); }
    while (vm->bigs) { big_t *b = vm->bigs; vm->bigs = b->next; kfree(((jobj *)(b + 1))->mon); kfree(b); }
    for (int i = 0; i < vm->nchunk; i++) kfree(vm->chunks[i]);
    kfree(vm->chunks); kfree(vm->bigh); kfree(vm->ms); kfree(vm->fin); kfree(vm->finq); kfree(vm->refq); kfree(vm->istr); kfree(vm->pins); kfree(vm->weak);
}
