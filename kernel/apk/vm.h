/* The Dalvik virtual machine that runs APK files. Every running app gets its own VM:
 * classes from the APK plus Android's open-source framework, a garbage-collected heap and threads. */
#pragma once
#include "../core/k.h"
#include "../gfx/gfx.h"

typedef struct jclass jclass; typedef struct jmethod jmethod; typedef struct jfield jfield; typedef struct jvm jvm; typedef struct jthread jthread; typedef struct dex dex_t; typedef struct jmon jmon;
typedef struct jobj { jclass *cls; jmon *mon; u32 f[]; } jobj;                            /* fields: one 32-bit slot each, long/double two */
typedef struct { jclass *cls; jmon *mon; u32 len, pad; union { u8 b[0]; i8 sb[0]; u16 c[0]; i16 s[0]; i32 i[0]; u32 u[0]; i64 j[0]; float fl[0]; double d[0]; jobj *o[0]; }; } jarr;
struct jmon { jthread *owner; int count, waiting, blocked; };
typedef void (*nat_t)(jthread *t, u32 *a, u32 *r);                                        /* a: argument words (this first), r: result */

enum { ACC_PUBLIC = 1, ACC_PRIVATE = 2, ACC_PROTECTED = 4, ACC_STATIC = 8, ACC_FINAL = 16, ACC_SYNC = 32, ACC_NATIVE = 0x100, ACC_INTERFACE = 0x200, ACC_ABSTRACT = 0x400, ACC_CTOR = 0x10000 };
struct jfield { jclass *cls; const char *name, *type; u32 flags, slot, idx; };
struct jmethod { jclass *cls; const char *name, *sig; dex_t *dex; u32 idx, flags; u16 nregs, nins, nouts, ntries; const u16 *insns; u32 ninsns; const u8 *code; int vidx; nat_t native; jobj *refl; };
struct jclass {
    jclass *cls; jmon *mon; u32 jf[6];                                                    /* a jclass is its own java.lang.Class object */
    jvm *vm; const char *desc; jclass *super; dex_t *dex; int def; u32 flags; volatile u8 state; char prim; u8 shift, is_ref, has_fin, is_proxy; jthread *initer;
    jclass **ifs; int nifs; jmethod *m; int nm; jmethod **vt; int nvt; jfield *f; int nf; u32 *st; u32 nst, nslots; u16 *refs; int nrefs; u16 *srefs; int nsrefs;
    jclass *elem, *arr; struct { jmethod *key, *val; } imt[32]; jobj *loader; jclass *next;
};
enum { CS_LINKED, CS_INITING, CS_READY, CS_ERROR };
typedef struct frame { struct frame *prev; jmethod *m; const u16 *pc; u32 *v; bool entry; } frame_t;
struct jthread {
    jvm *vm; jthread *next; jobj *obj, *exc, *caught; u32 ret[2]; frame_t *fp; u32 *stk, *stk_end; thread_t *kt; u8 *c_hi; void *c_sp; int budget, depth; bool interrupted, daemon, parked, permit, ended, in_vm; u32 id; jobj *wait_obj; jmethod *nm; int nest; char tname[24];                /* nm: method whose native code runs */
};
struct dex { const u8 *d; u32 len; const u32 *sid, *tid; const u32 *pid; const u32 *fid, *mid; const u32 *cdef; u32 ns, nt, np, nf, nm, nc; const char **sym, **sig; jobj **str; jclass **cls; jmethod **meth; jfield **fld; int *hash; u32 hmask; bool app; dex_t *next; };
typedef struct { const char *cls, *name; nat_t fn; } natdef_j;                            /* name may carry a signature: "wait(JI)V" */

struct blk; struct big;
struct jvm {
    mutex_t gil; volatile int want; dex_t *dex[8]; int ndex; const char **symt; u32 symn, symcap; jclass **ct; u32 ctn, ctcap; jclass *all;
    jclass *c_Object, *c_Class, *c_String, *c_chars, *c_bytes, *c_ints, *c_objs, *c_strs, *c_Throwable, *prims[9];
    jthread *threads; u32 nthread; volatile u32 nlive; void *surf; void *app; volatile bool *stop; char fatal[400]; bool dying;
    /* heap */
    u8 **chunks; int nchunk; struct blk *blkmap[65536], *part[80]; struct big *bigs, **bigh; jobj **weak; int nweak, capweak; u32 nbig, bigcap; u32 used, limit, gc_at, gcs; jobj **ms; int nms, capms; jobj **refq; int nrefq, caprefq;
    jobj **fin; int nfin, capfin; jobj **finq; int nfinq, capfinq; jobj **istr; u32 nistr, capistr; jobj **pins; int npins, cappins; jmon *mfree; jclass *c_Reference; int ref_slot, refq_slot;
    /* files, handles and graphics objects owned by native code */
    void *res, *os; u32 t0; char pkg[100], lasterr[300]; int uid; bool verbose;
};

