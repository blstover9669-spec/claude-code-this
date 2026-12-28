/* Starting and stopping a virtual machine. */
#include "nat.h"
extern void nat_core_init(void);
static const char PK[] = "ZBCSIJFDV";
jvm *jvm_new(void) {
    jvm *vm = kzalloc(sizeof *vm); if (!vm) return NULL; static volatile bool never; vm->stop = &never; vm->limit = 64u << 20; vm->gc_at = 8u << 20; vm->refq_slot = -1; vm->ref_slot = -1;
    for (int i = 0; i < 9; i++) { jclass *c = kzalloc(sizeof *c); char d[2] = { PK[i], 0 }; c->vm = vm; c->desc = sym(vm, d, 1); c->prim = PK[i]; c->state = CS_READY; c->flags = ACC_PUBLIC | ACC_FINAL | ACC_ABSTRACT; vm->prims[i] = c; } return vm;
}
/* the classes everything else depends on; returns the VM with its first thread attached, or NULL */
jvm *jvm_boot(const u8 **dex, const u32 *len, int n, u32 heap) {
    nat_core_init(); jvm *vm = jvm_new(); if (!vm) return NULL; vm->limit = heap; for (int i = 0; i < n; i++) if (!dex_add(vm, dex[i], len[i], false)) { kprintf("apk: bad dex %d\n", i); return NULL; }
    jthread *t = thread_attach(vm, "main", 128 << 10); vm->c_Object = cls(t, "java/lang/Object"); vm->c_Class = cls(t, "java/lang/Class"); if (!vm->c_Object || !vm->c_Class) return NULL;
    for (jclass *c = vm->all; c; c = c->next) c->cls = vm->c_Class; for (int i = 0; i < 9; i++) vm->prims[i]->cls = vm->c_Class;
    vm->c_String = cls(t, "java/lang/String"); vm->c_chars = class_get(t, "[C"); vm->c_bytes = class_get(t, "[B"); vm->c_ints = class_get(t, "[I"); vm->c_objs = class_get(t, "[Ljava/lang/Object;"); vm->c_strs = class_get(t, "[Ljava/lang/String;"); vm->c_Throwable = cls(t, "java/lang/Throwable"); vm->c_Reference = cls(t, "java/lang/ref/Reference");
    jfield *f = field_find(vm->c_Reference, "referent", NULL), *q = field_find(vm->c_Reference, "queue", NULL); vm->ref_slot = f ? (int)f->slot : -1; vm->refq_slot = q ? (int)q->slot : -1;
    if (!class_ready(t, vm->c_Object) || !class_ready(t, vm->c_Class) || !class_ready(t, vm->c_String) || !class_ready(t, vm->c_Throwable)) return NULL; return vm;
}
void jvm_free(jvm *vm) {
    heap_free_all(vm); for (jclass *c = vm->all, *n; c; c = n) { n = c->next; if (c->elem) { c->vt = NULL; } kfree(c->ifs); kfree(c->m); kfree(c->vt); kfree(c->f); kfree(c->st); kfree(c->refs); kfree(c->srefs); kfree(c); }
    for (int i = 0; i < 9; i++) kfree(vm->prims[i]); for (int i = 0; i < vm->ndex; i++) { dex_t *d = vm->dex[i]; kfree(d->sym); kfree(d->sig); kfree(d->str); kfree(d->cls); kfree(d->meth); kfree(d->fld); kfree(d->hash); kfree(d); }
    for (u32 i = 0; i < vm->symcap; i++) kfree((void *)vm->symt[i]); kfree(vm->symt); kfree(vm->ct); kfree(vm);
}
