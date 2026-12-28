/* CPU setup: segments, interrupts, paging, timer, clock, serial log and panic. */
#include "k.h"

/* ---- serial log ---- */
#define COM1 0x3F8
#define KLOG_CAP 16384
char g_klog[KLOG_CAP + 1]; int g_klog_len;
static bool serial_ok;
static void serial_init(void) {
    outb(COM1 + 1, 0); outb(COM1 + 3, 0x80); outb(COM1, 1); outb(COM1 + 1, 0);
    outb(COM1 + 3, 3); outb(COM1 + 2, 0xC7); outb(COM1 + 4, 0x0B);
    serial_ok = inb(COM1 + 5) != 0xFF;
}
static void log_write(const char *s, int n) {
    u32 f = irq_save();
    for (int i = 0; i < n; i++) {
        if (serial_ok) { for (int t = 0; t < 20000 && !(inb(COM1 + 5) & 0x20); t++) {} outb(COM1, (u8)s[i]); }
        if (g_klog_len == KLOG_CAP) { memmove(g_klog, g_klog + KLOG_CAP / 4, KLOG_CAP - KLOG_CAP / 4); g_klog_len -= KLOG_CAP / 4; }
        g_klog[g_klog_len++] = s[i]; g_klog[g_klog_len] = 0;
    }
    irq_restore(f);
}
void kprintf(const char *f, ...) {
    char b[512]; va_list ap; va_start(ap, f); int n = vsnprintf(b, sizeof b, f, ap); va_end(ap);
    log_write(b, MIN(n, (int)sizeof b - 1));
}

/* ---- panic ---- */
extern void panic_screen(const char *msg);      /* ui side; safe without the scheduler */
void panic(const char *f, ...) {
    static int nested;
    __asm__ volatile("cli");
    char b[400]; va_list ap; va_start(ap, f); vsnprintf(b, sizeof b, f, ap); va_end(ap);
    kprintf("\nPANIC: %s\n", b);
    if (!nested++) panic_screen(b);
    for (;;) __asm__ volatile("hlt");
}

/* ---- GDT / IDT ---- */
extern void gdt_load(void *);
extern u32 isr_table[];
static u64 gdt[5] = { 0, 0x00CF9A000000FFFFull, 0x00CF92000000FFFFull, 0x00009A000000FFFFull, 0x000092000000FFFFull };   /* last two: 16-bit, for BIOS calls */
static struct { u16 lim; u32 base; } PACKED gdtr, idtr;
static struct { u16 lo, sel; u8 z, type; u16 hi; } PACKED idt[256];

/* ---- paging: identity map with 4 MiB pages; page 0 stays unmapped to catch NULL ---- */
static u32 pgdir[1024] __attribute__((aligned(4096))), pg0[1024] __attribute__((aligned(4096)));
static bool have_pat;
static void paging_init(void) {
    u32 a, b, c, d; cpuid(1, &a, &b, &c, &d);
    if (!(d & (1 << 3))) panic("CPU has no large pages");
    have_pat = d & (1 << 16);
    if (have_pat) {                              /* PAT slot 4 = write-combining */
        u32 lo, hi; __asm__ volatile("rdmsr" : "=a"(lo), "=d"(hi) : "c"(0x277));
        hi = (hi & ~0xFFu) | 1; __asm__ volatile("wrmsr" :: "a"(lo), "d"(hi), "c"(0x277));
    }
    for (u32 i = 0; i < 1024; i++) { pgdir[i] = i << 22 | 0x83; pg0[i] = i << 12 | 3; }
    pg0[0] = 0; pgdir[0] = (u32)pg0 | 3;
    __asm__ volatile("mov %%cr4,%%eax; or $0x10,%%eax; mov %%eax,%%cr4; mov %0,%%cr3; mov %%cr0,%%eax; or $0x80000000,%%eax; mov %%eax,%%cr0"
                     :: "r"(pgdir) : "eax", "memory");
}
void cpu_map_wc(u32 phys, u32 size) {
    if (!have_pat) return;
    for (u32 p = phys & ~0x3FFFFFu; p < phys + size && p >= (phys & ~0x3FFFFFu); p += 0x400000) pgdir[p >> 22] = p | 0x1083;
    __asm__ volatile("mov %0,%%cr3" :: "r"(pgdir) : "memory");
}

