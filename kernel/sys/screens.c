/* Boot and recovery screens.
 *
 * Two kinds. The failure screens, the system menu and the reset log are "unloaded": drawn with raw_*()
 * straight into the screen memory, before any smooth font or interface code is loaded.
 * Boot, Erasing and Updating run with a checked system, so they may use its fonts and pictures.
 * Buttons: volume up/down and power on a phone; arrow up/down and Enter in VirtualBox. */
#include "sys.h"

#define WHITE 0xFFFFFF
#define GREY  0x8A8A8A
#define YEL   0xFFC21A
#define RED   0xFF5050
enum { K_NONE, K_UP, K_DOWN, K_OK, K_BACK, K_MENU };

static int raw_key(void) {                                                              /* waits for a button */
    for (;;) {
        event_t e; while (ev_pop(&e)) if (e.type == EV_KEY && !e.repeat) switch (e.key) {
            case KEY_UP: case KEY_VOLUP: return K_UP; case KEY_DOWN: case KEY_VOLDOWN: return K_DOWN; case KEY_ENTER: case KEY_POWER: return K_OK; case KEY_ESC: return K_BACK; case KEY_F(2): return K_MENU; }
        if ((inb(0x3FD) & 1) && inb(0x3FD) != 0xFF && inb(0x3F8) == 't') return K_NONE;  /* automated test asks what is on screen */
        ev_wait(50);
    }
}
static void raw_begin(void) { event_t e; while (ev_pop(&e)) {} raw_clear(); }
static void raw_hint(const char *s) { raw_text(24, g_vid.ch - 40, 1, GREY, s); }
/* rows of plain text; the chosen one is inverted. Returns the row, or -1 for back */
static int raw_menu(void (*draw)(void), const char *const *label, int n, int y) {
    for (int sel = 0;;) {
        for (int i = 0; i < n; i++) { raw_fill(16, y + i * 44, g_vid.cw - 32, 40, i == sel ? WHITE : 0); raw_text(24, y + i * 44 + 4, 2, i == sel ? 0 : WHITE, label[i]); }
        int k = raw_key();
        if (k == K_NONE) { g_text_trace = true; kprintf("[t-start]\n"); raw_clear(); draw(); for (int i = 0; i < n; i++) raw_text(24, y + i * 44 + 4, 2, WHITE, label[i]); kprintf("[t-end]\n"); g_text_trace = false; }
        if (k == K_UP) sel = (sel + n - 1) % n;
        if (k == K_DOWN) sel = (sel + 1) % n;
        if (k == K_OK) return sel;
        if (k == K_BACK || k == K_MENU) return -1;
    }
}

