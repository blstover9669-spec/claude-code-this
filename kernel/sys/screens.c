/* The boot and recovery screens. They use only fonts and shapes compiled into the kernel, so they
 * work when the OSDrive is missing or damaged. Arrow keys = volume keys, Enter = power button. */
#include "sys.h"

#define BLUE_A 0xFF1557D6
#define BLUE_B 0xFF0B2F8A
static void blue_bg(void) { u32 c[2] = { BLUE_A, BLUE_B }; paint_t p = grad_v(0, U.H, c); gfx_fill_noaa(&U.g, R(0, 0, U.W, U.H), &p); }
static void black_bg(void) { gfx_rect(&U.g, R(0, 0, U.W, U.H), 0xFF000000); }
static bool key_up(void)   { return ui_key(KEY_UP) || ui_key(KEY_VOLUP); }
static bool key_dn(void)   { return ui_key(KEY_DOWN) || ui_key(KEY_VOLDOWN) || ui_key(KEY_TAB); }
static bool key_ok(void)   { return ui_key(KEY_ENTER) || ui_key(KEY_POWER); }
static void hint(const char *s) { text_box(&U.g, F_REG, 13, R(20, U.H - 44, U.W - 40, 20), s, TA_CENTER, 0xFF7A8099); }

/* vertical list of text buttons; returns the chosen index or -1 */
static int buttons(const char *const *label, int n, int *sel, int x, int y, int w, int h, int gap) {
    int hit = -1;
    if (key_up()) *sel = (*sel + n - 1) % n;
    if (key_dn()) *sel = (*sel + 1) % n;
    if (key_ok()) hit = *sel;
    for (int i = 0; i < n; i++) {
        rect_t r = R(x, y + i * (h + gap), w, h);
        if ((U.dx || U.dy || U.pressed) && in_rect(r, U.mx, U.my)) *sel = i;
        if (ui_hit(ID(i), r)) hit = i;
        bool on = *sel == i;
        if (on) gfx_rrect(&U.g, r, 10, 0xFFFFFFFF); else gfx_rrect_line(&U.g, r, 10, 2, 0xFF4A5068);
        text_box(&U.g, F_BOLD, 18, inset(r, 10), label[i], TA_CENTER, on ? 0xFF000000 : 0xFFFFFFFF);
    }
    return hit;
}
static void frame_wait(void) { ui_wait(500); ui_begin(); }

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
static const char T_CORRUPT[] = "Your device is corrupt and cannot boot properly";
static const char *const B_CORRUPT[] = { "Device reset(recommended)", "restart" };
static int draw_corrupt(int *sel, const char *why) {
    black_bg(); int y = U.H * 30 / 100; y += text_para(&U.g, F_REG, 24, R(36, y, U.W - 72, 200), T_CORRUPT, TA_LEFT, 0xFFFFFFFF, 1.35f) + 48;
    int hit = buttons(B_CORRUPT, 2, sel, 36, y, U.W - 72, 56, 14);
    if (why) text_box(&U.g, F_MONO, 12, R(20, U.H - 70, U.W - 40, 18), why, TA_CENTER, 0xFF5D6380);
    hint("Arrow up / arrow down to choose, Enter to confirm"); return hit;
}
static void draw_bricked(void) {
    black_bg(); int y = U.H * 30 / 100; text_at(&U.g, F_BOLD, 36, 36, y, "Failed to boot", -1, 0xFFFF5A5F);
    text_para(&U.g, F_REG, 19, R(36, y + 34, U.W - 72, 400), "Your device may be bricked and cannot boot, This is mainly because you tried rooting or a system file has corrupted or not set properly.", TA_LEFT, 0xFFE8EAF2, 1.5f);
}
static const char *const B_MENU[] = { "Close", "Factory reset", "Device reset", "Image test" };
static int draw_menu(int *sel) {
    black_bg(); int y = U.H * 17 / 100; text_at(&U.g, F_BOLD, 34, 36, y, "System menu", -1, 0xFFFFFFFF); text_at(&U.g, F_MONO, 16, 37, y + 36, "version:" OS_VERSION, -1, 0xFF9BA3C4);
    int hit = buttons(B_MENU, 4, sel, 36, y + 84, U.W - 72, 58, 14); hint("Arrow up / arrow down to choose, Enter to confirm"); return hit;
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
static void draw_unverified(void) {
    black_bg(); warn_icon(&U.g, 50, 52, 44);
    text_para(&U.g, F_REG, 21, R(28, 104, U.W - 56, 500), "This operating system is unverified click power button, vol up to go ahead. Power button, vol down to exit out operating system", TA_LEFT, 0xFFFFFFFF, 1.5f);
}
static void draw_locked(void) {
    black_bg(); gfx_circle(&U.g, U.W / 2.0f, U.H * 0.33f, 62, 0xFF1B1E2C); icon_at(&U.g, IC_LOCK, U.W / 2.0f - 32, U.H * 0.33f - 33, 64, 0xFFFFFFFF);
    text_para(&U.g, F_REG, 21, R(36, U.H * 47 / 100, U.W - 72, 300), "Device locked. The OS does not think you are the original owner of this phone connect to PC to unlock device", TA_CENTER, 0xFFFFFFFF, 1.5f);
}
static void draw_no_drive(void) { black_bg(); warn_icon(&U.g, 50, 52, 44); text_para(&U.g, F_REG, 23, R(28, 104, U.W - 56, 400), "Cannot find OSDrive, Please Reset your device.", TA_LEFT, 0xFFFFFFFF, 1.45f); }

/* install log, newest line at the bottom */
enum { LOGN = 80 }; static char logl[LOGN][100]; static int logc;
static void draw_log(void) {
    black_bg(); int lh = 19, rows = (U.H - 24) / lh, first = MAX(0, logc - rows);
    for (int i = first; i < logc; i++) { const char *s = logl[i % LOGN]; u32 c = str_starts(s, "fetching") ? 0xFF7FD6FF : str_starts(s, "installing") ? 0xFFFFFFFF : str_starts(s, "error") ? 0xFFFF6B6F : str_starts(s, "installation") ? 0xFF7CF0A8 : 0xFFFFD98A; text_box(&U.g, F_MONO, 13, R(12, 12 + (i - first) * lh, U.W - 24, lh), s, TA_LEFT, c); }
}
static void log_line(const char *s) { strlcpy(logl[logc++ % LOGN], s, 100); ui_begin(); draw_log(); ui_end(); sleep_ms(str_starts(s, "fetching") ? 25 : 45); }

/* ---- interactive screens ---- */
void scr_boot(float p, const char *st) { ui_begin(); draw_boot(p, st); ui_end(); }
void scr_factory_reset(int pct) { ui_begin(); draw_erasing(U.now / 1000.0f, pct); ui_end(); }
int scr_device_corrupt(const char *why) {
    kprintf("screen: DeviceCorrupt (%s)\n", why); ui_flush_input();
    for (int sel = 0;;) { frame_wait(); int h = draw_corrupt(&sel, why); ui_end(); if (h == 0) return ACT_DEVICE; if (h == 1) return ACT_RESTART; if (ui_key(KEY_F(2))) return scr_system_menu(); }
}
void scr_bricked(void) { kprintf("screen: BrickedDeathScreen\n"); for (;;) { frame_wait(); draw_bricked(); ui_end(); } }
bool confirm_erase(const char *title, const char *msg, const char *yes) {
    const char *b[2] = { "Cancel", yes }; ui_flush_input(); u32 t0 = now_ms();
    for (int sel = 0;;) {
        frame_wait(); if (now_ms() - t0 < 700) U.pressed = U.released = false;             /* the second half of a double click must not confirm */
        black_bg(); int y = U.H * 26 / 100; text_at(&U.g, F_BOLD, 30, 36, y, title, -1, 0xFFFFFFFF); y += 28; y += text_para(&U.g, F_REG, 18, R(36, y, U.W - 72, 300), msg, TA_LEFT, 0xFFC6CBDF, 1.45f) + 36;
        int h = buttons(b, 2, &sel, 36, y, U.W - 72, 56, 14); hint("Arrow up / arrow down to choose, Enter to confirm"); bool esc = ui_key(KEY_ESC); ui_end();
        if (h == 0 || esc) return false;
        if (h == 1) return true;
    }
}
int scr_system_menu(void) {
    kprintf("screen: SystemMenu\n"); ui_flush_input();
    for (int sel = 0;;) {
        frame_wait(); int h = draw_menu(&sel); bool esc = ui_key(KEY_ESC) || ui_key(KEY_F(2)); ui_end();
        if (h == 0 || esc) { ui_flush_input(); return ACT_CLOSE; }
        if (h == 1 && confirm_erase("Factory reset", "This erases your notes, downloads, installed apps and settings. SansasOS itself stays.", "Erase my data")) return ACT_FACTORY;
        if (h == 2 && confirm_erase("Device reset", "This erases everything on the OSDrive and installs SansasOS again.", "Reset the device")) return ACT_DEVICE;
        if (h == 3) image_test();
    }
}
int scr_no_drive(void) {
    kprintf("screen: Cannot find OSDrive\n"); ui_flush_input();
    for (;;) { frame_wait(); draw_no_drive(); hint("Press Enter or click to reset the device"); bool go = key_ok() || (U.released && U.clicks), menu = ui_key(KEY_F(2)); ui_end(); if (go) return ACT_DEVICE; if (menu) return scr_system_menu(); }
}

/* ---- Image test: every picture and screen, including the phone-only ones ---- */
void image_test(void) {
    static const char *const nm[] = { "FactoryResetScreen", "updating operating system", "booting", "DeviceCorrupt", "BrickedDeathScreen", "unverified OS", "device locked", "Cannot find OSDrive", "device reset", "SystemMenu", "colours" }; const int N = ARRAY_LEN(nm);
    kprintf("screen: Image test\n"); ui_flush_input(); u32 t0 = now_ms(); int sel = 0;
    if (!logc) { static const char *const demo[] = { "fetching iso://SANSASOS/boot/system.img", "creating partition system (48 MB)", "fetching iso://SANSASOS/system/build.prop", "installing build.prop (1 KB)" }; for (int i = 0; i < 4; i++) strlcpy(logl[logc++], demo[i], 100); }
    for (int i = 0;;) {
        ui_wait(500); ui_begin(); float t = (now_ms() - t0) / 1000.0f; U.anim = i < 2;
        bool next = key_ok() || ui_key(KEY_RIGHT) || key_dn() || (U.released && U.clicks), prev = ui_key(KEY_LEFT) || key_up(), quit = ui_key(KEY_ESC) || ui_key(KEY_F(2)); U.enabled = false; sel = 0;
        switch (i) {
        case 0: draw_erasing(t, -1); break; case 1: draw_updating(t, t / 6 - floorf(t / 6)); break; case 2: draw_boot(0.6f, NULL); break; case 3: draw_corrupt(&sel, NULL); break;
        case 4: draw_bricked(); break; case 5: draw_unverified(); break; case 6: draw_locked(); break; case 7: draw_no_drive(); break; case 8: draw_log(); break; case 9: draw_menu(&sel); break;
        default: { static const u32 c[] = { 0xFFFF0000, 0xFF00FF00, 0xFF0000FF, 0xFFFFFFFF, 0xFFFFFF00, 0xFF00FFFF, 0xFFFF00FF, 0xFF000000 }; for (int k = 0; k < 8; k++) gfx_rect(&U.g, R(0, k * U.H / 8, U.W, U.H / 8 + 1), c[k]); }
        }
        char b[96]; snprintf(b, sizeof b, "Image test %d/%d: %s   Enter next, Esc close", i + 1, N, nm[i]); gfx_rect(&U.g, R(0, U.H - 26, U.W, 26), 0xE0000000); text_box(&U.g, F_REG, 12, R(8, U.H - 26, U.W - 16, 26), b, TA_CENTER, 0xFFB9C0DA); ui_end();
        if (quit || (next && i == N - 1)) break;
        if (next) { i++; t0 = now_ms(); kprintf("image test: %s\n", nm[i]); } else if (prev && i) { i--; t0 = now_ms(); }
    }
    ui_flush_input();
}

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
int do_factory_reset(void) { kprintf("screen: FactoryResetScreen\n"); int r = run_job(job_wipe, false, 3500); kprintf("factory reset: %s\n", err_text(r)); return r; }
int do_update(void) { kprintf("screen: updating operating system\n"); int r = run_job(job_upd, true, 4500); kprintf("update: %s\n", err_text(r)); return r; }
int do_device_reset(void) {
    bool foreign; blkdev_t *d = osd_pick_target(&foreign);
    if (d && foreign) {
        char m[240]; snprintf(m, sizeof m, "The drive \"%s\" (%u MB) already holds something else. Device reset erases everything on it.", d->model[0] ? d->model : d->name, (u32)(d->sectors / 2048));
        if (!confirm_erase("Erase this drive?", m, "Erase and install")) return E_EXIST;
    }
    kprintf("screen: device reset\n"); logc = 0;
    if (!d) { log_line("no hard disk found, using memory (nothing is kept after power off)"); u32 mb = MIN(kmem_free() / 3 >> 20, 96u); d = ramdisk_new(mb << 20); if (!d) { log_line("error: not enough memory"); sleep_ms(3000); return E_NOMEM; } }
    int r = osd_install(d, log_line, NULL); ui_flush_input();
    if (r) { char m[80]; snprintf(m, sizeof m, "error: %s", err_text(r)); log_line(m); log_line("press Enter"); for (;;) { frame_wait(); draw_log(); bool k = key_ok(); ui_end(); if (k) break; } } else sleep_ms(700);
    return r;
}

/* ---- kernel panic: drawn without the scheduler ---- */
void panic_screen(const char *msg) {
    if (!U.scr || !g_vid.lfb) return;
    gc_t g = gc_for(U.scr); gfx_rect(&g, R(0, 0, U.W, U.H), 0xFF000000); text_at(&g, F_BOLD, 28, 30, 120, "SansasOS stopped", -1, 0xFFFFFFFF);
    text_para(&g, F_REG, 16, R(30, 150, U.W - 60, 100), "Something went wrong inside the kernel. Restart the virtual machine to continue.", TA_LEFT, 0xFFC6CBDF, 1.4f); text_para(&g, F_MONO, 13, R(30, 230, U.W - 60, 300), msg, TA_LEFT, 0xFFFF9A9D, 1.4f);
    video_present(U.scr->px, U.scr->stride, 0, U.H);
}
