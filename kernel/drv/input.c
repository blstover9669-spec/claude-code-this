/* PS/2 keyboard and mouse, plus absolute pointers: VirtualBox mouse integration (VMMDev)
 * and the VMware/QEMU "vmmouse" port, so the host cursor acts like a finger. */
#include "drv.h"
pointer_t g_ptr;

/* ---- event queue ---- */
#define QN 256
static volatile bool kicked;
static event_t q[QN]; static volatile u32 qh, qt; static const char qwait = 0;
void ev_push(event_t e) {
    u32 f = irq_save();
    e.t = now_ms();
    if (e.type == EV_MOVE && qh != qt && q[(qh - 1) % QN].type == EV_MOVE) q[(qh - 1) % QN] = e;      /* coalesce */
    else if (qh - qt < QN) q[qh++ % QN] = e;
    irq_restore(f); wake(&qwait);
}
bool ev_pop(event_t *e) { u32 f = irq_save(); bool ok = qh != qt; if (ok) *e = q[qt++ % QN]; else kicked = false; irq_restore(f); return ok; }
bool ev_pending(void) { return qh != qt || kicked; }
void ev_wait(u32 ms) { u32 f = irq_save(); if (qh == qt && !kicked) wait_on(&qwait, ms ? ms : 1); irq_restore(f); }      /* a kick stays set until the queue is drained */
void ev_kick(void) { kicked = true; wake(&qwait); }

/* ---- keyboard ---- */
static u8 mods; static bool caps, downs[0x140];
bool key_down(int k) { return k > 0 && k < 0x140 && downs[k]; }
static const char lo[] = "\0\0331234567890-=\b\tqwertyuiop[]\r\0asdfghjkl;'`\0\\zxcvbnm,./\0*\0 ";
static const char hi[] = "\0\033!@#$%^&*()_+\b\tQWERTYUIOP{}\r\0ASDFGHJKL:\"~\0|ZXCVBNM<>?\0*\0 ";
static void key_byte(u8 b) {
    static bool ext; static u8 skip;
    if (skip) { skip--; return; }
    if (b == 0xE0) { ext = true; return; }
    if (b == 0xE1) { skip = 2; return; }                                                /* Pause key */
    if (b == 0xFA || b == 0xFE) return;                                                 /* command replies */
    bool up = b & 0x80, e = ext; ext = false; b &= 0x7F;
    int key = 0; u32 ch = 0;
    if (e) switch (b) {
        case 0x48: key = KEY_UP; break;    case 0x50: key = KEY_DOWN; break;  case 0x4B: key = KEY_LEFT; break; case 0x4D: key = KEY_RIGHT; break;
        case 0x47: key = KEY_HOME; break;  case 0x4F: key = KEY_END; break;   case 0x49: key = KEY_PGUP; break; case 0x51: key = KEY_PGDN; break;
        case 0x53: key = KEY_DEL; break;   case 0x52: key = KEY_INS; break;   case 0x1C: key = KEY_ENTER; ch = '\n'; break; case 0x35: key = '/'; ch = '/'; break;
        case 0x1D: key = KEY_CTRL; break;  case 0x38: key = KEY_ALT; break;   case 0x5B: case 0x5C: key = KEY_SUPER; break; case 0x5D: key = KEY_MENU; break;
        case 0x30: key = KEY_VOLUP; break; case 0x2E: key = KEY_VOLDOWN; break; case 0x20: key = KEY_MUTE; break; case 0x5E: key = KEY_POWER; break;
        default: return;
    } else if (b == 0x2A || b == 0x36) key = KEY_SHIFT;
    else if (b == 0x1D) key = KEY_CTRL; else if (b == 0x38) key = KEY_ALT;
    else if (b == 0x3A) { if (!up) caps = !caps; return; }
    else if (b >= 0x3B && b <= 0x44) key = KEY_F(b - 0x3B + 1); else if (b == 0x57) key = KEY_F(11); else if (b == 0x58) key = KEY_F(12);
    else if (b >= 0x47 && b <= 0x53) {                                                  /* keypad acts as arrows */
        static const u16 kp[] = { KEY_HOME, KEY_UP, KEY_PGUP, '-', KEY_LEFT, '5', KEY_RIGHT, '+', KEY_END, KEY_DOWN, KEY_PGDN, KEY_INS, KEY_DEL };
        key = kp[b - 0x47]; if (key < 0x80) ch = key;
    } else if (b < 0x3A) {
        char l = lo[b]; if (!l) return;
        bool sh = mods & MOD_SHIFT; if (caps && l >= 'a' && l <= 'z') sh = !sh;
        key = l; ch = (u8)(sh ? hi[b] : l);
        if (key == '\r') ch = '\n'; if (key == '\b' || key == 27) ch = 0;
    } else return;
    u8 m = key == KEY_SHIFT ? MOD_SHIFT : key == KEY_CTRL ? MOD_CTRL : key == KEY_ALT ? MOD_ALT : 0;
    if (up) mods &= ~m; else mods |= m;
    if (mods & (MOD_CTRL | MOD_ALT)) ch = 0;
    bool rep = !up && downs[key]; downs[key] = !up;
    rand_seed_mix(b);
    ev_push((event_t){ .type = up ? EV_KEYUP : EV_KEY, .key = (u16)key, .ch = up ? 0 : ch, .mods = mods, .repeat = rep });
}