#define BLUE_A 0xFF1557D6
#define BLUE_B 0xFF0B2F8A
static void blue_bg(void) { u32 c[2] = { BLUE_A, BLUE_B }; paint_t p = grad_v(0, U.H, c); gfx_fill_noaa(&U.g, R(0, 0, U.W, U.H), &p); }
static void black_bg(void) { gfx_rect(&U.g, R(0, 0, U.W, U.H), 0xFF000000); }
/* ---- pictures ---- */
void logo_draw(gc_t *g, float cx, float cy, float s) {
    rect_t r = R(cx - s / 2, cy - s / 2, s, s); gfx_rrect_grad(g, r, s * 0.27f, 0xFF4F6BFF, 0xFF18B9A6);
    float a = s * 0.155f, w = s * 0.105f; const float pi = (float)M_PI;                  /* an S from two arcs */
    path_t p, q; path_init(&p); path_init(&q); path_quality = 4;
    path_arc(&p, cx, cy - a, a, a, -0.16f * pi, -1.34f * pi, false); path_arc(&p, cx, cy + a, a, a, -0.5f * pi, 1.34f * pi, true);
    path_quality = 1; path_stroke(&p, &q, w, CAP_ROUND, JOIN_ROUND, 4); paint_t pt = solid(0xFFFFFFFF); gfx_fill(g, &q, &pt, false); path_free(&p); path_free(&q);
}
static void phone(float cx, float cy, float h, u32 body, u32 scr) {
    float w = h * 0.54f; gfx_rrect(&U.g, R(cx - w / 2, cy - h / 2, w, h), h * 0.09f, body);
    gfx_rrect(&U.g, R(cx - w / 2 + h * 0.035f, cy - h / 2 + h * 0.075f, w - h * 0.07f, h * 0.85f), h * 0.045f, scr);
    gfx_rrect(&U.g, R(cx - h * 0.05f, cy - h / 2 + h * 0.03f, h * 0.1f, h * 0.018f), h * 0.009f, scr);
}
static void art_erase(float cx, float cy, float s, float t) {                            /* a phone being wiped clean */
    gfx_circle(&U.g, cx, cy, s * 0.62f, 0x1FFFFFFF); gfx_arc(&U.g, cx, cy, s * 0.62f, s * 0.028f, t * 2.2f, 1.9f, 0xFFFFFFFF);
    phone(cx, cy, s, 0xFFFFFFFF, 0xFF1F63E8);
    float w = s * 0.54f, x0 = cx - w / 2 + s * 0.035f, x1 = cx + w / 2 - s * 0.035f, y0 = cy - s * 0.42f, y1 = cy + s * 0.42f, k = 0.5f - 0.5f * cosf(t * 1.6f), ex = x0 + (x1 - x0) * k;
    clipsave_t c = ui_clip(R(x0, y0, x1 - x0, y1 - y0));
    for (int r = 0; r < 6; r++) for (int i = 0; i < 4; i++) { float px = x0 + (i + 0.5f) * (x1 - x0) / 4, py = y0 + (r + 0.55f) * (y1 - y0) / 6.2f, z = s * 0.036f; if (px > ex) gfx_rrect(&U.g, R(px - z, py - z, 2 * z, 2 * z), z * 0.5f, 0xCCFFFFFF); }
    gfx_rrect(&U.g, R(ex - s * 0.02f, y0, s * 0.04f, y1 - y0), s * 0.02f, 0xFFFFC94D); ui_unclip(c);
}
static void art_update(float cx, float cy, float s, float t) {                           /* a phone receiving a new system */
    gfx_circle(&U.g, cx, cy, s * 0.62f, 0x1FFFFFFF); phone(cx, cy, s, 0xFFFFFFFF, 0xFF1F63E8);
    icon_rot(&U.g, IC_SETTINGS, cx, cy - s * 0.13f, s * 0.34f, t * 1.4f, 0xFFFFFFFF);
    float d = (t * 0.9f - floorf(t * 0.9f)) * s * 0.1f, y = cy + s * 0.13f + d; pt_t a[] = { { cx - s * 0.035f, y }, { cx + s * 0.035f, y }, { cx + s * 0.035f, y + s * 0.09f }, { cx + s * 0.085f, y + s * 0.09f }, { cx, y + s * 0.185f }, { cx - s * 0.085f, y + s * 0.09f }, { cx - s * 0.035f, y + s * 0.09f } };
    gfx_poly(&U.g, a, 7, 0xFFFFC94D);
}

/* ---- drawing of each screen (shared with Image test) ---- */
static void draw_boot(float prog, const char *st) {
    black_bg(); float cy = U.H * 0.4f; logo_draw(&U.g, U.W / 2.0f, cy, 128); text_box(&U.g, F_BOLD, 38, R(0, cy + 84, U.W, 52), "SansasOS", TA_CENTER, 0xFFFFFFFF);
    ui_progress(R(U.W / 2 - 90, U.H - 150, 180, 5), prog, 0xFF23273A, 0xFFFFFFFF); if (st) text_box(&U.g, F_REG, 13, R(20, U.H - 130, U.W - 40, 20), st, TA_CENTER, 0xFF7A8099);
}
static void draw_erasing(float t, int pct) {
    blue_bg(); text_box(&U.g, F_BOLD, 38, R(0, U.H * 14 / 100, U.W, 50), "Erasing", TA_CENTER, 0xFFFFFFFF); art_erase(U.W / 2.0f, U.H * 0.48f, 220, t);
    if (pct >= 0) ui_progress(R(U.W / 2 - 110, U.H * 76 / 100, 220, 6), pct / 100.0f, 0x33FFFFFF, 0xFFFFFFFF);
    text_box(&U.g, F_REG, 19, R(20, U.H * 81 / 100, U.W - 40, 30), "Do not power off your device", TA_CENTER, 0xFFFFFFFF);
}
static void draw_updating(float t, float prog) {
    blue_bg(); static const char *const d[] = { ".", "..", "..." }; char b[20]; snprintf(b, sizeof b, "Updating%s", d[(int)(t * 2) % 3]);
    float w = text_w(F_BOLD, 34, "Updating..", -1); text_at(&U.g, F_BOLD, 34, (U.W - w) / 2, U.H * 0.18f, b, -1, 0xFFFFFFFF); art_update(U.W / 2.0f, U.H * 0.46f, 220, t);
    ui_progress(R(U.W / 2 - 140, U.H * 72 / 100, 280, 12), prog, 0x33FFFFFF, 0xFFFFFFFF); text_box(&U.g, F_REG, 18, R(20, U.H * 76 / 100, U.W - 40, 28), "updating operating system", TA_CENTER, 0xFFFFFFFF);
}

