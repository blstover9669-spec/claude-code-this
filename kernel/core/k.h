/* SansasOS kernel - core definitions shared by every module. */
#pragma once
#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>
#include <stdarg.h>

typedef uint8_t u8;   typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
typedef int8_t  i8;   typedef int16_t  i16; typedef int32_t  i32; typedef int64_t  i64;

#define OS_NAME      "SansasOS"
#define OS_VERSION   "0.0.1.0"
#define OS_BUILD     5            /* bumped for every system image; drives "Updating" */

#define ARRAY_LEN(a) ((int)(sizeof(a) / sizeof((a)[0])))
#define MIN(a, b)    ((a) < (b) ? (a) : (b))
#define MAX(a, b)    ((a) > (b) ? (a) : (b))
#define CLAMP(v, lo, hi) ((v) < (lo) ? (lo) : (v) > (hi) ? (hi) : (v))
#define ALIGN_UP(v, a) (((v) + (a) - 1) & ~((a) - 1))
#define PACKED       __attribute__((packed))
#define PRINTF(a, b) __attribute__((format(printf, a, b)))

/* ---- port I/O and CPU helpers ---- */
static inline void outb(u16 p, u8 v)  { __asm__ volatile("outb %0,%1" :: "a"(v), "Nd"(p)); }
static inline void outw(u16 p, u16 v) { __asm__ volatile("outw %0,%1" :: "a"(v), "Nd"(p)); }
static inline void outl(u16 p, u32 v) { __asm__ volatile("outl %0,%1" :: "a"(v), "Nd"(p)); }
#ifdef HOST
static inline u8  inb(u16 p) { (void)p; return 0xFF; }
#else
static inline u8  inb(u16 p) { u8 v;  __asm__ volatile("inb %1,%0"  : "=a"(v) : "Nd"(p)); return v; }
#endif
static inline u16 inw(u16 p) { u16 v; __asm__ volatile("inw %1,%0"  : "=a"(v) : "Nd"(p)); return v; }
static inline u32 inl(u16 p) { u32 v; __asm__ volatile("inl %1,%0"  : "=a"(v) : "Nd"(p)); return v; }
static inline void insw(u16 p, void *b, u32 n)        { __asm__ volatile("cld; rep insw"  : "+D"(b), "+c"(n) : "d"(p) : "memory"); }
static inline void outsw(u16 p, const void *b, u32 n) { __asm__ volatile("cld; rep outsw" : "+S"(b), "+c"(n) : "d"(p) : "memory"); }
static inline void io_wait(void) { outb(0x80, 0); }
static inline u64 rdtsc(void) { u64 v; __asm__ volatile("rdtsc" : "=A"(v)); return v; }
#ifdef HOST                          /* tools/host: the APK engine as a Linux program */
static inline u32 irq_save(void) { return 0; }
static inline void irq_restore(u32 f) { (void)f; }
#else
static inline u32 irq_save(void) { u32 f; __asm__ volatile("pushfl; popl %0; cli" : "=r"(f) :: "memory"); return f; }
static inline void irq_restore(u32 f) { __asm__ volatile("pushl %0; popfl" :: "r"(f) : "memory", "cc"); }
#endif
static inline void cpuid(u32 leaf, u32 *a, u32 *b, u32 *c, u32 *d) {
    __asm__ volatile("cpuid" : "=a"(*a), "=b"(*b), "=c"(*c), "=d"(*d) : "a"(leaf), "c"(0));
}
#define barrier() __asm__ volatile("" ::: "memory")
#define mfence()  __asm__ volatile("mfence" ::: "memory")

