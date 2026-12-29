/* Dalvik bytecode interpreter: every instruction Android compilers emit, plus calls and exceptions. */
#include "vm.h"

#define DEAD(t) ((t)->vm->dying || *(t)->vm->stop)

static bool to_i32(double v, u32 *r) { if (v != v) *r = 0; else if (v >= 2147483647.0) *r = 0x7FFFFFFF; else if (v <= -2147483648.0) *r = 0x80000000u; else *r = (u32)(i32)v; return true; }
static i64 to_i64(double v) { return v != v ? 0 : v >= 9223372036854775807.0 ? INT64_MAX : v <= -9223372036854775808.0 ? INT64_MIN : (i64)v; }

/* handler address for the pending exception, or NULL */
static const u16 *find_handler(jthread *t, frame_t *f) {
    jmethod *m = f->m; if (!m->ntries || DEAD(t)) return NULL;
    const u8 *tr = (const u8 *)(m->insns + ((m->ninsns + 1) & ~1u)), *hl = tr + 8 * m->ntries; u32 at = (u32)(f->pc - m->insns);
    for (int i = 0; i < m->ntries; i++) {
        const u32 st = *(const u32 *)(tr + 8 * i); const u16 n = *(const u16 *)(tr + 8 * i + 4), ho = *(const u16 *)(tr + 8 * i + 6); if (at < st || at >= st + n) continue;
        const u8 *p = hl + ho; i32 k = sleb(&p); jobj *e = t->exc;
        for (int q = 0; q < (k < 0 ? -k : k); q++) { u32 ty = uleb(&p), ad = uleb(&p); t->exc = NULL; jclass *c = res_type(t, m->dex, ty); t->exc = e; if (c && is_sub(e->cls, c)) return m->insns + ad; }
        if (k <= 0) return m->insns + uleb(&p);
        return NULL;
    }
    return NULL;
}
static void npe(jthread *t, const char *what, const char *a, const char *b) { jthrow(t, "java/lang/NullPointerException", "Attempt to %s '%s%s%s' on a null object reference", what, a, b ? "." : "", b ? b : ""); }
static void oob(jthread *t, u32 i, u32 n) { jthrow(t, "java/lang/ArrayIndexOutOfBoundsException", "length=%u; index=%d", n, (int)i); }