/* ---- loading and unloading the phone system ---- */
bool g_app_stuck;
bool system_load(char *why, int cap) {
    u32 t0 = now_ms(); if (!osd_verify(NULL, why, cap)) return false;
    kprintf("boot: %d system files checked in %u ms\n", g_os.sys->nn, now_ms() - t0);
    if (!fonts_load()) { strlcpy(why, "the system fonts are missing", cap); return false; }
    if (!U.scr) ui_init(g_vid.cw, g_vid.ch);
    U.dirty = true; return true;
}
void system_unload(void) {
    if (g_app_stuck || !U.scr) return;
    fonts_unload(); bmp_free(U.scr); U.scr = NULL; sfs_unmount(g_os.sys); sfs_unmount(g_os.data); g_os.sys = g_os.data = NULL;
    kprintf("kernel: phone system unloaded, %u MB free\n", kmem_free() >> 20);
}

/* ---- unloaded screens ---- */
static const char *g_why;
static void d_corrupt(void) { raw_para(24, 150, g_vid.cw - 48, 2, WHITE, "Your device is corrupt and cannot boot properly"); if (g_why) raw_text(24, g_vid.ch - 66, 1, 0x5A5A5A, g_why); raw_hint("Arrow up / arrow down, then Enter"); }
static void d_bricked(void) { int y = raw_para(24, 150, g_vid.cw - 48, 2, RED, "Failed to boot"); raw_para(24, y + 24, g_vid.cw - 48, 1, WHITE, "Your device may be bricked and cannot boot, This is mainly because you tried rooting or a system file has corrupted or not set properly."); }
static void d_menu(void) { raw_text(24, 80, 2, WHITE, "System menu"); raw_text(24, 130, 1, GREY, "version:" OS_VERSION); raw_hint("Arrow up / arrow down, then Enter"); }
static void d_unverified(void) { raw_warn(20, 20, 3); raw_para(24, 96, g_vid.cw - 48, 2, WHITE, "This operating system is unverified click power button, vol up to go ahead. Power button, vol down to exit out operating system"); }
static void d_locked(void) { raw_para(24, 150, g_vid.cw - 48, 2, WHITE, "Device locked. The OS does not think you are the original owner of this phone connect to PC to unlock device"); }
static void d_no_drive(void) { raw_warn(20, 20, 3); raw_para(24, 96, g_vid.cw - 48, 2, WHITE, "Cannot find OSDrive, Please Reset your device."); }
static void d_log(void) { static const char *const l[] = { "fetching iso://SANSASOS/boot/system.img", "creating partition system (48 MB)", "fetching iso://SANSASOS/system/build.prop", "installing build.prop (1 KB)" }; for (int i = 0; i < 4; i++) raw_log(l[i]); }