/* ---- string.c ---- */
void  *memcpy(void *d, const void *s, size_t n);
void  *memmove(void *d, const void *s, size_t n);
void  *memset(void *d, int c, size_t n);
int    memcmp(const void *a, const void *b, size_t n);
void   memset32(u32 *d, u32 v, size_t n);
size_t strlen(const char *s);
int    strcmp(const char *a, const char *b);
int    strncmp(const char *a, const char *b, size_t n);
int    stricmp(const char *a, const char *b);
int    strnicmp(const char *a, const char *b, size_t n);
char  *strchr(const char *s, int c);
static inline char *memchr_(const char *s, int c, int n) { for (; n > 0; n--, s++) if (*s == (char)c) return (char *)s; return NULL; }
char  *strrchr(const char *s, int c);
char  *strstr(const char *h, const char *n);
char  *stristr(const char *h, const char *n);
size_t strcspn(const char *s, const char *set);
void   qsort(void *base, size_t n, size_t size, int (*cmp)(const void *, const void *));   /* heapsort: no recursion, no extra memory */
size_t strlcpy(char *d, const char *s, size_t n);
size_t strlcat(char *d, const char *s, size_t n);
bool   str_ends(const char *s, const char *suffix);       /* case-insensitive */
bool   str_starts(const char *s, const char *prefix);
int    atoi(const char *s);
double strtod(const char *s, char **end);
int    vsnprintf(char *b, size_t n, const char *f, va_list ap);
int    snprintf(char *b, size_t n, const char *f, ...) PRINTF(3, 4);
int    fmt_double(char *b, size_t n, double v);           /* shortest text that round-trips */
int    fmt_fixed(char *b, size_t n, double v, int decimals);
int    utf8_next(const char **s, const char *end);        /* decode one code point, advance */
int    utf8_put(char *b, u32 cp);                         /* encode, returns byte count */
int    utf8_prev(const char *s, int pos);                 /* start index of the char before pos */

/* growable string */
typedef struct { char *s; int len, cap; } str_t;
void str_putn(str_t *b, const char *s, int n);
void str_puts(str_t *b, const char *s);
void str_putc(str_t *b, char c);
void str_printf(str_t *b, const char *f, ...) PRINTF(2, 3);
void str_free(str_t *b);

/* ---- math.c ---- */
double sin(double), cos(double), tan(double), atan(double), atan2(double, double), asin(double), acos(double);
double sqrt(double), exp(double), log(double), log10(double), pow(double, double), fmod(double, double);
double floor(double), ceil(double), fabs(double), round(double), trunc(double), cbrt(double), hypot(double, double);
double sinh(double), cosh(double), tanh(double), rint(double), log2(double), log1p(double), expm1(double), asinh(double), acosh(double), atanh(double), modf(double, double *);
static inline float sqrtf(float v) { __asm__("sqrtss %0,%0" : "+x"(v)); return v; }
static inline float fabsf(float v) { return __builtin_fabsf(v); }
float floorf(float), ceilf(float), sinf(float), cosf(float), atan2f(float, float), fmodf(float, float), powf(float, float), roundf(float);
#define M_PI 3.14159265358979323846

/* ---- log / panic ---- */
void kprintf(const char *f, ...) PRINTF(1, 2);            /* serial log */
void panic(const char *f, ...) PRINTF(1, 2) __attribute__((noreturn));
#define KASSERT(c) do { if (!(c)) panic("assert %s (%s:%d)", #c, __FILE__, __LINE__); } while (0)
extern char g_klog[]; extern int g_klog_len;              /* ring of recent log text */

/* ---- heap (TLSF) ---- */
void   heap_add(void *mem, size_t n);
void  *kmalloc(size_t n);                                 /* NULL when memory is exhausted */
void  *kzalloc(size_t n);
void  *krealloc(void *p, size_t n);
void   kfree(void *p);
char  *kstrdup(const char *s);
char  *kstrndup(const char *s, size_t n);
void  *kmalloc_aligned(size_t n, size_t align);           /* never freed: driver tables */
size_t kmem_free(void), kmem_total(void);

