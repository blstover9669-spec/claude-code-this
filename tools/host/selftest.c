#include "../../kernel/apk/vm.h"
#include <stdio.h>
extern void host_init(void); extern u8 *host_file(const char *p, u32 *n); extern void nat_init(void); extern jvm *jvm_boot(const u8 **dex, const u32 *len, int n, u32 heap);
void apk_exit(jvm *vm) { vm->dying = true; } jobj *apk_file(jthread *t, const char *n) { return NULL; }
int main(int c, char **v) {
    host_init(); const u8 *d[4]; u32 n[4]; int k = 0; const char *cn = v[1]; for (int i = 2; i < c && k < 4; i++) if (!(d[k] = host_file(v[i], &n[k]))) { printf("cannot read %s\n", v[i]); return 1; } else k++;
    jvm *vm = jvm_boot(d, n, k, 64u << 20); jthread *t = vm->threads; bool ok = jcalls(t, cn, "main", "()V", NULL); if (!ok) { char b[1500]; exc_text(t, t->exc, b, sizeof b); printf("EXCEPTION %s\n%s\n", b, vm->fatal); exc_dump(t, t->exc); t->exc = NULL; } printf("heap %u KB, %u collections\n", vm->used >> 10, vm->gcs); gc_run(t); printf("after gc %u KB\n", vm->used >> 10); fflush(stdout); return !ok;
}