int scr_device_corrupt(const char *why) {
    static const char *const b[] = { "Device reset(recommended)", "restart" };
    kprintf("screen: DeviceCorrupt (%s)\n", why); g_why = why; raw_begin(); d_corrupt();
    for (;;) { int k = raw_menu(d_corrupt, b, 2, 300); if (k == 0) return ACT_DEVICE; if (k == 1) return ACT_RESTART; }
}
void scr_bricked(void) { kprintf("screen: BrickedDeathScreen\n"); raw_begin(); d_bricked(); for (;;) raw_key(); }
static const char *ce_title, *ce_msg;
static void d_confirm(void) { raw_text(24, 80, 2, WHITE, ce_title); raw_para(24, 130, g_vid.cw - 48, 1, 0xC8C8C8, ce_msg); raw_hint("Arrow up / arrow down, then Enter"); }
bool confirm_erase(const char *title, const char *msg, const char *yes) {
    const char *b[2] = { "Cancel", yes }; ce_title = title; ce_msg = msg; raw_begin(); d_confirm(); return raw_menu(d_confirm, b, 2, 260) == 1;
}
int scr_system_menu(void) {
    static const char *const b[] = { "Close", "Factory reset", "Device reset", "Image test" };
    kprintf("screen: SystemMenu\n");
    for (;;) {
        raw_begin(); d_menu(); int k = raw_menu(d_menu, b, 4, 190);
        if (k <= 0) return ACT_CLOSE;
        if (k == 1 && confirm_erase("Factory reset", "This erases your notes, downloads, installed apps and settings. SansasOS itself stays.", "Erase my data")) return ACT_FACTORY;
        if (k == 2 && confirm_erase("Device reset", "This erases everything on the OSDrive and installs SansasOS again.", "Reset the device")) return ACT_DEVICE;
        if (k == 3) image_test();
    }
}
int scr_no_drive(void) {
    kprintf("screen: Cannot find OSDrive\n"); raw_begin(); d_no_drive(); raw_hint("Press Enter to reset the device");
    for (;;) { int k = raw_key(); if (k == K_OK) return ACT_DEVICE; if (k == K_MENU) return scr_system_menu(); }
}

/* ---- Image test: previews of every picture and screen, including the ones that cannot happen here ---- */
void image_test(void) {
    static const struct { const char *n; void (*raw)(void); int gfx; } it[] = { { "FactoryResetScreen", NULL, 0 }, { "updating operating system", NULL, 1 }, { "booting", NULL, 2 }, { "DeviceCorrupt", d_corrupt, 0 }, { "BrickedDeathScreen", d_bricked, 0 }, { "unverified OS", d_unverified, 0 }, { "device locked", d_locked, 0 }, { "Cannot find OSDrive", d_no_drive, 0 }, { "device reset", d_log, 0 }, { "SystemMenu", d_menu, 0 }, { "colours", NULL, 3 } };
    const int N = ARRAY_LEN(it); kprintf("screen: Image test\n"); char no[80]; bool smooth = g_os.dev && system_load(no, sizeof no); g_why = NULL;       /* three of the pictures need the system */
    for (int i = 0; i < N;) {
        char b[80]; snprintf(b, sizeof b, "Image test %d/%d  %s  Enter: next  Esc: close", i + 1, N, it[i].n); int k = K_NONE; kprintf("image test: %s\n", it[i].n);
        if (it[i].raw) { raw_begin(); it[i].raw(); static const char *const c2[] = { "Device reset(recommended)", "restart" }, *const m4[] = { "Close", "Factory reset", "Device reset", "Image test" }; for (int q = 0; q < 2 && it[i].raw == d_corrupt; q++) raw_text(24, 304 + q * 44, 2, WHITE, c2[q]); for (int q = 0; q < 4 && it[i].raw == d_menu; q++) raw_text(24, 194 + q * 44, 2, WHITE, m4[q]); raw_fill(0, g_vid.ch - 24, g_vid.cw, 24, 0x202020); raw_text(4, g_vid.ch - 20, 1, GREY, b); do k = raw_key(); while (k == K_NONE); }
        else if (!smooth) { i++; continue; }                                            /* these need the loaded system */
        else {
            u32 t0 = now_ms(); ui_flush_input();
            while (k == K_NONE) {
                float t = (now_ms() - t0) / 1000.0f; ui_begin(); U.nkeys = 0;
                switch (it[i].gfx) { case 0: draw_erasing(t, -1); break; case 1: draw_updating(t, t / 6 - floorf(t / 6)); break; case 2: draw_boot(0.6f, NULL); break;
                default: { static const u32 c[] = { 0xFFFF0000, 0xFF00FF00, 0xFF0000FF, 0xFFFFFFFF, 0xFFFFFF00, 0xFF00FFFF, 0xFFFF00FF, 0xFF000000 }; for (int q = 0; q < 8; q++) gfx_rect(&U.g, R(0, q * U.H / 8, U.W, U.H / 8 + 1), c[q]); } }
                gfx_rect(&U.g, R(0, U.H - 24, U.W, 24), 0xFF202020); text_box(&U.g, F_REG, 12, R(6, U.H - 24, U.W - 12, 24), b, TA_LEFT, 0xFF9A9A9A); ui_end();
                event_t e; sleep_ms(15); while (ev_pop(&e)) if (e.type == EV_KEY && !e.repeat) k = e.key == KEY_ESC || e.key == KEY_F(2) ? K_BACK : e.key == KEY_UP || e.key == KEY_VOLUP || e.key == KEY_LEFT ? K_UP : K_OK;
            }
        }
        if (k == K_BACK || k == K_MENU) break;
        if (k == K_UP) i = MAX(i - 1, 0); else i++;
    }
    if (smooth) system_unload();
}