static bool run(jthread *t, frame_t *entry) {
    static const void *const L[256] = {
#define X(n) [0x##n] = &&op_##n
        [0 ... 255] = &&op_bad, X(00), X(01), X(02), X(03), X(04), X(05), X(06), X(07), X(08), X(09), X(0a), X(0b), X(0c), X(0d), X(0e), X(0f), X(10), X(11), X(12), X(13), X(14), X(15), X(16), X(17), X(18), X(19), X(1a), X(1b), X(1c), X(1d), X(1e), X(1f), X(20), X(21), X(22), X(23), X(24), X(25), X(26), X(27), X(28), X(29), X(2a), X(2b), X(2c), X(2d), X(2e), X(2f), X(30), X(31), X(32), X(33), X(34), X(35), X(36), X(37), X(38), X(39), X(3a), X(3b), X(3c), X(3d),
        X(44), X(45), X(46), X(47), X(48), X(49), X(4a), X(4b), X(4c), X(4d), X(4e), X(4f), X(50), X(51), X(52), X(53), X(54), X(55), X(56), X(57), X(58), X(59), X(5a), X(5b), X(5c), X(5d), X(5e), X(5f), X(60), X(61), X(62), X(63), X(64), X(65), X(66), X(67), X(68), X(69), X(6a), X(6b), X(6c), X(6d), X(6e), X(6f), X(70), X(71), X(72), X(74), X(75), X(76), X(77), X(78), X(7b), X(7c), X(7d), X(7e), X(7f), X(80), X(81), X(82), X(83), X(84), X(85), X(86), X(87), X(88), X(89), X(8a), X(8b), X(8c), X(8d), X(8e), X(8f),
        X(90), X(91), X(92), X(93), X(94), X(95), X(96), X(97), X(98), X(99), X(9a), X(9b), X(9c), X(9d), X(9e), X(9f), X(a0), X(a1), X(a2), X(a3), X(a4), X(a5), X(a6), X(a7), X(a8), X(a9), X(aa), X(ab), X(ac), X(ad), X(ae), X(af), X(b0), X(b1), X(b2), X(b3), X(b4), X(b5), X(b6), X(b7), X(b8), X(b9), X(ba), X(bb), X(bc), X(bd), X(be), X(bf), X(c0), X(c1), X(c2), X(c3), X(c4), X(c5), X(c6), X(c7), X(c8), X(c9), X(ca), X(cb), X(cc), X(cd), X(ce), X(cf),
        X(d0), X(d1), X(d2), X(d3), X(d4), X(d5), X(d6), X(d7), X(d8), X(d9), X(da), X(db), X(dc), X(dd), X(de), X(df), X(e0), X(e1), X(e2)
#undef X
    };
    frame_t *fp = entry; const u16 *pc = fp->pc; u32 *v = fp->v; u16 in; dex_t *d = fp->m->dex; u32 *const ret = t->ret;
    jmethod *m; const u16 *npc; bool range;
#define GO        goto *L[(in = *pc) & 255]
#define NEXT(n)   do { pc += (n); GO; } while (0)
#define AA        (in >> 8)
#define A4        (in >> 8 & 15)
#define B4        (in >> 12)
#define BB        (pc[1] & 255)
#define CC        (pc[1] >> 8)
#define VJ(n)     (*(i64 *)(v + (n)))
#define VD(n)     (*(double *)(v + (n)))
#define VF(n)     (*(float *)(v + (n)))
#define THROW     do { fp->pc = pc; goto exc; } while (0)
#define SAVE      (fp->pc = pc)
#define JUMP(o)   do { i32 o_ = (o); pc += o_; if (o_ <= 0 && --t->budget <= 0) { fp->pc = pc; safepoint(t); if (DEAD(t)) goto exc; } GO; } while (0)
    GO;
op_bad: SAVE; jthrow(t, "java/lang/VerifyError", "unknown instruction %02x in %s.%s", in & 255, fp->m->cls->desc, fp->m->name); goto exc;
op_00: NEXT(1);
op_01: op_07: v[A4] = v[B4]; NEXT(1);
op_02: op_08: v[AA] = v[pc[1]]; NEXT(2);
op_03: op_09: v[pc[1]] = v[pc[2]]; NEXT(3);
op_04: { u32 a = v[B4], b = v[B4 + 1]; v[A4] = a; v[A4 + 1] = b; NEXT(1); }
op_05: { u32 a = v[pc[1]], b = v[pc[1] + 1]; v[AA] = a; v[AA + 1] = b; NEXT(2); }
op_06: { u32 a = v[pc[2]], b = v[pc[2] + 1]; v[pc[1]] = a; v[pc[1] + 1] = b; NEXT(3); }
op_0a: op_0c: v[AA] = ret[0]; NEXT(1);
op_0b: v[AA] = ret[0]; v[AA + 1] = ret[1]; NEXT(1);
op_0d: v[AA] = (u32)t->caught; t->caught = NULL; NEXT(1);
op_0e: goto do_return;
op_0f: op_11: ret[0] = v[AA]; goto do_return;
op_10: ret[0] = v[AA]; ret[1] = v[AA + 1]; goto do_return;
op_12: v[A4] = (u32)((i32)((u32)in << 16) >> 28); NEXT(1);
op_13: v[AA] = (u32)(i16)pc[1]; NEXT(2);
op_14: v[AA] = pc[1] | (u32)pc[2] << 16; NEXT(3);
op_15: v[AA] = (u32)pc[1] << 16; NEXT(2);
op_16: VJ(AA) = (i16)pc[1]; NEXT(2);
op_17: VJ(AA) = (i32)(pc[1] | (u32)pc[2] << 16); NEXT(3);
op_18: v[AA] = pc[1] | (u32)pc[2] << 16; v[AA + 1] = pc[3] | (u32)pc[4] << 16; NEXT(5);
op_19: v[AA] = 0; v[AA + 1] = (u32)pc[1] << 16; NEXT(2);
op_1a: { jobj *s = d->str[pc[1]]; if (!s) { SAVE; s = res_string(t, d, pc[1]); if (!s) goto exc; } v[AA] = (u32)s; NEXT(2); }
op_1b: { u32 i = pc[1] | (u32)pc[2] << 16; SAVE; jobj *s = res_string(t, d, i); if (!s) goto exc; v[AA] = (u32)s; NEXT(3); }
op_1c: { jclass *c = d->cls[pc[1]]; if (!c) { SAVE; c = res_type(t, d, pc[1]); if (!c) goto exc; } v[AA] = (u32)c; NEXT(2); }
op_1d: { jobj *o = REF(v[AA]); SAVE; if (!o) { npe(t, "lock", "object", NULL); goto exc; } if (!mon_enter(t, o)) goto exc; NEXT(1); }
op_1e: { jobj *o = REF(v[AA]); SAVE; if (!o) { npe(t, "unlock", "object", NULL); goto exc; } if (!mon_exit(t, o)) { pc++; fp->pc = pc; goto exc; } NEXT(1); }
op_1f: { jobj *o = REF(v[AA]); if (o) { jclass *c = d->cls[pc[1]]; if (!c) { SAVE; c = res_type(t, d, pc[1]); if (!c) goto exc; } if (o->cls != c && !is_sub(o->cls, c)) { SAVE; jthrow(t, "java/lang/ClassCastException", "%s cannot be cast to %s", o->cls->desc, c->desc); goto exc; } } NEXT(2); }
op_20: { jobj *o = REF(v[B4]); u32 r = 0; if (o) { jclass *c = d->cls[pc[1]]; if (!c) { SAVE; c = res_type(t, d, pc[1]); if (!c) goto exc; } r = is_sub(o->cls, c); } v[A4] = r; NEXT(2); }
op_21: { jarr *a = ARR(v[B4]); if (!a) { SAVE; npe(t, "get length of", "array", NULL); goto exc; } v[A4] = a->len; NEXT(1); }
op_22: { jclass *c = d->cls[pc[1]]; SAVE; if (!c) { c = res_type(t, d, pc[1]); if (!c) goto exc; } if (c->state != CS_READY && !class_ready(t, c)) goto exc; if (c->flags & (ACC_ABSTRACT | ACC_INTERFACE)) { jthrow(t, "java/lang/InstantiationError", "%s", c->desc); goto exc; } jobj *o = obj_new(t, c); if (!o) goto exc; v[AA] = (u32)o; NEXT(2); }
op_23: { jclass *c = d->cls[pc[1]]; SAVE; if (!c) { c = res_type(t, d, pc[1]); if (!c) goto exc; } if ((i32)v[B4] < 0) { jthrow(t, "java/lang/NegativeArraySizeException", "%d", (int)v[B4]); goto exc; } jarr *a = arr_new(t, c, v[B4]); if (!a) goto exc; v[A4] = (u32)a; NEXT(2); }
op_24: op_25: {
    jclass *c = d->cls[pc[1]]; SAVE; if (!c) { c = res_type(t, d, pc[1]); if (!c) goto exc; } bool rg = (in & 255) == 0x25; u32 n = rg ? AA : B4; jarr *a = arr_new(t, c, n); if (!a) goto exc;
    for (u32 i = 0; i < n; i++) a->u[i] = rg ? v[pc[2] + i] : i == 4 ? v[A4] : v[pc[2] >> (4 * i) & 15]; ret[0] = (u32)a; NEXT(3); }
op_26: { jarr *a = ARR(v[AA]); const u16 *p = pc + (i32)(pc[1] | (u32)pc[2] << 16); if (!a) { SAVE; npe(t, "fill", "array", NULL); goto exc; } u32 w = p[1], n = p[2] | (u32)p[3] << 16; if (n > a->len) { SAVE; oob(t, n, a->len); goto exc; } memcpy(a->b, p + 4, w * n); NEXT(3); }
op_27: { SAVE; jobj *o = REF(v[AA]); if (!o) npe(t, "throw", "exception", NULL); else t->exc = o; goto exc; }
op_28: JUMP((i8)AA);
op_29: JUMP((i16)pc[1]);
op_2a: JUMP((i32)(pc[1] | (u32)pc[2] << 16));
op_2b: { const u16 *p = pc + (i32)(pc[1] | (u32)pc[2] << 16); u32 n = p[1]; i32 f = (i32)(p[2] | (u32)p[3] << 16); u32 k = v[AA] - (u32)f; if (k < n) JUMP((i32)(p[4 + 2 * k] | (u32)p[5 + 2 * k] << 16)); NEXT(3); }
op_2c: { const u16 *p = pc + (i32)(pc[1] | (u32)pc[2] << 16); int n = p[1], lo = 0, hi = n - 1; i32 x = (i32)v[AA]; while (lo <= hi) { int q = (lo + hi) >> 1; i32 k = (i32)(p[2 + 2 * q] | (u32)p[3 + 2 * q] << 16); if (x < k) hi = q - 1; else if (x > k) lo = q + 1; else JUMP((i32)(p[2 + 2 * n + 2 * q] | (u32)p[3 + 2 * n + 2 * q] << 16)); } NEXT(3); }
op_2d: { float a = VF(BB), b = VF(CC); v[AA] = a > b ? 1 : a == b ? 0 : (u32)-1; NEXT(2); }
op_2e: { float a = VF(BB), b = VF(CC); v[AA] = a < b ? (u32)-1 : a == b ? 0 : 1; NEXT(2); }
op_2f: { double a = VD(BB), b = VD(CC); v[AA] = a > b ? 1 : a == b ? 0 : (u32)-1; NEXT(2); }
op_30: { double a = VD(BB), b = VD(CC); v[AA] = a < b ? (u32)-1 : a == b ? 0 : 1; NEXT(2); }
op_31: { i64 a = VJ(BB), b = VJ(CC); v[AA] = a > b ? 1 : a == b ? 0 : (u32)-1; NEXT(2); }
#define IF2(o, c) op_##o: if ((i32)v[A4] c (i32)v[B4]) JUMP((i16)pc[1]); NEXT(2);
IF2(32, ==) IF2(33, !=) IF2(34, <) IF2(35, >=) IF2(36, >) IF2(37, <=)
#define IF1(o, c) op_##o: if ((i32)v[AA] c 0) JUMP((i16)pc[1]); NEXT(2);
IF1(38, ==) IF1(39, !=) IF1(3a, <) IF1(3b, >=) IF1(3c, >) IF1(3d, <=)
#define ACHK(w) jarr *a = ARR(v[BB]); u32 i = v[CC]; if (!a) { SAVE; npe(t, w, "array", NULL); goto exc; } if (i >= a->len) { SAVE; oob(t, i, a->len); goto exc; }
op_44: { ACHK("read from") v[AA] = a->u[i]; NEXT(2); } op_46: { ACHK("read from") v[AA] = a->u[i]; NEXT(2); } op_45: { ACHK("read from") VJ(AA) = a->j[i]; NEXT(2); }
op_47: { ACHK("read from") v[AA] = a->b[i]; NEXT(2); } op_48: { ACHK("read from") v[AA] = (u32)(i32)a->sb[i]; NEXT(2); } op_49: { ACHK("read from") v[AA] = a->c[i]; NEXT(2); } op_4a: { ACHK("read from") v[AA] = (u32)(i32)a->s[i]; NEXT(2); }
op_4b: { ACHK("write to") a->u[i] = v[AA]; NEXT(2); } op_4c: { ACHK("write to") a->j[i] = VJ(AA); NEXT(2); }
op_4d: { ACHK("write to") jobj *o = REF(v[AA]); if (o && a->cls->elem != t->vm->c_Object && !is_sub(o->cls, a->cls->elem)) { SAVE; jthrow(t, "java/lang/ArrayStoreException", "%s cannot be stored in an array of type %s", o->cls->desc, a->cls->desc); goto exc; } a->o[i] = o; NEXT(2); }
op_4e: op_4f: { ACHK("write to") a->b[i] = (u8)v[AA]; NEXT(2); } op_50: op_51: { ACHK("write to") a->c[i] = (u16)v[AA]; NEXT(2); }
#define IFLD(w) jobj *o = REF(v[B4]); jfield *f = d->fld[pc[1]]; if (!f) { SAVE; f = res_field(t, d, pc[1], false); if (!f) goto exc; } if (!o) { SAVE; npe(t, w, f->cls->desc, f->name); goto exc; }
op_52: op_54: op_55: op_56: op_57: op_58: { IFLD("read from field") v[A4] = o->f[f->slot]; NEXT(2); }
op_53: { IFLD("read from field") v[A4] = o->f[f->slot]; v[A4 + 1] = o->f[f->slot + 1]; NEXT(2); }
op_59: op_5b: op_5c: op_5d: op_5e: op_5f: { IFLD("write to field") o->f[f->slot] = v[A4]; NEXT(2); }
op_5a: { IFLD("write to field") o->f[f->slot] = v[A4]; o->f[f->slot + 1] = v[A4 + 1]; NEXT(2); }
#define SFLD jfield *f = d->fld[pc[1]]; if (!f) { SAVE; f = res_field(t, d, pc[1], true); if (!f) goto exc; } u32 *s = f->cls->st + f->slot;
op_60: op_62: op_63: op_64: op_65: op_66: { SFLD v[AA] = s[0]; NEXT(2); } op_61: { SFLD v[AA] = s[0]; v[AA + 1] = s[1]; NEXT(2); }
op_67: op_69: op_6a: op_6b: op_6c: op_6d: { SFLD s[0] = v[AA]; NEXT(2); } op_68: { SFLD s[0] = v[AA]; s[1] = v[AA + 1]; NEXT(2); }

/* ---- calls ---- */
#define RESM m = d->meth[pc[1]]; if (!m) { SAVE; m = res_method(t, d, pc[1]); if (!m) goto exc; }
op_6e: range = false; goto virt; op_74: range = true;
virt: { RESM jobj *o = REF(v[range ? pc[2] : pc[2] & 15]); if (!o) { SAVE; npe(t, "invoke virtual method", m->cls->desc, m->name); goto exc; }
    if (m->cls->flags & ACC_INTERFACE) goto iface; if (m->vidx >= 0) m = o->cls->vt[m->vidx]; goto call; }
op_6f: range = false; goto sup; op_75: range = true;
sup: { RESM if (m->cls->flags & ACC_INTERFACE) goto call; jclass *s = fp->m->cls->super; if (m->vidx >= 0 && s) m = m->vidx < s->nvt ? s->vt[m->vidx] : m; goto call; }
op_70: range = false; { RESM } goto call; op_76: range = true; { RESM } goto call;
op_71: range = false; goto stat; op_77: range = true;
stat: { RESM if (m->cls->state != CS_READY) { SAVE; if (!class_ready(t, m->cls)) goto exc; } goto call; }
op_72: range = false; goto ifc; op_78: range = true;
ifc: { RESM
iface:; jobj *o = REF(v[range ? pc[2] : pc[2] & 15]); if (!o) { SAVE; npe(t, "invoke interface method", m->cls->desc, m->name); goto exc; }
    jmethod *k = m->cls->flags & ACC_INTERFACE ? iface_method(o->cls, m) : o->cls->vt[m->vidx]; if (!k) { SAVE; jthrow(t, "java/lang/AbstractMethodError", "%s->%s%s", o->cls->desc, m->name, m->sig); goto exc; } m = k; }
call: {
    SAVE; frame_t *nf = (frame_t *)(v + fp->m->nregs); u32 *nv = (u32 *)(nf + 1);
    if (nv + m->nregs + 40 > t->stk_end) { jthrow(t, "java/lang/StackOverflowError", "too many nested calls"); goto exc; }
    u32 *a = nv + (m->nregs - m->nins);
    if (range) { u32 n = AA; const u32 *s = v + pc[2]; for (u32 i = 0; i < n; i++) a[i] = s[i]; }
    else { u32 n = B4, r = pc[2]; if (n > 4) a[4] = v[A4]; if (n) { a[0] = v[r & 15]; if (n > 1) { a[1] = v[r >> 4 & 15]; if (n > 2) { a[2] = v[r >> 8 & 15]; if (n > 3) a[3] = v[r >> 12]; } } } }
    nf->prev = fp; nf->m = m; nf->v = nv; nf->entry = false; nf->pc = m->insns;
    if (!m->insns) {
        if (!m->native && !(m->native = native_find(m))) { if (m->flags & ACC_NATIVE) { char b[200]; snprintf(b, sizeof b, "%s.%s%s", m->cls->desc, m->name, m->sig); kprintf("apk: missing native %s\n", b); jthrow(t, "java/lang/UnsatisfiedLinkError", "No implementation found for %s", b); } else jthrow(t, "java/lang/AbstractMethodError", "%s->%s%s", m->cls->desc, m->name, m->sig); goto exc; }
        t->fp = nf; t->nm = m; bool sy = m->flags & ACC_SYNC; jobj *lk = m->flags & ACC_STATIC ? (jobj *)m->cls : REF(a[0]); if (sy && !mon_enter(t, lk)) { t->fp = fp; goto exc; }
        u32 r[2] = { 0, 0 }; m->native(t, a, r); if (sy) mon_exit(t, lk); t->fp = fp; if (t->exc || DEAD(t)) goto exc; ret[0] = r[0]; ret[1] = r[1]; NEXT(3);
    }
    for (u32 *z = nv; z < a; z++) *z = 0;                                                 /* stale words would confuse the collector */
    t->fp = fp = nf; pc = nf->pc; v = nv; d = m->dex; if (--t->budget <= 0) { safepoint(t); if (DEAD(t)) goto exc; } GO;
}
do_return: { bool e = fp->entry; fp = fp->prev; t->fp = fp; if (e) return true; pc = fp->pc; v = fp->v; d = fp->m->dex; NEXT(3); }

op_7b: v[A4] = 0 - v[B4]; NEXT(1); op_7c: v[A4] = ~v[B4]; NEXT(1); op_7d: VJ(A4) = (i64)(0 - (u64)VJ(B4)); NEXT(1); op_7e: VJ(A4) = ~VJ(B4); NEXT(1); op_7f: v[A4] = v[B4] ^ 0x80000000u; NEXT(1); op_80: { u32 l = v[B4], h = v[B4 + 1]; v[A4] = l; v[A4 + 1] = h ^ 0x80000000u; NEXT(1); }
op_81: VJ(A4) = (i32)v[B4]; NEXT(1); op_82: VF(A4) = (float)(i32)v[B4]; NEXT(1); op_83: { double x = (i32)v[B4]; VD(A4) = x; NEXT(1); } op_84: v[A4] = v[B4]; NEXT(1); op_85: { float x = (float)VJ(B4); VF(A4) = x; NEXT(1); } op_86: { double x = (double)VJ(B4); VD(A4) = x; NEXT(1); }
op_87: { u32 r; to_i32(VF(B4), &r); v[A4] = r; NEXT(1); } op_88: { i64 x = to_i64(VF(B4)); VJ(A4) = x; NEXT(1); } op_89: { double x = VF(B4); VD(A4) = x; NEXT(1); } op_8a: { u32 r; to_i32(VD(B4), &r); v[A4] = r; NEXT(1); } op_8b: { i64 x = to_i64(VD(B4)); VJ(A4) = x; NEXT(1); } op_8c: { float x = (float)VD(B4); VF(A4) = x; NEXT(1); }
op_8d: v[A4] = (u32)(i32)(i8)v[B4]; NEXT(1); op_8e: v[A4] = (u16)v[B4]; NEXT(1); op_8f: v[A4] = (u32)(i32)(i16)v[B4]; NEXT(1);
#define DIV0 do { SAVE; jthrow(t, "java/lang/ArithmeticException", "divide by zero"); goto exc; } while (0)
#define IDIV(x, y) ((y) == -1 ? (i32)(0 - (u32)(x)) : (x) / (y))
#define IREM(x, y) ((y) == -1 ? 0 : (x) % (y))
#define LDIV(x, y) ((y) == -1 ? (i64)(0 - (u64)(x)) : (x) / (y))
#define LREM(x, y) ((y) == -1 ? 0 : (x) % (y))
#define I3(o, e) op_##o: { u32 x = v[BB], y = v[CC]; v[AA] = (u32)(e); NEXT(2); }
#define I2(o, e) op_##o: { u32 x = v[A4], y = v[B4]; v[A4] = (u32)(e); NEXT(1); }
#define I3D(o, e) op_##o: { i32 x = (i32)v[BB], y = (i32)v[CC]; if (!y) DIV0; v[AA] = (u32)(e); NEXT(2); }
#define I2D(o, e) op_##o: { i32 x = (i32)v[A4], y = (i32)v[B4]; if (!y) DIV0; v[A4] = (u32)(e); NEXT(1); }
I3(90, x + y) I3(91, x - y) I3(92, x * y) I3D(93, IDIV(x, y)) I3D(94, IREM(x, y)) I3(95, x & y) I3(96, x | y) I3(97, x ^ y) I3(98, x << (y & 31)) I3(99, (i32)x >> (y & 31)) I3(9a, x >> (y & 31))
I2(b0, x + y) I2(b1, x - y) I2(b2, x * y) I2D(b3, IDIV(x, y)) I2D(b4, IREM(x, y)) I2(b5, x & y) I2(b6, x | y) I2(b7, x ^ y) I2(b8, x << (y & 31)) I2(b9, (i32)x >> (y & 31)) I2(ba, x >> (y & 31))
#define L3(o, e) op_##o: { u64 x = (u64)VJ(BB), y = (u64)VJ(CC); VJ(AA) = (i64)(e); NEXT(2); }
#define L2(o, e) op_##o: { u64 x = (u64)VJ(A4), y = (u64)VJ(B4); VJ(A4) = (i64)(e); NEXT(1); }
#define L3D(o, e) op_##o: { i64 x = VJ(BB), y = VJ(CC); if (!y) DIV0; VJ(AA) = (e); NEXT(2); }
#define L2D(o, e) op_##o: { i64 x = VJ(A4), y = VJ(B4); if (!y) DIV0; VJ(A4) = (e); NEXT(1); }
#define L3S(o, e) op_##o: { u64 x = (u64)VJ(BB); u32 y = v[CC] & 63; VJ(AA) = (i64)(e); NEXT(2); }
#define L2S(o, e) op_##o: { u64 x = (u64)VJ(A4); u32 y = v[B4] & 63; VJ(A4) = (i64)(e); NEXT(1); }
L3(9b, x + y) L3(9c, x - y) L3(9d, x * y) L3D(9e, LDIV(x, y)) L3D(9f, LREM(x, y)) L3(a0, x & y) L3(a1, x | y) L3(a2, x ^ y) L3S(a3, x << y) L3S(a4, (i64)x >> y) L3S(a5, x >> y)
L2(bb, x + y) L2(bc, x - y) L2(bd, x * y) L2D(be, LDIV(x, y)) L2D(bf, LREM(x, y)) L2(c0, x & y) L2(c1, x | y) L2(c2, x ^ y) L2S(c3, x << y) L2S(c4, (i64)x >> y) L2S(c5, x >> y)
#define F3(o, e) op_##o: { float x = VF(BB), y = VF(CC); VF(AA) = (e); NEXT(2); }
#define F2(o, e) op_##o: { float x = VF(A4), y = VF(B4); VF(A4) = (e); NEXT(1); }
#define D3(o, e) op_##o: { double x = VD(BB), y = VD(CC); VD(AA) = (e); NEXT(2); }
#define D2(o, e) op_##o: { double x = VD(A4), y = VD(B4); VD(A4) = (e); NEXT(1); }
F3(a6, x + y) F3(a7, x - y) F3(a8, x * y) F3(a9, x / y) F3(aa, (float)fmod(x, y)) F2(c6, x + y) F2(c7, x - y) F2(c8, x * y) F2(c9, x / y) F2(ca, (float)fmod(x, y))
D3(ab, x + y) D3(ac, x - y) D3(ad, x * y) D3(ae, x / y) D3(af, fmod(x, y)) D2(cb, x + y) D2(cc, x - y) D2(cd, x * y) D2(ce, x / y) D2(cf, fmod(x, y))
#define S1(o, e) op_##o: { u32 x = v[B4]; i32 y = (i16)pc[1]; v[A4] = (u32)(e); NEXT(2); }
S1(d0, x + (u32)y) S1(d1, (u32)y - x) S1(d2, x * (u32)y) op_d3: { i32 x = (i32)v[B4], y = (i16)pc[1]; if (!y) DIV0; v[A4] = (u32)IDIV(x, y); NEXT(2); } op_d4: { i32 x = (i32)v[B4], y = (i16)pc[1]; if (!y) DIV0; v[A4] = (u32)IREM(x, y); NEXT(2); } S1(d5, x & (u32)y) S1(d6, x | (u32)y) S1(d7, x ^ (u32)y)
#define S2(o, e) op_##o: { u32 x = v[BB]; i32 y = (i8)CC; v[AA] = (u32)(e); NEXT(2); }
S2(d8, x + (u32)y) S2(d9, (u32)y - x) S2(da, x * (u32)y) op_db: { i32 x = (i32)v[BB], y = (i8)CC; if (!y) DIV0; v[AA] = (u32)IDIV(x, y); NEXT(2); } op_dc: { i32 x = (i32)v[BB], y = (i8)CC; if (!y) DIV0; v[AA] = (u32)IREM(x, y); NEXT(2); } S2(dd, x & (u32)y) S2(de, x | (u32)y) S2(df, x ^ (u32)y) S2(e0, x << (y & 31)) S2(e1, (i32)x >> (y & 31)) S2(e2, x >> (y & 31))

exc:                                                                                      /* t->exc is set; fp->pc points at the faulting instruction */
    for (;;) {
        t->fp = fp; npc = find_handler(t, fp); if (npc) { t->caught = t->exc; t->exc = NULL; pc = npc; v = fp->v; d = fp->m->dex; GO; }
        bool e = fp->entry; fp = fp->prev; t->fp = fp; if (e) return false;
    }
}