/* ---- interrupts ---- */
#define MAXH 4
static struct { irq_fn fn; void *arg; } handlers[16][MAXH];
volatile u32 g_ms;
extern void *sched_switch(regs_t *r, void *frame, bool tick);
extern bool fault_kill_thread(regs_t *r);
static const char *const exc_name[] = { "divide error", "debug", "NMI", "breakpoint", "overflow", "bounds", "invalid opcode", "no FPU",
    "double fault", "", "invalid TSS", "segment missing", "stack fault", "protection fault", "page fault", "", "x87 error", "alignment",
    "machine check", "SSE error" };

void irq_install(int irq, irq_fn fn, void *arg) {
    u32 f = irq_save();
    for (int i = 0; i < MAXH; i++) if (!handlers[irq][i].fn) { handlers[irq][i].arg = arg; handlers[irq][i].fn = fn; break; }
    if (irq < 8) outb(0x21, inb(0x21) & ~(1 << irq));
    else { outb(0xA1, inb(0xA1) & ~(1 << (irq - 8))); outb(0x21, inb(0x21) & ~4); }
    irq_restore(f);
}
void *isr_dispatch(regs_t *r, void *frame) {
    bool tick = false;
    if (r->num < 32) {
        u32 cr2; __asm__ volatile("mov %%cr2,%0" : "=r"(cr2));
        thread_t *t = thread_cur();
        kprintf("\nFAULT %s err=%x eip=%x addr=%x thread=%s\n eax=%x ebx=%x ecx=%x edx=%x esi=%x edi=%x ebp=%x esp=%x\n stack:",
                r->num < 20 ? exc_name[r->num] : "?", r->err, r->eip, cr2, t ? t->name : "boot",
                r->eax, r->ebx, r->ecx, r->edx, r->esi, r->edi, r->ebp, r->esp);
        u32 *bp = (u32 *)r->ebp;
        for (int i = 0; i < 12 && (u32)bp > 0x100000 && (u32)bp < 0xF0000000u && !((u32)bp & 3); i++) { kprintf(" %x", bp[1]); u32 *nb = (u32 *)bp[0]; if (nb <= bp) break; bp = nb; }
        kprintf("\n");
        if (fault_kill_thread(r)) return frame;
        panic("%s at %x (address %x) in %s", r->num < 20 ? exc_name[r->num] : "fault", r->eip, cr2, t ? t->name : "boot");
    } else if (r->num < 48) {
        int irq = (int)r->num - 32;
        if (irq == 7 || irq == 15) {             /* spurious? */
            u16 port = irq == 7 ? 0x20 : 0xA0; outb(port, 0x0B);
            if (!(inb(port) & 0x80)) { if (irq == 15) outb(0x20, 0x20); return frame; }
        }
        if (irq == 0) { g_ms++; tick = true; }
        else for (int i = 0; i < MAXH && handlers[irq][i].fn; i++) handlers[irq][i].fn(handlers[irq][i].arg);
        if (irq >= 8) outb(0xA0, 0x20);
        outb(0x20, 0x20);
    }
    return sched_switch(r, frame, tick);
}

