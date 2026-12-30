/* Runs the APK engine as an ordinary Linux program, for quick testing and debugging.
 * It provides the few kernel services the engine needs: memory, cooperative threads, time and files. */
#define _GNU_SOURCE
#include <ucontext.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <malloc.h>
#include "../../kernel/apk/vm.h"
#undef printf
extern int printf(const char *, ...); extern int fflush(FILE *);
volatile u32 g_ms; char g_klog[1]; int g_klog_len;
static u64 ns(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (u64)t.tv_sec * 1000000000ull + t.tv_nsec; } static u64 t0;
static void tick(void) { g_ms = (u32)((ns() - t0) / 1000000); } u64 now_us(void) { return (ns() - t0) / 1000; }
void kprintf(const char *f, ...) { char b[1200]; va_list ap; va_start(ap, f); vsnprintf(b, sizeof b, f, ap); va_end(ap); fputs(b, stdout); fflush(stdout); }
void panic(const char *f, ...) { char b[600]; va_list ap; va_start(ap, f); vsnprintf(b, sizeof b, f, ap); va_end(ap); fprintf(stderr, "PANIC %s\n", b); abort(); }
void *kmalloc(size_t n) { return memalign(16, n ? n : 1); } void *kzalloc(size_t n) { void *p = kmalloc(n); if (p) memset(p, 0, n); return p; } void kfree(void *p) { free(p); }
void *krealloc(void *p, size_t n) { if (!p) return kmalloc(n); size_t o = malloc_usable_size(p); void *q = kmalloc(n); memcpy(q, p, o < n ? o : n); free(p); return q; }
char *kstrndup(const char *s, size_t n) { char *p = kmalloc(n + 1); memcpy(p, s, n); p[n] = 0; return p; } char *kstrdup(const char *s) { return kstrndup(s, strlen(s)); } size_t kmem_free(void) { return 512u << 20; } size_t kmem_total(void) { return 512u << 20; }
u32 time_unix(void) { return (u32)time(NULL); } void rtc_now(datetime_t *d) { memset(d, 0, sizeof *d); }
/* cooperative threads */
typedef struct ht { thread_t t; ucontext_t c; struct ht *nx; } ht_t; static ht_t mainh, *hl, *hc;
thread_t *thread_cur(void) { return &hc->t; }
void stacks_print(void) { }
void yield(void) { tick(); ht_t *o = hc, *n = o; for (;;) { for (int i = 0; i < 1000; i++) { n = n->nx ? n->nx : hl; if (n->t.state == T_SLEEP && n->t.timed && (i32)(g_ms - n->t.wake_at) >= 0) { n->t.state = T_READY; n->t.timed_out = true; } if (n->t.state == T_READY) goto go; } struct timespec w = { 0, 300000 }; nanosleep(&w, NULL); tick(); } go: if (n == o) return; hc = n; swapcontext(&o->c, &n->c); }
static void tmain(void) { hc->t.fn(hc->t.arg); thread_exit(); } void thread_exit(void) { hc->t.state = T_DEAD; for (;;) yield(); }
thread_t *thread_new(const char *nm, void (*fn)(void *), void *a, int prio, u32 st) { ht_t *h = kzalloc(sizeof *h); st *= 4; h->t.name = nm; h->t.fn = fn; h->t.arg = a; h->t.stack = kmalloc(st); h->t.stack_size = st; getcontext(&h->c); h->c.uc_stack.ss_sp = h->t.stack; h->c.uc_stack.ss_size = st; makecontext(&h->c, tmain, 0); h->nx = hl->nx; hl->nx = h; return &h->t; }
bool wait_on(const void *o, u32 ms) { thread_t *t = &hc->t; tick(); t->wait_obj = o; t->timed = ms != 0; t->wake_at = g_ms + ms; t->timed_out = false; t->state = T_SLEEP; yield(); return !t->timed_out; } void wake(const void *o) { for (ht_t *h = hl; h; h = h->nx) if (h->t.state == T_SLEEP && h->t.wait_obj == o) h->t.state = T_READY; } void sleep_ms(u32 ms) { static char c; wait_on(&c, ms ? ms : 1); }
void mutex_lock(mutex_t *m) { if (m->owner == &hc->t) { m->depth++; return; } while (m->owner) wait_on(m, 0); m->owner = &hc->t; m->depth = 1; } void mutex_unlock(mutex_t *m) { if (--m->depth == 0) { m->owner = NULL; wake(m); } } bool mutex_trylock(mutex_t *m) { if (m->owner && m->owner != &hc->t) return false; m->owner = &hc->t; m->depth++; return true; }
void host_init(void) { t0 = ns() - 100000000000ull; tick();        /* a phone has been up for a while when an app starts; Android treats message time 0 specially */ hl = hc = &mainh; mainh.t.name = "main"; mainh.t.state = T_READY; mainh.t.stack = (u8 *)__builtin_frame_address(0) - (4 << 20); mainh.t.stack_size = (4 << 20) + 4096; }
u8 *host_file(const char *p, u32 *n) { FILE *f = fopen(p, "rb"); if (!f) return NULL; fseek(f, 0, SEEK_END); *n = (u32)ftell(f); rewind(f); u8 *b = kmalloc(*n + 1); if (fread(b, 1, *n, f) != *n) return NULL; b[*n] = 0; fclose(f); return b; }
/* the sound card: blocks leave at the speed of a real one; with SND_OUT=file.raw they are also written there (48 kHz, stereo, 16 bit) */
char card_irq; static short sb[1024]; static u32 sq, st0; static FILE *sf; bool card_init(void) { char *n = getenv("SND_OUT"); if (n) sf = fopen(n, "wb"); return true; }
bool card_room(void) { if (!sq) st0 = g_ms; return (i32)(sq * 512 - (g_ms - st0) * 48) < 5 * 512; } i16 *card_block(void) { return sb; } void card_queue(void) { sq++; if (sf) { fwrite(sb, 4, 512, sf); fflush(sf); } } void card_stop(void) { sq = 0; }
bool key_down(int k) { return false; }
