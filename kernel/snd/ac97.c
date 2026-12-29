/* AC'97 sound (Intel 82801AA, the card VirtualBox gives to "Other" machines; QEMU: -device AC97). */
#include "snd.h"
#include "../drv/drv.h"
#define NBUF 32
#define AHEAD 5                                                            /* blocks queued ahead of the one playing: about 60 ms */
typedef struct { u32 addr; u16 samples, flags; } bd_t;
static u16 mx, bm; static bd_t *bd; static i16 *buf; static int fill; static bool run; char card_irq;
enum { PO_BASE = 0x10, PO_CIV = 0x14, PO_LVI = 0x15, PO_SR = 0x16, PO_CR = 0x1B, GLOB_CNT = 0x2C, GLOB_STA = 0x30 };

static void irq(void *a) { (void)a; u16 s = inw(bm + PO_SR); if (!(s & 0x1C)) return; outw(bm + PO_SR, s & 0x1C); wake(&card_irq); }
bool card_init(void) {
    static const u16 ID[] = { 0x2415, 0x2425, 0x2445, 0x24C5, 0x24D5, 0x7195 }; pci_t *p = NULL; for (int i = 0; i < ARRAY_LEN(ID) && !p; i++) p = pci_find(0x8086, ID[i]); if (!p || !(p->bar[0] & 1) || !(p->bar[1] & 1)) return false;
    pci_enable(p); mx = p->bar[0] & 0xFFFC; bm = p->bar[1] & 0xFFFC; outl(bm + GLOB_CNT, 2); for (int i = 0; i < 100 && !(inl(bm + GLOB_STA) & 0x100); i++) sleep_ms(2); if (!(inl(bm + GLOB_STA) & 0x100)) { kprintf("sound: codec not ready\n"); return false; }
    outw(mx, 0); sleep_ms(2); outw(mx + 0x02, 0); outw(mx + 0x04, 0); outw(mx + 0x18, 0x0808); if (inw(mx + 0x28) & 1) { outw(mx + 0x2A, inw(mx + 0x2A) | 1); outw(mx + 0x2C, SND_RATE); }
    bd = kmalloc_aligned(NBUF * sizeof *bd, 16); buf = kmalloc_aligned(NBUF * SND_BLOCK * 4, 16); if (!bd || !buf) return false; memset(buf, 0, NBUF * SND_BLOCK * 4); for (int i = 0; i < NBUF; i++) bd[i] = (bd_t){ (u32)(buf + i * SND_BLOCK * 2), SND_BLOCK * 2, 0x8000 };
    irq_install(p->irq, irq, NULL); kprintf("sound: AC'97 irq %d\n", p->irq); return true;
}
static void start(void) { outb(bm + PO_CR, 2); for (int i = 0; i < 1000 && inb(bm + PO_CR) & 2; i++) io_wait(); outl(bm + PO_BASE, (u32)bd); fill = 0; run = true; }
bool card_room(void) { if (!run) start(); if (fill < AHEAD) return true; int civ = inb(bm + PO_CIV), lvi = inb(bm + PO_LVI); if (inw(bm + PO_SR) & 1 && fill >= AHEAD) return true; return ((lvi - civ) & (NBUF - 1)) < AHEAD; }
i16 *card_block(void) { return buf + (fill & (NBUF - 1)) * SND_BLOCK * 2; }
void card_queue(void) { barrier(); outb(bm + PO_LVI, (u8)(fill & (NBUF - 1))); fill++; if (fill == AHEAD) outb(bm + PO_CR, 0x1D); if (fill >= 2 * NBUF + AHEAD) fill -= NBUF; }
void card_stop(void) { outb(bm + PO_CR, 0); run = false; }
