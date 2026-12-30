/* Preemptive priority round-robin threads plus sleep, wait queues and mutexes. */
#include "k.h"

#define CANARY 0xC0DEF00Du
#define FRESH  0x57ACF4E5u                    /* what a stack holds where nothing has been yet */
extern u8 boot_stack[], boot_stack_top[];
static thread_t *cur, *list;
static thread_t idle_t, main_t;
static u8 idle_stack[8192] __attribute__((aligned(16)));
static u8 *reap_stack[8]; static thread_t *reap_t[8]; static int nreap;
static bool started;

thread_t *thread_cur(void) { return cur; }

static void make_frame(thread_t *t, void (*entry)(void)) {
    u32 *sp = (u32 *)(((u32)t->stack + t->stack_size) & ~15u);
    sp -= 4;                                     /* entry sees esp % 16 == 12, as after a call */
    *--sp = 0;
    regs_t *r = (regs_t *)((u8 *)sp - sizeof(regs_t)); memset(r, 0, sizeof *r);
    r->eip = (u32)entry; r->cs = 8; r->eflags = 0x202;
    u8 *f = (u8 *)(((u32)r - 512) & ~15u); memset(f, 0, 512);
    *(u16 *)f = 0x37F; *(u32 *)(f + 24) = 0x1F80;
    f -= 16; *(regs_t **)f = r; t->frame = f;
    *(u32 *)t->stack = CANARY;
}
static void thread_entry(void) { cur->fn(cur->arg); thread_exit(); }
static void idle_fn(void *a) { (void)a; for (;;) __asm__ volatile("sti; hlt"); }