/* ---- interrupts, time ---- */
typedef struct { u32 edi, esi, ebp, esp, ebx, edx, ecx, eax, num, err, eip, cs, eflags; } regs_t;
typedef void (*irq_fn)(void *arg);
void cpu_init(void);
void irq_install(int irq, irq_fn fn, void *arg);          /* several handlers may share a line */
void cpu_map_wc(u32 phys, u32 size);                      /* write-combining for the framebuffer */
typedef struct { u32 eax, ebx, ecx, edx, esi, edi, ebp; u16 es, ds; } rm_t;
void bios_int10(rm_t *r);                                /* video BIOS call through real mode; only on BIOS machines */
extern volatile u32 g_ms;                                 /* milliseconds since boot */
static inline u32 now_ms(void) { return g_ms; }
u64  now_us(void);
typedef struct { int year, month, day, hour, min, sec, wday; } datetime_t;
void rtc_now(datetime_t *dt);
u32  time_unix(void);                                     /* seconds since 1970, from the RTC */
u64  time_ms(void);                                       /* the same in milliseconds, never stepping back */
void unix_to_date(u32 t, datetime_t *dt);

/* ---- threads ---- */
typedef struct thread {
    void *frame;                /* saved interrupt frame */
    u8   *stack; u32 stack_size;
    int   state;                /* T_* */
    int   prio;                 /* bigger runs first */
    u32   wake_at; bool timed, timed_out;
    const void *wait_obj;
    volatile bool kill;         /* polled by the app runtimes */
    void *app;                  /* owning app instance, NULL for kernel threads */
    void *user;                 /* runtime private data */
    const char *name;
    struct thread *next;
    void (*fn)(void *); void *arg;
    u32   run_ms;
} thread_t;
enum { T_READY, T_SLEEP, T_DEAD };
enum { PRIO_IDLE = 0, PRIO_APP = 2, PRIO_WORK = 3, PRIO_UI = 5, PRIO_NET = 6 };

void      sched_init(void);
u32 stack_used(const thread_t *t); void stacks_print(void);
thread_t *thread_new(const char *name, void (*fn)(void *), void *arg, int prio, u32 stack);
thread_t *thread_cur(void);
void      thread_exit(void) __attribute__((noreturn));
void      yield(void);
void      sleep_ms(u32 ms);
bool      wait_on(const void *obj, u32 timeout_ms);       /* 0 = forever; false on timeout */
void      wake(const void *obj);

typedef struct { thread_t *owner; int depth; } mutex_t;   /* recursive */
void mutex_lock(mutex_t *m);
bool mutex_trylock(mutex_t *m);
void mutex_unlock(mutex_t *m);
bool cond_wait(const void *obj, mutex_t *m, u32 timeout_ms);

/* ---- multiboot handoff ---- */
typedef struct {
    u32 flags, mem_lower, mem_upper, boot_device, cmdline, mods_count, mods_addr, syms[4];
    u32 mmap_length, mmap_addr, drives_length, drives_addr, config_table, boot_loader_name, apm_table;
    u32 vbe_control_info, vbe_mode_info; u16 vbe_mode, vbe_iface_seg, vbe_iface_off, vbe_iface_len;
    u64 fb_addr; u32 fb_pitch, fb_width, fb_height; u8 fb_bpp, fb_type; u8 color_info[6];
} PACKED mbinfo_t;
typedef struct { u32 start, end, cmdline, pad; } mbmod_t;
extern mbinfo_t g_mb;
extern const char *g_cmdline;
extern u8 *g_sysimg; extern u32 g_sysimg_len;             /* pristine system image from the ISO */

/* ---- misc ---- */
u32  crc32(u32 crc, const void *data, size_t n);
void sha256(const void *data, size_t n, u8 out[32]);
typedef struct { u32 h[8]; u64 len; u8 buf[64]; u32 fill; } sha256_t;
void sha256_init(sha256_t *s);
void sha256_update(sha256_t *s, const void *data, size_t n);
void sha256_final(sha256_t *s, u8 out[32]);
void sha1(const void *data, size_t n, u8 out[20]);
int  inflate_raw(const u8 *in, u32 in_len, u8 *out, u32 out_len, u32 *consumed); /* returns bytes written or <0 */
int  inflate_grow(const u8 *in, u32 in_len, u8 **out, u32 max_len);              /* allocates; returns length or <0 */
int  deflate_raw(const u8 *in, u32 in_len, u8 **out);                             /* allocates; returns length or <0 */
u32  rand32(void);                                        /* not for keys */
void rand_seed_mix(u32 v);
void rand_bytes(void *out, size_t n);                     /* hardware RNG when present */