/* ---- calls from C ---- */
bool jcall(jthread *t, jmethod *m, u32 *args, int n, u32 *r) {
    if (DEAD(t)) return false;
    if (t->exc) { kprintf("apk: call to %s with an exception pending\n", m->name); return false; }
    frame_t *p = t->fp, *f = p ? (frame_t *)(p->v + MAX(p->m ? p->m->nregs : 0, p->m && !p->m->insns ? p->m->nins : 0)) : (frame_t *)t->stk; u32 *v = (u32 *)(f + 1);
    if (v + m->nregs + 40 > t->stk_end || t->depth > 90) { t->depth = MIN(t->depth, 80); jthrow(t, "java/lang/StackOverflowError", "too many nested calls"); return false; }
    int pad = m->nregs - m->nins; memset(v, 0, pad * 4); memcpy(v + pad, args, MIN(n, m->nins) * 4); for (int i = n; i < m->nins; i++) v[pad + i] = 0;
    f->prev = p; f->m = m; f->v = v; f->entry = true; f->pc = m->insns; t->fp = f; bool ok; t->depth++;
    if (!m->insns) {
        if (!m->native && !(m->native = native_find(m))) { t->fp = p; t->depth--; kprintf("apk: missing native %s.%s%s\n", m->cls->desc, m->name, m->sig); jthrow(t, m->flags & ACC_NATIVE ? "java/lang/UnsatisfiedLinkError" : "java/lang/AbstractMethodError", "No implementation found for %s.%s%s", m->cls->desc, m->name, m->sig); return false; }
        u32 q[2] = { 0, 0 }; t->nm = m; m->native(t, v, q); t->ret[0] = q[0]; t->ret[1] = q[1]; ok = !t->exc && !DEAD(t); t->fp = p;
    } else ok = run(t, f);
    t->depth--; if (ok && r) { r[0] = t->ret[0]; r[1] = t->ret[1]; } return ok;
}
static int gather(const char *sig, va_list ap, u32 *a, int n) { int w = sig_words(sig); for (int i = 0; i < w; i++) a[n++] = va_arg(ap, u32); return n; }
bool jcallv(jthread *t, jobj *self, const char *name, const char *sig, u32 *r, ...) {
    if (!self) { jthrow(t, "java/lang/NullPointerException", "%s on null", name); return false; }
    jmethod *m = method_find(self->cls, name, sig); if (!m) { jthrow(t, "java/lang/NoSuchMethodError", "%s.%s%s", self->cls->desc, name, sig); return false; }
    if (m->cls->flags & ACC_INTERFACE) m = iface_method(self->cls, m); else if (m->vidx >= 0) m = self->cls->vt[m->vidx];
    u32 a[24]; a[0] = (u32)self; va_list ap; va_start(ap, r); int n = gather(sig, ap, a, 1); va_end(ap); return jcall(t, m, a, n, r);
}
bool jcalls(jthread *t, const char *cn, const char *name, const char *sig, u32 *r, ...) {
    jclass *c = cls(t, cn); if (!c || !class_ready(t, c)) return false;
    jmethod *m = method_find(c, name, sig); if (!m) { jthrow(t, "java/lang/NoSuchMethodError", "%s.%s%s", cn, name, sig); return false; }
    u32 a[24]; va_list ap; va_start(ap, r); int n = gather(sig, ap, a, 0); va_end(ap); return jcall(t, m, a, n, r);
}
jobj *jnew(jthread *t, const char *cn, const char *sig, ...) {
    jclass *c = cls(t, cn); if (!c || !class_ready(t, c)) return NULL;
    jobj *o = obj_new(t, c); jmethod *m = method_own(c, "<init>", sig); if (!o) return NULL;
    if (!m) { jthrow(t, "java/lang/NoSuchMethodError", "%s.<init>%s", cn, sig); return NULL; }
    u32 a[24]; a[0] = (u32)o; va_list ap; va_start(ap, sig); int n = gather(sig, ap, a, 1); va_end(ap); volatile u32 keep = (u32)o; bool ok = jcall(t, m, a, n, NULL); return ok ? (jobj *)keep : NULL;
}
void jthrow(jthread *t, const char *cn, const char *f, ...) {
    char b[400]; va_list ap; va_start(ap, f); vsnprintf(b, sizeof b, f, ap); va_end(ap);
    if (t->exc || DEAD(t)) return;
    if (t->nest > 3) { kprintf("apk: cannot create %s: %s\n", cn, b); snprintf(t->vm->fatal, sizeof t->vm->fatal, "%s: %s", cn, b); t->vm->dying = true; return; }
    t->nest++; jobj *s = str_new8(t, b), *e = s ? jnew(t, cn, "(Ljava/lang/String;)V", s) : NULL; if (!e && !t->exc) e = jnew(t, cn, "()V"); t->nest--; if (e) t->exc = e;
}
static jobj *cause_of(jobj *e) { jobj *c = REF(get_i(e, "cause", "Ljava/lang/Throwable;")); if (!c || c == e) c = REF(get_i(e, "target", "Ljava/lang/Throwable;")); return c == e ? NULL : c; }
void exc_text(jthread *t, jobj *e, char *o, int cap) {                                    /* "java.lang.X: message", then its cause */
    strlcpy(o, "", cap); if (!e || e == (jobj *)4) return;
    for (int k = 0; k < 8 && e; k++) {
        char b[200]; strlcpy(b, e->cls->desc + 1, sizeof b); b[strlen(b) - 1] = 0; for (char *p = b; *p; p++) if (*p == '/') *p = '.'; if (k) strlcat(o, "\ncaused by ", cap); strlcat(o, b, cap);
        jobj *m = REF(get_i(e, "detailMessage", "Ljava/lang/String;")); if (m) { str_utf8(m, b, sizeof b); strlcat(o, ": ", cap); strlcat(o, b, cap); } e = cause_of(e);
    }
}
void exc_dump(jthread *t, jobj *e) {                                                      /* stack trace into the log */
    for (int k = 0; k < 8 && e; k++) {
        char b[300]; b[0] = 0; jobj *m = REF(get_i(e, "detailMessage", "Ljava/lang/String;")); if (m) str_utf8(m, b, sizeof b); kprintf("apk: %s%s: %s\n", k ? "caused by " : "", e->cls->desc, b);
        jarr *s = ARR(get_i(e, "stackState", NULL)); if (s && s->cls == t->vm->c_ints) for (u32 i = 0; i + 1 < s->len && i < 50; i += 2) { jmethod *q = (jmethod *)s->u[i]; kprintf("apk:   at %s.%s:%d\n", q->cls->desc, q->name, q->insns ? line_of(q, (const u16 *)s->u[i + 1]) : -2); }
        e = cause_of(e);
    }
}
