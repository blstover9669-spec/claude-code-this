/* Kernel heap: TLSF (two-level segregated fit). O(1) allocate and free, 16-byte aligned. */
#include "k.h"

typedef struct block {
    struct block *prev_phys;
    u32 size;                                   /* payload bytes; bit 0 = this block is free */
    u32 magic, pad;
    struct block *next, *prev;                  /* free list links, inside the payload */
} block_t;
#define HDR 16u
#define MINP 16u
#define MAGIC_USED 0x5AFE5AFEu
#define MAGIC_FREE 0xF4EEF4EEu
#define SLN 16
#define FLN 26
static u32 fl_map, sl_map[FLN];
static block_t *bins[FLN][SLN];
static size_t mem_total, mem_free;

static inline int msb(u32 v) { return 31 - __builtin_clz(v); }
static inline u32 bsize(block_t *b) { return b->size & ~1u; }
static inline block_t *bnext(block_t *b) { return (block_t *)((u8 *)b + HDR + bsize(b)); }
static void map_size(u32 s, int *f, int *l) {
    if (s < 256) { *f = 0; *l = s / 16; }
    else { int m = msb(s); *f = m - 7; *l = (int)(s >> (m - 4)) - 16; }
}
static void ins(block_t *b) {
    int f, l; map_size(bsize(b), &f, &l);
    b->size |= 1; b->magic = MAGIC_FREE; b->prev = NULL; b->next = bins[f][l];
    if (b->next) b->next->prev = b;
    bins[f][l] = b; fl_map |= 1u << f; sl_map[f] |= 1u << l; mem_free += bsize(b);
}
static void rem(block_t *b) {
    int f, l; map_size(bsize(b), &f, &l);
    if (b->next) b->next->prev = b->prev;
    if (b->prev) b->prev->next = b->next; else if (!(bins[f][l] = b->next)) { sl_map[f] &= ~(1u << l); if (!sl_map[f]) fl_map &= ~(1u << f); }
    b->size &= ~1u; b->magic = MAGIC_USED; mem_free -= bsize(b);
}
void heap_add(void *mem, size_t n) {
    u32 a = ALIGN_UP((u32)mem, 16u); n = (n - (a - (u32)mem)) & ~15u;
    if (n < 4096) return;
    block_t *b = (block_t *)a, *end;
    b->prev_phys = NULL; b->size = n - 2 * HDR;
    end = bnext(b); end->prev_phys = b; end->size = 0; end->magic = MAGIC_USED;
    mem_total += bsize(b); ins(b);
}
void *kmalloc(size_t n) {
    if (n > 0x7FFFFFF0u) return NULL;
    n = MAX(ALIGN_UP(n, 16u), MINP);
    u32 want = n; if (want >= 256) want += (1u << (msb(want) - 4)) - 1;
    int f, l; map_size(want, &f, &l);
    u32 fl = irq_save();
    u32 m = f < FLN ? sl_map[f] & (~0u << l) : 0;
    if (!m) { u32 fm = f + 1 < FLN ? fl_map & (~0u << (f + 1)) : 0; if (!fm) { irq_restore(fl); return NULL; } f = __builtin_ctz(fm); m = sl_map[f]; }
    block_t *b = bins[f][__builtin_ctz(m)];
    if (b->magic != MAGIC_FREE) panic("heap: free list damaged at %p", (void *)b);
    rem(b);
    if (bsize(b) >= n + HDR + MINP) {
        u32 rest = bsize(b) - n - HDR;
        b->size = n;
        block_t *r = bnext(b); r->prev_phys = b; r->size = rest; bnext(r)->prev_phys = r; ins(r);
    }
    irq_restore(fl);
    return (u8 *)b + HDR;
}
void kfree(void *p) {
    if (!p) return;
    block_t *b = (block_t *)((u8 *)p - HDR);
    u32 fl = irq_save();
    if (b->magic != MAGIC_USED || (b->size & 1)) panic("heap: bad free of %p (magic %x)", p, b->magic);
    block_t *n = bnext(b);
    if (n->size & 1) { rem(n); b->size += HDR + bsize(n); bnext(b)->prev_phys = b; }
    if (b->prev_phys && (b->prev_phys->size & 1)) { block_t *q = b->prev_phys; rem(q); q->size += HDR + bsize(b); b = q; bnext(b)->prev_phys = b; }
    ins(b);
    irq_restore(fl);
}
void *kzalloc(size_t n) { void *p = kmalloc(n); if (p) memset(p, 0, n); return p; }
void *krealloc(void *p, size_t n) {
    if (!p) return kmalloc(n);
    block_t *b = (block_t *)((u8 *)p - HDR);
    if (b->magic != MAGIC_USED) panic("heap: bad realloc of %p", p);
    u32 old = bsize(b);
    if (n <= old && n + 64 > old / 2) return p;
    void *q = kmalloc(n); if (!q) return NULL;
    memcpy(q, p, MIN(n, old)); kfree(p);
    return q;
}
char *kstrndup(const char *s, size_t n) { char *p = kmalloc(n + 1); if (p) { memcpy(p, s, n); p[n] = 0; } return p; }
char *kstrdup(const char *s) { return kstrndup(s, strlen(s)); }
void *kmalloc_aligned(size_t n, size_t al) { u8 *p = kzalloc(n + al); return p ? (void *)ALIGN_UP((u32)p, al) : NULL; }
size_t kmem_free(void) { return mem_free; }
size_t kmem_total(void) { return mem_total; }