void sched_init(void) {
    main_t.name = "ui"; main_t.prio = PRIO_UI; main_t.state = T_READY; cur = list = &main_t; main_t.stack = boot_stack; main_t.stack_size = (u32)(boot_stack_top - boot_stack); { u32 here; memset32((u32 *)boot_stack, FRESH, ((u32)&here - 512 - (u32)boot_stack) / 4); } *(u32 *)boot_stack = CANARY;
    idle_t.name = "idle"; idle_t.prio = PRIO_IDLE; idle_t.stack = idle_stack; idle_t.stack_size = sizeof idle_stack; idle_t.fn = idle_fn;
    make_frame(&idle_t, thread_entry); idle_t.next = NULL; main_t.next = &idle_t;
    started = true;
}
static void reap(void) {
    for (;;) {
        u32 f = irq_save();
        if (!nreap) { irq_restore(f); return; }
        nreap--; u8 *s = reap_stack[nreap]; thread_t *t = reap_t[nreap];
        irq_restore(f);
        kfree(s); kfree(t);
    }
}
thread_t *thread_new(const char *name, void (*fn)(void *), void *arg, int prio, u32 stack) {
    reap();
    thread_t *t = kzalloc(sizeof *t); u8 *s = kmalloc(stack);
    if (!t || !s) { kfree(t); kfree(s); return NULL; }
    t->name = name; t->fn = fn; t->arg = arg; t->prio = prio; t->stack = s; t->stack_size = stack; memset32((u32 *)s, FRESH, stack / 4);
    make_frame(t, thread_entry);
    u32 f = irq_save(); t->next = list->next; list->next = t; irq_restore(f);
    return t;
}
void yield(void) { __asm__ volatile("int $0x30" ::: "memory"); }
void thread_exit(void) {
    __asm__ volatile("cli");
    cur->state = T_DEAD;
    wake(cur);
    yield();
    for (;;) {}
}
/* How much of its stack a thread has ever used; the log shows how much room is left. */
u32 stack_used(const thread_t *t) { const u32 *p = (const u32 *)t->stack, *e = p + t->stack_size / 4; if (!p) return 0; for (p++; p < e && *p == FRESH; p++) { } return (u32)(e - p) * 4; }
void stacks_print(void) { u32 f = irq_save(); thread_t *t = list; char b[400]; int n = 0; for (; t && n < 340; t = t->next) if (t->stack_size > 8192) n += snprintf(b + n, sizeof b - n, " %s %u/%u", t->name, stack_used(t) >> 10, t->stack_size >> 10); irq_restore(f); kprintf("stacks (KB):%s\n", n ? b : ""); }
/* Pick the next thread: best priority, round-robin among equals. */
void *sched_switch(regs_t *r, void *frame, bool tick) {
    if (!started) return frame;
    cur->frame = frame;
    if (cur->stack && *(u32 *)cur->stack != CANARY) panic("stack overflow in thread %s", cur->name);
    static int slice; bool pick = r->num == 48;
    if (tick) {
        cur->run_ms++;
        for (thread_t *t = list; t; t = t->next)
            if (t->state == T_SLEEP && t->timed && (i32)(g_ms - t->wake_at) >= 0) { t->state = T_READY; t->timed_out = true; t->wait_obj = NULL; }
        if (++slice >= 5) pick = true;
    }
    int best = -1; for (thread_t *t = list; t; t = t->next) if (t->state == T_READY && t->prio > best) best = t->prio;
    if (!pick && cur->state == T_READY && best <= cur->prio) return frame;
    slice = 0;
    thread_t *n = cur, *prev = cur;
    do { n = n->next ? n->next : list; } while (!(n->state == T_READY && n->prio == best) && n != prev);
    if (prev->state == T_DEAD) {                 /* unlink; memory is freed later, off this stack */
        for (thread_t **p = &list; *p; p = &(*p)->next) if (*p == prev) { *p = prev->next; break; }
        if (nreap < 8) { reap_stack[nreap] = prev->stack; reap_t[nreap++] = prev; }
    }
    cur = n;
    return n->frame;
}
bool wait_on(const void *obj, u32 ms) {
    u32 f = irq_save();
    cur->wait_obj = obj; cur->timed = ms != 0; cur->wake_at = g_ms + ms; cur->timed_out = false; cur->state = T_SLEEP;
    yield();
    bool ok = !cur->timed_out;
    irq_restore(f);
    return ok;
}
void wake(const void *obj) {
    u32 f = irq_save();
    for (thread_t *t = list; t; t = t->next) if (t->state == T_SLEEP && t->wait_obj == obj) { t->state = T_READY; t->wait_obj = NULL; }
    irq_restore(f);
}
void sleep_ms(u32 ms) {
    if (!started) { u32 t = g_ms; while (g_ms - t < ms) __asm__ volatile("hlt"); return; }
    static const char never = 0; wait_on(&never, ms ? ms : 1);
}
void mutex_lock(mutex_t *m) {
    u32 f = irq_save();
    if (m->owner == cur) { m->depth++; irq_restore(f); return; }
    while (m->owner) wait_on(m, 0);
    m->owner = cur; m->depth = 1;
    irq_restore(f);
}
bool mutex_trylock(mutex_t *m) {
    u32 f = irq_save(); bool ok = !m->owner || m->owner == cur;
    if (ok) { m->owner = cur; m->depth++; }
    irq_restore(f); return ok;
}
void mutex_unlock(mutex_t *m) {
    u32 f = irq_save();
    KASSERT(m->owner == cur);
    if (--m->depth == 0) { m->owner = NULL; wake(m); }
    irq_restore(f);
}
bool cond_wait(const void *obj, mutex_t *m, u32 ms) {
    u32 f = irq_save();
    int d = m->depth; m->depth = 0; m->owner = NULL; wake(m);
    bool ok = wait_on(obj, ms);
    while (m->owner) wait_on(m, 0);
    m->owner = cur; m->depth = d;
    irq_restore(f);
    return ok;
}
/* A CPU fault inside an app thread kills that app, never the system. */
void (*g_app_fault)(void *app);
static void __attribute__((force_align_arg_pointer)) fault_exit(void) { __asm__ volatile("sti"); if (g_app_fault) g_app_fault(cur->app); thread_exit(); }
bool fault_kill_thread(regs_t *r) {
    if (!cur || !cur->app || !g_app_fault || r->num == 8 || r->num == 2 || r->num == 18) return false;
    r->eip = (u32)fault_exit;
    return true;
}