/* ---- pointer ---- */
static void ptr_set(int x, int y, bool down, int wheel) {
    x = CLAMP(x, 0, g_vid.cw - 1); y = CLAMP(y, 0, g_vid.ch - 1);
    bool moved = x != g_ptr.x || y != g_ptr.y, was = g_ptr.down;
    g_ptr.x = x; g_ptr.y = y; g_ptr.down = down;
    if (moved) g_ptr.moved_at = now_ms();
    event_t e = { .x = (i16)x, .y = (i16)y, .mods = mods };
    if (moved) { e.type = EV_MOVE; ev_push(e); }
    if (down != was) { e.type = down ? EV_DOWN : EV_UP; ev_push(e); rand_seed_mix((u32)x << 16 | y); }
    if (wheel) { e.type = EV_WHEEL; e.wheel = (i16)wheel; ev_push(e); }
}
static int scale_x(u32 v) { return (int)((u64)v * g_vid.pw / 65536) - g_vid.ox; }
static int scale_y(u32 v) { return (int)((u64)v * g_vid.ph / 65536) - g_vid.oy; }

/* VirtualBox guest device: one page of request memory, kicked through an I/O port. */
typedef struct { u32 size, version, type; i32 rc; u32 res1, requestor; } PACKED vmm_hdr_t;
typedef struct { vmm_hdr_t h; u32 features; i32 x, y; } PACKED vmm_mouse_t;
typedef struct { vmm_hdr_t h; u32 iface, os; } PACKED vmm_info_t;
static u16 vmm_port; static vmm_mouse_t *vmm_mouse; static void vmm_shape(void);
static int vmm_call(vmm_hdr_t *h, u32 type, u32 size) {
    h->size = size; h->version = 0x10001; h->type = type; h->rc = -1; h->res1 = 0; h->requestor = 0;
    mfence(); outl(vmm_port, (u32)h); mfence();
    return h->rc;
}
static void vmmdev_init(void) {
    pci_t *p = pci_find(0x80EE, 0xCAFE); if (!p) return;
    pci_enable(p); vmm_port = p->bar[0] & 0xFFFC;
    vmm_info_t *gi = kmalloc_aligned(sizeof *gi, 64); vmm_mouse_t *m = kmalloc_aligned(sizeof *m, 64);
    gi->iface = 0x00010004; gi->os = 0;
    int a = vmm_call(&gi->h, 50, sizeof *gi);                                           /* ReportGuestInfo */
    m->features = 1 | 16;                                                               /* guest can do absolute, new protocol */
    int b = vmm_call(&m->h, 2, sizeof *m);                                              /* SetMouseStatus */
    kprintf("vmmdev: port %x info rc %d mouse rc %d\n", vmm_port, a, b);
    if (b >= 0) { vmm_mouse = m; vmm_shape(); }
}
/* the host draws this arrow itself, so it never lags behind the mouse */
static void vmm_shape(void) {
    enum { W = 20, HH = 24, AND = ((W + 7) / 8 * HH + 3) & ~3 };
    typedef struct { vmm_hdr_t h; u32 flags, xhot, yhot, w, hh; u8 data[AND + W * HH * 4]; } PACKED shape_t;
    static const char *const art[] = { "X", "XX", "XoX", "XooX", "XoooX", "XooooX", "XoooooX", "XooooooX", "XoooooooX", "XooooooooX", "XoooooooooX", "XooooooXXXXX", "XoooXooX", "XooXXooX", "XoX  XooX", "XX   XooX", "X     XooX", "      XooX", "       XX" };
    shape_t *s = kmalloc_aligned(sizeof *s, 64); if (!s) return;
    s->flags = 1 | 2 | 4; s->w = W; s->hh = HH; memset(s->data, 0xFF, AND); u32 *px = (u32 *)(s->data + AND);
    for (int y = 0; y < ARRAY_LEN(art); y++) for (int x = 0; art[y][x]; x++) if (art[y][x] != ' ') { px[y * W + x] = art[y][x] == 'X' ? 0xFF000000 : 0xFFFFFFFF; s->data[y * ((W + 7) / 8) + x / 8] &= ~(0x80 >> (x & 7)); }
    int r = vmm_call(&s->h, 3, sizeof *s); g_ptr.hostcur = r >= 0; kprintf("vmmdev: pointer shape rc %d\n", r);
}
static bool vmm_pos(int *x, int *y) {
    if (!vmm_mouse || vmm_call(&vmm_mouse->h, 1, sizeof *vmm_mouse) < 0 || !(vmm_mouse->features & 2)) return false;
    *x = scale_x((u32)vmm_mouse->x & 0xFFFF); *y = scale_y((u32)vmm_mouse->y & 0xFFFF);
    return true;
}
/* VMware backdoor pointer (QEMU, VMware) */
static bool vmmouse;
static void vmw(u32 cmd, u32 *a, u32 *b, u32 *c, u32 *d) {
    *a = 0x564D5868; *c = cmd; *d = 0x5658;
    __asm__ volatile("inl %%dx,%%eax" : "+a"(*a), "+b"(*b), "+c"(*c), "+d"(*d) :: "memory");
}
static void vmmouse_init(void) {
    u32 a, b = ~0x564D5868u, c, d; vmw(10, &a, &b, &c, &d);
    if (b != 0x564D5868 || a == 0xFFFFFFFF) return;
    b = 0x45414552; vmw(41, &a, &b, &c, &d);                                            /* enable */
    b = 0; vmw(40, &a, &b, &c, &d); if ((a & 0xFFFF) == 0) return;
    b = 1; vmw(39, &a, &b, &c, &d); if (a != 0x3442554A) return;                        /* version id */
    b = 0x53424152; vmw(41, &a, &b, &c, &d);                                            /* absolute mode */
    vmmouse = true; kprintf("vmmouse: absolute pointer\n");
}
static bool vmmouse_drain(void) {
    bool any = false;
    for (int i = 0; i < 64; i++) {
        u32 a, b = 0, c, d; vmw(40, &a, &b, &c, &d);
        if ((a & 0xFFFF0000u) == 0xFFFF0000u) { vmmouse_init(); return any; }
        if ((a & 0xFFFF) < 4) return any;
        b = 4; vmw(39, &a, &b, &c, &d);
        ptr_set(scale_x(b & 0xFFFF), scale_y(c & 0xFFFF), a & 0x20, (i8)d); any = true;
    }
    return any;
}
void pointer_poll(void) {
    u32 f = irq_save(); int x, y;
    if (vmmouse) { if (vmmouse_drain()) g_ptr.abs = true; }
    else if (vmm_mouse) { bool ok = vmm_pos(&x, &y); g_ptr.abs = ok; if (ok) ptr_set(x, y, g_ptr.down, 0); }
    irq_restore(f);
}
static int mouse_len = 3;
static void mouse_byte(u8 b) {
    static u8 pk[4]; static int n; static u32 last;
    if (now_ms() - last > 200) n = 0;
    last = now_ms();
    if (n == 0 && !(b & 8)) return;                                                     /* resync */
    pk[n++] = b; if (n < mouse_len) return;
    n = 0;
    if (vmmouse) { pointer_poll(); if (g_ptr.abs) return; }
    int dx = pk[0] & 0x10 ? pk[1] - 256 : pk[1], dy = pk[0] & 0x20 ? pk[2] - 256 : pk[2], wh = mouse_len == 4 ? (i8)(pk[3] << 4) >> 4 : 0;
    if (pk[0] & 0xC0) dx = dy = 0;
    int x = g_ptr.x + dx, y = g_ptr.y - dy;
    g_ptr.abs = vmm_mouse && vmm_pos(&x, &y);
    ptr_set(x, y, pk[0] & 1, wh);
}

