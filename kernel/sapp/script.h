/* SansaScript: the small language inside .sapp files. Source -> bytecode -> stack machine. */
#pragma once
#include "../core/k.h"

enum { V_NIL, V_BOOL, V_NUM, V_STR, V_LIST, V_MAP, V_FN, V_NATIVE };
typedef struct obj { struct obj *next; u8 type, mark; } obj_t;
typedef struct { u8 t; union { double n; bool b; obj_t *o; struct ostr *s; struct olist *l; struct omap *m; struct ofn *f; int nat; }; } val_t;
typedef struct ostr  { obj_t o; int len; u32 hash; char s[]; } ostr_t;
typedef struct olist { obj_t o; int n, cap; val_t *v; } olist_t;
typedef struct { ostr_t *k; val_t v; } ment_t;
typedef struct omap  { obj_t o; int n, cap; ment_t *e; int *idx; int nidx; } omap_t;
typedef struct ofn   { obj_t o; char name[32]; int pc, nparams, nlocals; } ofn_t;

typedef struct vm vm_t;
typedef val_t (*native_t)(vm_t *vm, val_t *a, int n);
typedef struct { const char *name; native_t fn; signed char min, max; } natdef_t;
struct vm {
    u8 *code; int ncode, capcode; int *line; val_t *k; int nk, capk; val_t *g; char **gname; int ng, capg;
    val_t *st; int sp; struct { int ret, base; ofn_t *fn; } fr[200]; int nfr;
    obj_t *all; u32 bytes, limit, gc_next; const natdef_t *nat; int nnat;
    char err[200]; void *jmp[5]; bool jset; volatile bool *stop; int pc; void *user; u32 steps;
};
#define NUM(x)  ((val_t){ .t = V_NUM, .n = (x) })
#define BOOL(x) ((val_t){ .t = V_BOOL, .b = (x) })
#define NIL     ((val_t){ .t = V_NIL })
vm_t *vm_new(const natdef_t *nat, int nnat);
void  vm_free(vm_t *vm);
bool  vm_compile(vm_t *vm, const char *src, int len);        /* false: vm->err holds "Line n: ..." */
bool  vm_run_main(vm_t *vm);
bool  vm_has(vm_t *vm, const char *fn);
bool  vm_call(vm_t *vm, const char *fn, val_t *args, int n, val_t *ret);   /* false on a runtime error */
void  vm_error(vm_t *vm, const char *f, ...) PRINTF(2, 3) __attribute__((noreturn));
val_t vm_str(vm_t *vm, const char *s, int len);
val_t vm_list(vm_t *vm); void vm_push(vm_t *vm, olist_t *l, val_t v);
val_t vm_map(vm_t *vm); void vm_mapset(vm_t *vm, omap_t *m, const char *k, val_t v); val_t *vm_mapget(omap_t *m, const char *k, int len);
void  vm_setglobal(vm_t *vm, const char *name, val_t v);
const char *vm_text(vm_t *vm, val_t v, char *buf, int cap, int *len);     /* text form; may return an internal pointer */
double vm_num(vm_t *vm, val_t *a, int i, int n, double def);
bool  vm_truthy(val_t v);
