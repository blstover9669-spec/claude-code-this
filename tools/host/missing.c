/* Lists native methods of the framework that the engine does not implement: missing FILE.dex... [-- name part...] */
#include "../../kernel/apk/vm.h"
#include <stdio.h>
extern void host_init(void); extern u8 *host_file(const char *p, u32 *n); extern jvm *jvm_boot(const u8 **dex, const u32 *len, int n, u32 heap);
void apk_exit(jvm *vm) { vm->dying = true; } jobj *apk_file(jthread *t, const char *n) { return NULL; }
int main(int c, char **v) {
    host_init(); const u8 *d[4]; u32 n[4]; int k = 0, i = 1; for (; i < c && strcmp(v[i], "--") && k < 4; i++) if (!(d[k] = host_file(v[i], &n[k]))) return printf("cannot read %s\n", v[i]), 1; else k++;
    int pat = i < c ? i + 1 : c; jvm *vm = jvm_boot(d, n, k, 64u << 20); jthread *t = vm->threads; int have = 0, miss = 0; bool inst = pat < c && !strcmp(v[pat], "INST");
    for (int q = 0; q < vm->ndex; q++) { dex_t *x = vm->dex[q]; for (u32 j = 0; j < x->nc; j++) { const char *ds = dex_desc(vm, x, x->cdef[8 * j]); jclass *kl = class_get(t, ds); if (!kl) { t->exc = NULL; continue; } if (kl->dex != x) continue; bool head = false;
        for (int m = 0; m < kl->nm; m++) if (kl->m[m].flags & ACC_NATIVE) { if (native_find(&kl->m[m])) { have++; if (inst && !(kl->m[m].flags & ACC_STATIC)) printf("INST %s.%s%s\n", ds, kl->m[m].name, kl->m[m].sig); continue; } miss++; bool show = pat >= c; for (int p = pat; p < c; p++) if (strstr(ds, v[p])) show = true; if (!show) continue; if (!head) printf("\n## %s\n", ds), head = true; printf("%s%s | ", kl->m[m].name, kl->m[m].sig); } } }
    printf("\nimplemented %d, missing %d\n", have, miss); return 0;
}