/* ---- clock ---- */
static u64 tsc0; static u32 tsc_per_us = 1000;
u64 now_us(void) { return (rdtsc() - tsc0) / tsc_per_us; }
static u8 cmos(u8 r) { outb(0x70, r | 0x80); return inb(0x71); }
static int unbcd(int v, bool bcd) { return bcd ? (v >> 4) * 10 + (v & 15) : v; }
void rtc_now(datetime_t *t) {
    static u32 at; static u32 base; static bool have;
    if (!have || now_ms() - at > 60000) {        /* read the chip once a minute, tick in between */
        u32 f = irq_save();
        u8 a[7], b[7]; static const u8 regs[7] = { 0, 2, 4, 7, 8, 9, 0x32 };
        for (int tries = 0; tries < 50; tries++) {
            for (int i = 0; i < 100000 && (cmos(0x0A) & 0x80); i++) {}
            for (int i = 0; i < 7; i++) a[i] = cmos(regs[i]);
            for (int i = 0; i < 7; i++) b[i] = cmos(regs[i]);
            if (!memcmp(a, b, 7)) break;
        }
        u8 rb = cmos(0x0B); irq_restore(f);
        bool bcd = !(rb & 4), pm = !(rb & 2) && (a[2] & 0x80);
        datetime_t d = { .sec = unbcd(a[0], bcd), .min = unbcd(a[1], bcd), .hour = unbcd(a[2] & 0x7F, bcd), .day = unbcd(a[3], bcd), .month = unbcd(a[4], bcd), .year = unbcd(a[5], bcd) };
        if (!(rb & 2)) d.hour = d.hour % 12 + (pm ? 12 : 0);
        int cen = unbcd(a[6], bcd); d.year += (cen >= 20 && cen <= 21 ? cen : 20) * 100;
        int y = d.year - (d.month <= 2), era = y / 400, yoe = y - era * 400, m = d.month + (d.month > 2 ? -3 : 9);
        int doy = (153 * m + 2) / 5 + d.day - 1, doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        base = (u32)(era * 146097 + doe - 719468) * 86400u + d.hour * 3600 + d.min * 60 + d.sec;
        at = now_ms(); have = true;
    }
    unix_to_date(base + (now_ms() - at) / 1000, t);
}
void unix_to_date(u32 u, datetime_t *t) {
    int z = (int)(u / 86400), s = (int)(u % 86400);
    t->hour = s / 3600; t->min = s / 60 % 60; t->sec = s % 60; t->wday = (z + 4) % 7;
    z += 719468; int era = z / 146097, doe = z - era * 146097, yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    int doy = doe - (365 * yoe + yoe / 4 - yoe / 100), mp = (5 * doy + 2) / 153;
    t->day = doy - (153 * mp + 2) / 5 + 1; t->month = mp < 10 ? mp + 3 : mp - 9; t->year = yoe + era * 400 + (t->month <= 2);
}
u32 time_unix(void) {
    datetime_t d; rtc_now(&d);
    int y = d.year - (d.month <= 2), era = y / 400, yoe = y - era * 400, m = d.month + (d.month > 2 ? -3 : 9);
    int doy = (153 * m + 2) / 5 + d.day - 1, doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return (u32)(era * 146097 + doe - 719468) * 86400u + d.hour * 3600 + d.min * 60 + d.sec;
}

void cpu_init(void) {
    serial_init();
    gdtr.lim = sizeof gdt - 1; gdtr.base = (u32)gdt; gdt_load(&gdtr);
    for (int i = 0; i < 49; i++) { idt[i].lo = isr_table[i] & 0xFFFF; idt[i].hi = isr_table[i] >> 16; idt[i].sel = 8; idt[i].type = 0x8E; }
    idtr.lim = sizeof idt - 1; idtr.base = (u32)idt; __asm__ volatile("lidt %0" :: "m"(idtr));
    u32 a, b, c, d; cpuid(1, &a, &b, &c, &d);
    if (!(d & (1 << 26)) || !(d & (1 << 24))) { kprintf("CPU lacks SSE2\n"); for (;;) __asm__ volatile("cli; hlt"); }
    __asm__ volatile("mov %%cr0,%%eax; and $~0xC,%%eax; or $0x22,%%eax; mov %%eax,%%cr0; mov %%cr4,%%eax; or $0x600,%%eax; mov %%eax,%%cr4; fninit" ::: "eax");
    u32 mxcsr = 0x1F80; __asm__ volatile("ldmxcsr %0" :: "m"(mxcsr));
    paging_init();
    /* PIC: vectors 32-47, everything masked until a driver asks */
    outb(0x20, 0x11); io_wait(); outb(0xA0, 0x11); io_wait(); outb(0x21, 32); io_wait(); outb(0xA1, 40); io_wait();
    outb(0x21, 4); io_wait(); outb(0xA1, 2); io_wait(); outb(0x21, 1); io_wait(); outb(0xA1, 1); io_wait();
    outb(0x21, 0xFE); outb(0xA1, 0xFF);
    /* TSC speed from PIT channel 2 over 10 ms, then the 1 kHz tick on channel 0 */
    outb(0x61, (inb(0x61) & ~2) | 1); outb(0x43, 0xB0); outb(0x42, 11932 & 0xFF); outb(0x42, 11932 >> 8);
    u64 t0 = rdtsc(); u32 guard = 0; while (!(inb(0x61) & 0x20) && ++guard < 5000000) {}
    u64 dt = rdtsc() - t0; if (guard < 5000000 && dt > 100000) tsc_per_us = (u32)(dt / 10000);
    tsc0 = rdtsc();
    outb(0x43, 0x34); outb(0x40, 1193 & 0xFF); outb(0x40, 1193 >> 8);
}
