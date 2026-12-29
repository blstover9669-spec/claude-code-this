/* What third-party code expects from a C library, besides string.c and math.c. */
#include "k.h"
void *memchr(const void *s, int c, size_t n) { for (const u8 *p = s; n; n--, p++) if (*p == (u8)c) return (void *)p; return NULL; }
u64 time_ms(void) {                                       /* the clock chip only counts seconds: it sets the start, our own timer does the rest */
    static u64 base, last; static u32 seen; u32 m = now_ms(); if (!base || m - seen > 60000) { u64 t = (u64)time_unix() * 1000; i64 d = (i64)(t - (base + m)); if (!base || d > 1500 || d < -1500) base = t - m; seen = m; } u64 v = base + m; if (v < last && last - v < 3600000) v = last; last = v; return v;
}
struct tv { long long s; long us; }; int gettimeofday(struct tv *t, void *z) { (void)z; u64 v = time_ms(); t->s = (long long)(v / 1000); t->us = (long)(v % 1000 * 1000); return 0; }
struct ts { long long s; long ns; }; int clock_gettime(int k, struct ts *t) { if (k) { u64 u = now_us(); t->s = (long long)(u / 1000000); t->ns = (long)(u % 1000000 * 1000); } else { u64 v = time_ms(); t->s = (long long)(v / 1000); t->ns = (long)(v % 1000 * 1000000); } return 0; }
void abort(void) { kprintf("%s gave up\n", thread_cur()->name); if (thread_cur()->prio == PRIO_UI) panic("abort"); thread_exit(); }                  /* costs the thread that asked for it, not the phone */
