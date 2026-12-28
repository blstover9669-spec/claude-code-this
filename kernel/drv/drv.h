/* Hardware drivers. */
#pragma once
#include "../core/k.h"

/* ---- PCI ---- */
typedef struct { u8 bus, dev, fn, cls, sub, prog, irq; u16 vid, did; u32 bar[6]; } pci_t;
extern pci_t g_pci[48]; extern int g_npci;
void   pci_init(void);
u32    pci_r32(const pci_t *d, int off);
void   pci_w32(const pci_t *d, int off, u32 v);
void   pci_enable(const pci_t *d);                    /* I/O, memory, bus mastering, INTx on */
pci_t *pci_find(u16 vid, u16 did);
pci_t *pci_class(u8 cls, u8 sub, int nth);

/* ---- display: a portrait canvas, centred when the physical mode is larger ---- */
typedef struct { u8 *lfb; u32 pitch; int pw, ph, bpp, cw, ch, ox, oy; bool dispi; } video_t;
extern video_t g_vid;
void video_init(void);
void video_canvas(int w, int h);
void video_present(const u32 *px, int stride, int y0, int y1);

/* ---- the unloaded screen: plain pixels, used until the system check has passed ---- */
extern bool g_text_trace;
void raw_init(void);
void raw_clear(void);
void raw_fill(int x, int y, int w, int h, u32 c);
void raw_text(int x, int y, int k, u32 c, const char *s);     /* k = whole-number size */
int  raw_para(int x, int y, int w, int k, u32 c, const char *s);
void raw_warn(int x, int y, int k);                           /* the <!> sign */
void raw_log(const char *s);                                  /* scrolling console line */

/* ---- input ---- */
enum { EV_NONE, EV_DOWN, EV_MOVE, EV_UP, EV_WHEEL, EV_KEY, EV_KEYUP };
enum { KEY_NONE, KEY_BACKSPACE = 8, KEY_TAB = 9, KEY_ENTER = 13, KEY_ESC = 27, KEY_UP = 0x100, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
       KEY_HOME, KEY_END, KEY_PGUP, KEY_PGDN, KEY_DEL, KEY_INS, KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_SUPER, KEY_MENU,
       KEY_VOLUP, KEY_VOLDOWN, KEY_MUTE, KEY_POWER, KEY_F1 = 0x120 /* .. KEY_F1 + 11 */ };
#define KEY_F(n) (KEY_F1 + (n) - 1)
enum { MOD_SHIFT = 1, MOD_CTRL = 2, MOD_ALT = 4 };
typedef struct { u8 type, mods; bool repeat; i16 x, y, wheel; u16 key; u32 ch, t; } event_t;
void input_init(void);
bool ev_pop(event_t *e);
void ev_push(event_t e);
bool ev_pending(void);
void ev_wait(u32 ms);                                 /* sleep until input or timeout */
void ev_kick(void);                                   /* wake the UI thread */
void pointer_poll(void);                              /* absolute pointer devices */
bool key_down(int key);
typedef struct { int x, y; bool down, abs, hostcur; u32 moved_at; } pointer_t;      /* hostcur: the VM window draws the arrow */
extern pointer_t g_ptr;

/* ---- power ---- */
void power_init(void);
void power_reboot(void) __attribute__((noreturn));
void power_off(void) __attribute__((noreturn));
extern const char *g_platform;                        /* "VirtualBox", "QEMU", ... */

/* ---- block devices ---- */
typedef struct blkdev {
    char name[24], model[42];
    u64  sectors; u32 secsize; bool cd, ram;
    int  (*read)(struct blkdev *d, u64 lba, u32 n, void *buf);
    int  (*write)(struct blkdev *d, u64 lba, u32 n, const void *buf);
    int  (*flush)(struct blkdev *d);
    void *priv; mutex_t lock;
} blkdev_t;
extern blkdev_t *g_blk[16]; extern int g_nblk;
void blk_add(blkdev_t *d);
int  blk_read(blkdev_t *d, u64 lba, u32 n, void *buf);
int  blk_write(blkdev_t *d, u64 lba, u32 n, const void *buf);
int  blk_flush(blkdev_t *d);
extern volatile u64 g_io_bytes;
void ata_init(void);
void ahci_init(void);
blkdev_t *ramdisk_new(u32 bytes);

/* ---- sound ---- */
void snd_init(void);
bool snd_ready(void);
void snd_tone(int freq, int ms, int kind);            /* kind: 0 sine, 1 square, 2 noise */
void snd_pcm(const i16 *mono, int samples, int rate);
extern int g_volume;                                  /* 0..100 */