/* ---- graphics screens ---- */
void scr_boot(float p, const char *st) { ui_begin(); U.nkeys = 0; draw_boot(p, st); ui_end(); }
static void log_line(const char *s) { raw_log(s); sleep_ms(str_starts(s, "fetching") ? 15 : 30); }              /* slow enough to read along */
/* ---- the long-running jobs run on a worker so the pictures keep moving ---- */
static volatile int job_pct, job_rc; static volatile bool job_done;
static void job_prog(int d, int t) { job_pct = t ? d * 100 / t : 0; }
static void job_wipe(void *a) { job_rc = osd_wipe_data(job_prog); job_done = true; }
static void job_upd(void *a) { job_rc = osd_update(job_prog); job_done = true; }
static int run_job(void (*fn)(void *), bool update, u32 min_ms) {
    job_pct = 0; job_done = false; u32 t0 = now_ms(); if (!thread_new("setup", fn, NULL, PRIO_WORK, 65536)) return E_NOMEM;
    for (;;) {                                                                          /* shown long enough to read */
        u32 el = now_ms() - t0; float p = MIN(job_pct / 100.0f, (float)el / min_ms); ui_begin(); ui_flush_input(); if (update) draw_updating(el / 1000.0f, p); else draw_erasing(el / 1000.0f, (int)(p * 100)); ui_end();
        if (job_done && el >= min_ms) return job_rc;
        sleep_ms(15);
    }
}
int do_factory_reset(void) {
    kprintf("screen: FactoryResetScreen\n"); int r;
    if (F_REG && U.scr) r = run_job(job_wipe, false, 3500);
    else { raw_begin(); raw_fill(0, 0, g_vid.cw, g_vid.ch, 0x1557D6); raw_text(184, 200, 2, WHITE, "Erasing"); raw_text(128, g_vid.ch - 160, 1, WHITE, "Do not power off your device"); r = osd_wipe_data(NULL); }     /* system not loadable: no picture */
    kprintf("factory reset: %s\n", err_text(r)); return r;
}
int do_update(void) { kprintf("screen: updating operating system\n"); int r = run_job(job_upd, true, 4500); kprintf("update: %s\n", err_text(r)); return r; }
int do_device_reset(void) {
    bool foreign; blkdev_t *d = osd_pick_target(&foreign);
    if (d && foreign) {
        char m[240]; snprintf(m, sizeof m, "The drive \"%s\" (%u MB) already holds something else. Device reset erases everything on it.", d->model[0] ? d->model : d->name, (u32)(d->sectors / 2048));
        if (!confirm_erase("Erase this drive?", m, "Erase and install")) return E_EXIST;
    }
    kprintf("screen: device reset\n"); raw_begin();
    if (!d) { log_line("no drive found, using memory (gone after power off)"); u32 mb = MIN(kmem_free() / 3 >> 20, 96u); d = ramdisk_new(mb << 20); if (!d) { log_line("error: not enough memory"); sleep_ms(3000); return E_NOMEM; } }
    int r = osd_install(d, log_line, NULL);
    if (r) { char m[80]; snprintf(m, sizeof m, "error: %s", err_text(r)); log_line(m); log_line("press Enter"); while (raw_key() != K_OK) {} } else sleep_ms(500);
    return r;
}

/* ---- kernel panic: no scheduler, no fonts needed ---- */
void panic_screen(const char *msg) {
    raw_clear(); int y = raw_para(24, 100, g_vid.cw - 48, 2, WHITE, "SansasOS stopped"); y = raw_para(24, y + 16, g_vid.cw - 48, 1, 0xC8C8C8, "Something went wrong inside the kernel. Restart the device to continue."); raw_para(24, y + 16, g_vid.cw - 48, 1, RED, msg);
}