/* dex.c */
jvm    *jvm_new(void);
void    jvm_free(jvm *vm);
bool    dex_add(jvm *vm, const u8 *d, u32 len, bool app);
const char *sym(jvm *vm, const char *s, int len);
jclass *class_get(jthread *t, const char *desc);                                          /* "Ljava/lang/String;" or "[I"; NULL + exception */
jclass *cls(jthread *t, const char *name);                                                /* "java/lang/String" */
bool    class_ready(jthread *t, jclass *c);                                               /* runs <clinit>; false + exception */
jclass *array_of(jthread *t, jclass *elem);
jmethod *method_find(jclass *c, const char *name, const char *sig);                       /* searches supers; sig NULL = any */
jmethod *method_own(jclass *c, const char *name, const char *sig);
jfield *field_find(jclass *c, const char *name, const char *type);
jclass *res_type(jthread *t, dex_t *d, u32 i); jmethod *res_method(jthread *t, dex_t *d, u32 i); jfield *res_field(jthread *t, dex_t *d, u32 i, bool st); jobj *res_string(jthread *t, dex_t *d, u32 i);
jmethod *iface_method(jclass *c, jmethod *m);
bool    is_sub(jclass *c, jclass *of);
const char *dex_str(dex_t *d, u32 i); const char *dex_sym(jvm *vm, dex_t *d, u32 i); const char *dex_desc(jvm *vm, dex_t *d, u32 t); const char *dex_sig(jvm *vm, dex_t *d, u32 p);
u32     uleb(const u8 **p); i32 sleb(const u8 **p);
int     line_of(jmethod *m, const u16 *pc); const char *source_of(jclass *c);
const u8 *dex_annot(dex_t *d, int def, int kind, u32 idx, const char *type);              /* kind 0 class 1 field 2 method 3 param; returns encoded_annotation */
/* interp.c */
bool    jcall(jthread *t, jmethod *m, u32 *args, int n, u32 *ret);                         /* false: exception pending in t->exc */
bool    jcallv(jthread *t, jobj *self, const char *name, const char *sig, u32 *ret, ...);  /* virtual call by name; args as u32 words */
bool    jcalls(jthread *t, const char *cname, const char *name, const char *sig, u32 *ret, ...);
void    jthrow(jthread *t, const char *cname, const char *f, ...) PRINTF(3, 4);
jobj   *jnew(jthread *t, const char *cname, const char *sig, ...);
int     sig_words(const char *sig);
void    exc_text(jthread *t, jobj *e, char *out, int cap); void exc_dump(jthread *t, jobj *e);
/* jheap.c */
jobj   *obj_new(jthread *t, jclass *c);
jarr   *arr_new(jthread *t, jclass *arrcls, u32 n);
jarr   *arr_prim(jthread *t, char kind, u32 n);                                           /* 'C', 'B', 'I', ... */
jobj   *str_new8(jthread *t, const char *s); jobj *str_new16(jthread *t, const u16 *s, u32 n); jobj *str_newn(jthread *t, const char *s, int n);
jobj   *str_intern(jthread *t, jobj *s);
/* DEX orders fields by name: count, hashCode, value */
static inline u32 str_len(jobj *s) { return s->f[0]; }
static inline const u16 *str_ch(jobj *s) { return ((jarr *)s->f[2])->c; }
int     str_utf8(jobj *s, char *b, int cap); char *str_dup8(jobj *s);                      /* kmalloc'd */
void    gc_run(jthread *t);
void    pin(jvm *vm, jobj *o); void unpin(jvm *vm, jobj *o);                              /* extra GC roots held by native code */
bool    mon_enter(jthread *t, jobj *o); bool mon_exit(jthread *t, jobj *o); void mon_wait(jthread *t, jobj *o, u32 ms); void mon_notify(jthread *t, jobj *o);
void    gil_lock(jthread *t); void gil_unlock(jthread *t); void safepoint(jthread *t);
jthread *thread_attach(jvm *vm, const char *name, u32 stack_words); void thread_detach(jthread *t); jthread *jself(void);
void    heap_free_all(jvm *vm);
nat_t   native_find(jmethod *m);
#define REF(x) ((jobj *)(x))
#define ARR(x) ((jarr *)(x))
static inline i64 J(const u32 *a) { return *(const i64 *)a; } static inline double D(const u32 *a) { double v; memcpy(&v, a, 8); return v; } static inline float FL(u32 a) { float v; memcpy(&v, &a, 4); return v; } static inline u32 FB(float v) { u32 a; memcpy(&a, &v, 4); return a; }
static inline void RJ(u32 *r, i64 v) { memcpy(r, &v, 8); } static inline void RD(u32 *r, double v) { memcpy(r, &v, 8); }
u32     get_i(jobj *o, const char *field, const char *type); void set_i(jobj *o, const char *field, const char *type, u32 v);
