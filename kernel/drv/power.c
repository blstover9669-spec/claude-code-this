/* Reboot and power-off (ACPI S5 when the tables can be found, known VM ports otherwise). */
#include "drv.h"
const char *g_platform = "PC";
static u16 pm1a, pm1b, s5a, s5b; static bool have_s5;

typedef struct { char sig[4]; u32 len; u8 rest[28]; } sdt_t;
static bool sane(u32 p) { return p >= 0x1000 && p < 0xFFFFF000u; }
void power_init(void) {
    if (pci_find(0x80EE, 0xBEEF) || pci_find(0x80EE, 0xCAFE)) g_platform = "VirtualBox";
    else if (pci_find(0x1234, 0x1111)) g_platform = "QEMU";
    else if (pci_find(0x15AD, 0x0405)) g_platform = "VMware";
    const u8 *r = NULL;
    for (u32 p = 0xE0000; p < 0x100000 && !r; p += 16) if (!memcmp((void *)p, "RSD PTR ", 8)) r = (void *)p;
    if (!r) return;
    u32 rs = *(u32 *)(r + 16); if (!sane(rs)) return;
    sdt_t *rsdt = (sdt_t *)rs; if (memcmp(rsdt->sig, "RSDT", 4) || rsdt->len > 65536) return;
    for (u32 i = 0; i < (rsdt->len - 36) / 4; i++) {
        u32 a = ((u32 *)(rs + 36))[i]; if (!sane(a)) continue;
        if (memcmp((void *)a, "FACP", 4)) continue;
        pm1a = (u16)*(u32 *)(a + 64); pm1b = (u16)*(u32 *)(a + 68);
        u32 ds = *(u32 *)(a + 40); if (!sane(ds)) return;
        sdt_t *d = (sdt_t *)ds; const u8 *b = (u8 *)ds; if (memcmp(d->sig, "DSDT", 4) || d->len > 1 << 20) return;
        for (u32 k = 36; k + 16 < d->len; k++) if (!memcmp(b + k, "_S5_", 4)) {
            const u8 *q = b + k + 4; if (*q != 0x12) continue;
            q++; q += (*q >> 6) + 1; q++;                                               /* package length, element count */
            if (*q == 0x0A) q++; s5a = *q++; if (*q == 0x0A) q++; s5b = *q;
            have_s5 = true; return;
        }
    }
}
void power_reboot(void) {
    kprintf("power: reboot\n"); __asm__ volatile("cli");
    outb(0xCF9, 2); io_wait(); outb(0xCF9, 6);
    for (int i = 0; i < 100000 && (inb(0x64) & 2); i++) {}
    outb(0x64, 0xFE);
    for (volatile int i = 0; i < 10000000; i++) {}
    static struct { u16 l; u32 b; } PACKED z = { 0, 0 }; __asm__ volatile("lidt %0; int3" :: "m"(z));
    for (;;) __asm__ volatile("hlt");
}
void power_off(void) {
    kprintf("power: off\n"); __asm__ volatile("cli");
    if (have_s5 && pm1a) { outw(pm1a, (u16)(s5a << 10 | 1 << 13)); if (pm1b) outw(pm1b, (u16)(s5b << 10 | 1 << 13)); }
    outw(0x4004, 0x3400); outw(0x604, 0x2000); outw(0xB004, 0x2000);
    for (;;) __asm__ volatile("hlt");
}
