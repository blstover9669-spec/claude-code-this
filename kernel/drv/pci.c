/* PCI enumeration through configuration mechanism #1. */
#include "drv.h"
pci_t g_pci[48]; int g_npci;

static u32 rd(int b, int d, int f, int o) { u32 fl = irq_save(); outl(0xCF8, 0x80000000u | b << 16 | d << 11 | f << 8 | (o & 0xFC)); u32 v = inl(0xCFC); irq_restore(fl); return v; }
u32  pci_r32(const pci_t *p, int o) { return rd(p->bus, p->dev, p->fn, o); }
void pci_w32(const pci_t *p, int o, u32 v) { u32 fl = irq_save(); outl(0xCF8, 0x80000000u | p->bus << 16 | p->dev << 11 | p->fn << 8 | (o & 0xFC)); outl(0xCFC, v); irq_restore(fl); }
void pci_enable(const pci_t *p) { pci_w32(p, 4, ((pci_r32(p, 4) & 0xFFFF) | 7) & ~0x400u); }

static void scan(int bus) {
    for (int d = 0; d < 32; d++) for (int f = 0; f < 8; f++) {
        u32 id = rd(bus, d, f, 0);
        if ((id & 0xFFFF) == 0xFFFF) { if (!f) break; continue; }
        u32 cl = rd(bus, d, f, 8), hdr = rd(bus, d, f, 12) >> 16 & 0xFF;
        if ((hdr & 0x7F) == 1) { int sec = rd(bus, d, f, 0x18) >> 8 & 0xFF; if (sec > bus) scan(sec); }
        else if (g_npci < ARRAY_LEN(g_pci)) {
            pci_t *p = &g_pci[g_npci++];
            *p = (pci_t){ .bus = (u8)bus, .dev = (u8)d, .fn = (u8)f, .vid = id & 0xFFFF, .did = id >> 16, .cls = cl >> 24, .sub = cl >> 16 & 255, .prog = cl >> 8 & 255 };
            p->irq = rd(bus, d, f, 0x3C) & 0xFF;
            for (int i = 0; i < 6; i++) p->bar[i] = rd(bus, d, f, 0x10 + 4 * i);
            kprintf("pci %d:%d.%d %04x:%04x class %02x.%02x.%02x irq %d bar0 %x bar1 %x\n", bus, d, f, p->vid, p->did, p->cls, p->sub, p->prog, p->irq, p->bar[0], p->bar[1]);
        }
        if (!f && !(hdr & 0x80)) break;
    }
}
void pci_init(void) { scan(0); }
pci_t *pci_find(u16 v, u16 d) { for (int i = 0; i < g_npci; i++) if (g_pci[i].vid == v && g_pci[i].did == d) return &g_pci[i]; return NULL; }
pci_t *pci_class(u8 c, u8 s, int nth) { for (int i = 0; i < g_npci; i++) if (g_pci[i].cls == c && g_pci[i].sub == s && nth-- == 0) return &g_pci[i]; return NULL; }
