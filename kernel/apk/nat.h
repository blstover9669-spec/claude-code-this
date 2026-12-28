/* Shared by the files that implement Android's native methods. */
#pragma once
#include "vm.h"
#define N(n) static void n(jthread *t, u32 *a, u32 *r)
void nat_register(const natdef_j *d, int n);                      /* tables are searched by class, then name */
jobj *box(jthread *t, char kind, const u32 *v);
bool  unbox(jthread *t, jobj *o, char want, u32 *out);            /* with widening; false = wrong type */
jobj *class_name_str(jthread *t, jclass *c);
static inline jobj *THIS(u32 *a) { return REF(a[0]); }
#define NPE(x) do { if (!(x)) { jthrow(t, "java/lang/NullPointerException", "%s is null", #x); return; } } while (0)
/* native objects that Java holds as a long */
#define PTR(T, w) ((T *)(a[w]))
void  nat_init(void);
jvm  *vm_of(void);
