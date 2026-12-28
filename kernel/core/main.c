/* Kernel entry: take over from GRUB, bring up the hardware, then hand control to the boot flow. */
#include "k.h"
#include "../drv/drv.h"
#include "../fs/fs.h"
#include "../gfx/gfx.h"

mbinfo_t g_mb;
const char *g_cmdline = "";
u8 *g_sysimg; u32 g_sysimg_len;
extern u8 _kernel_start[], _kernel_end[];
extern void boot_flow(void) __attribute__((noreturn));

typedef struct { u32 size; u64 addr, len; u32 type; } PACKED mmap_t;
typedef struct { u32 a, b; } range_t;

static void mem_init(void) {
    static char cmd[256]; static mmap_t map[128]; int nm = 0; range_t rs[8]; int nr = 0;
    rs[nr++] = (range_t){ (u32)_kernel_start, (u32)_kernel_end };
    if (g_mb.flags & 4) { strlcpy(cmd, (const char *)g_mb.cmdline, sizeof cmd); g_cmdline = cmd; }
    if (g_mb.flags & 8) for (u32 i = 0; i < g_mb.mods_count && nr < 8; i++) {
        mbmod_t *m = (mbmod_t *)g_mb.mods_addr + i;
        if (!g_sysimg) { g_sysimg = (u8 *)m->start; g_sysimg_len = m->end - m->start; }
        rs[nr++] = (range_t){ m->start, m->end };
    }
    if (g_mb.flags & 64) for (u32 o = 0; o < g_mb.mmap_length && nm < 128;) { mmap_t *e = (mmap_t *)(g_mb.mmap_addr + o); map[nm++] = *e; o += e->size + 4; }
    else { map[0] = (mmap_t){ 20, 0x100000, (u64)g_mb.mem_upper * 1024, 1 }; nm = 1; }
    /* everything still needed from low memory has been copied; hand all free RAM above 1 MiB to the heap */
    for (int i = 0; i < nm; i++) {
        if (map[i].type != 1 || map[i].addr >= 0xFFFFF000ull) continue;
        u64 end = MIN(map[i].addr + map[i].len, 0xFFFFF000ull); u32 a = (u32)MAX(map[i].addr, 0x100000ull), b = (u32)end;
        while (a < b) {
            u32 stop = b, next = b;
            for (int k = 0; k < nr; k++) { if (rs[k].a <= a && rs[k].b > a) { stop = a; next = ALIGN_UP(rs[k].b, 16u); break; } if (rs[k].a > a && rs[k].a < stop) { stop = rs[k].a; next = stop; } }
            if (stop > a) heap_add((void *)a, stop - a);
            if (next <= a) break;
            a = next;
        }
    }
    kprintf("memory: %u MB for the heap, system image %u KB\n", kmem_total() >> 20, g_sysimg_len >> 10);
}
void kmain(u32 magic, mbinfo_t *mb) {
    g_mb = *mb;
    if (magic != 0x2BADB002) g_mb.flags = 0;
    cpu_init();
    kprintf("\n%s %s kernel\n", OS_NAME, OS_VERSION);
    mem_init();
    sched_init();
    pci_init(); power_init(); video_init();
    raw_init(); video_canvas(480, 800);                      /* phone-shaped screen, still nothing loaded */
    __asm__ volatile("sti");
    boot_flow();
}