/* ---- controller ---- */
static void kbc_irq(void *a) { (void)a; for (int i = 0; i < 32; i++) { u8 st = inb(0x64); if (!(st & 1)) break; u8 b = inb(0x60); if (st & 0x20) mouse_byte(b); else key_byte(b); } }
static bool w_in(void)  { for (int i = 0; i < 100000; i++) if (!(inb(0x64) & 2)) return true; return false; }
static int  r_out(void) { for (int i = 0; i < 100000; i++) if (inb(0x64) & 1) return inb(0x60); return -1; }
static void kcmd(u8 c) { w_in(); outb(0x64, c); }
static int  mcmd(u8 c) { kcmd(0xD4); w_in(); outb(0x60, c); for (int i = 0; i < 8; i++) { int r = r_out(); if (r == 0xFA || r < 0) return r; } return -1; }
void input_init(void) {
    u32 f = irq_save();
    kcmd(0xAD); kcmd(0xA7); for (int i = 0; i < 64 && (inb(0x64) & 1); i++) inb(0x60);
    kcmd(0x20); int cfg = r_out(); if (cfg < 0) cfg = 0x40;
    kcmd(0x60); w_in(); outb(0x60, (u8)((cfg | 0x43) & ~0x30));
    kcmd(0xAE); kcmd(0xA8);
    w_in(); outb(0x60, 0xF4); r_out();                                                  /* keyboard: scan on */
    if (mcmd(0xFF) == 0xFA) { r_out(); r_out(); }
    mcmd(0xF6);
    static const u8 seq[] = { 200, 100, 80 };
    for (int i = 0; i < 3; i++) { mcmd(0xF3); mcmd(seq[i]); }
    mcmd(0xF2); int id = r_out(); if (id == 3) mouse_len = 4;
    mcmd(0xF3); mcmd(100); mcmd(0xF4);
    g_ptr.x = 240; g_ptr.y = 400;
    vmmdev_init(); if (!vmm_mouse) vmmouse_init();
    irq_install(1, kbc_irq, NULL); irq_install(12, kbc_irq, NULL);
    irq_restore(f);
    kprintf("input: mouse id %d, absolute %s\n", id, vmm_mouse ? "VirtualBox" : vmmouse ? "vmmouse" : "none");
}
