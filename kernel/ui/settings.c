/* Settings. */
#include "shell.h"
#include "../net/net.h"
enum { P_MAIN, P_NET, P_DISPLAY, P_STORAGE, P_APPS, P_APP, P_DEV, P_ABOUT, P_SYSTEM };
typedef struct { int page, from; scroll_t sc; char pkg[100]; int taps; } set_t;
static void page(set_t *s, int p) { s->page = p; s->sc = (scroll_t){0}; U.dirty = true; }
static void uninstall_cb(void *arg, int b) { if (b == 1) { char id[100]; strlcpy(id, arg, sizeof id); pkg_uninstall(id); toast("Uninstalled"); app_t *a = app_top(); if (a && a->def == &APP_SETTINGS) page(a->st, P_APPS); } kfree(arg); }
static void ask_uninstall(const char *id) { pkg_t *p = pkg_find(id); if (!p) return; char m[200]; snprintf(m, sizeof m, "%s and everything it saved will be removed.", p->label); dialog("Uninstall app?", m, "Cancel", "Uninstall", uninstall_cb, kstrdup(id)); }
static void s_open(app_t *a, const char *arg) {
    if (!a->st) a->st = kzalloc(sizeof(set_t)); else if (!arg) return;
    set_t *s = a->st; int p = P_MAIN; if (arg) { if (!strcmp(arg, "network")) p = P_NET; else if (!strcmp(arg, "developer")) p = P_DEV; else if (!strcmp(arg, "storage")) p = P_STORAGE; else if (str_starts(arg, "app:")) { p = P_APP; strlcpy(s->pkg, arg + 4, sizeof s->pkg); } else if (str_starts(arg, "uninstall:")) { p = P_APP; strlcpy(s->pkg, arg + 10, sizeof s->pkg); ask_uninstall(s->pkg); } }
    page(s, p);
}
static void s_close(app_t *a) { kfree(a->st); }
static bool s_back(app_t *a) { set_t *s = a->st; if (s->page == P_MAIN) return false; page(s, s->page == P_APP ? P_APPS : P_MAIN); return true; }
static void factory_cb(void *a, int b) { if (b == 1) shell_end(ACT_FACTORY); }
static void device_cb(void *a, int b) { if (b == 1) shell_end(ACT_DEVICE); }
static void update_cb(void *a, int b) { if (b == 1) shell_end(ACT_UPDATE); }
static void clear_cb(void *arg, int b) { if (b == 1) { char d[160]; snprintf(d, sizeof d, "/data/user/%s", (char *)arg); vfs_delete(d); toast("App data erased"); } kfree(arg); }
static int kv(int x, int y, int w, const char *k, const char *v) { text_box(&U.g, F_REG, 16, R(x + 18, y, w * 2 / 5, 40), k, TA_LEFT, T.sub); text_box(&U.g, F_REG, 16, R(x + w * 2 / 5, y, w * 3 / 5 - 18, 40), v, TA_RIGHT, T.text); return 40; }
static void s_frame(app_t *a, rect_t r) {
    set_t *s = a->st; static const char *const tt[] = { "Settings", "Network", "Display", "Storage", "Apps", "App info", "Developer mode", "About phone", "System" }; bool bk = false; int h = ui_header(r, tt[s->page], &bk);
    if (bk) { if (!s_back(a)) app_close(a); return; }
    rect_t v = R(r.x, r.y + h, r.w, r.h - h); clipsave_t c = ui_scroll_begin(ID(0), &s->sc, v); int x = r.x + 16, w = r.w - 32, y = v.y + 4 - (int)s->sc.y, y0 = y; char b[200], b1[24];
#define ROW(i, ic, col, t, sub) ui_row(ID(i), R(x, y, w, 70), ic, col, t, sub, true)
    switch (s->page) {
    case P_MAIN: {
        ui_card(R(x, y, w, 8 + 70 * 4)); y += 4; if (ROW(1, IC_WIFI, 0xFF1E88E5, "Network", net_text())) page(s, P_NET); y += 70; if (ROW(2, IC_SUN, 0xFFE08A00, "Display", "Dark mode, wallpaper, screen size")) page(s, P_DISPLAY); y += 70; if (ROW(3, IC_STORAGE, 0xFF6D4CC2, "Storage", "Space on the OSDrive")) page(s, P_STORAGE); y += 70;
        int n = 0; for (int i = 0; i < g_npkg; i++) n += !g_pkg[i].system; snprintf(b, sizeof b, n == 1 ? "1 app installed" : "%d apps installed", n); if (ROW(4, IC_APPS, 0xFF2E9E54, "Apps", b)) page(s, P_APPS); y += 84;
        ui_card(R(x, y, w, 8 + 70 * 3)); y += 4; if (ROW(5, IC_CODE, 0xFFC2410C, "Developer mode", dev_mode() ? "On" : "Off")) page(s, P_DEV); y += 70; if (ROW(6, IC_CHIP, 0xFF475569, "System", "Update, reset, system menu")) page(s, P_SYSTEM); y += 70; if (ROW(7, IC_PHONE, 0xFF0E8F9E, "About phone", OS_NAME " " OS_VERSION)) page(s, P_ABOUT); y += 84;
        ui_card(R(x, y, w, 66)); icon_at(&U.g, IC_SOUND, x + 26, y + 21, 24, T.sub); float vol = g_volume / 100.0f; if (ui_slider(ID(8), R(x + 60, y + 10, w - 76, 46), &vol)) g_volume = (int)(vol * 100 + 0.5f); if (U.released && U.active == ID(8)) { conf_set_int("volume", g_volume); snd_tone(660, 120, 0); } y += 80; break; }
    case P_NET: {
        netinfo_t n; net_info(&n); int st = net_status(); ui_card(R(x, y, w, 100)); u32 col = st == 2 ? T.ok : st ? T.warn : T.sub; gfx_circle(&U.g, x + 50, y + 50, 28, with_a(col, 46)); icon_at(&U.g, st == 2 ? IC_WIFI : IC_WIFI_OFF, x + 35, y + 35, 30, col); text_box(&U.g, F_BOLD, 18, R(x + 94, y + 24, w - 110, 26), st == 2 ? "Connected" : st ? "Not connected" : "No network adapter", TA_LEFT, T.text); text_box(&U.g, F_REG, 14, R(x + 94, y + 52, w - 110, 22), net_text(), TA_LEFT, T.sub); y += 116;
#define IPS(v) (snprintf(b, sizeof b, "%u.%u.%u.%u", (v) & 255, (v) >> 8 & 255, (v) >> 16 & 255, (v) >> 24), b)
        ui_card(R(x, y, w, 40 * 6 + 12)); y += 6; y += kv(x, y, w, "Adapter", n.driver[0] ? n.driver : "none"); snprintf(b, sizeof b, "%02x:%02x:%02x:%02x:%02x:%02x", n.mac[0], n.mac[1], n.mac[2], n.mac[3], n.mac[4], n.mac[5]); y += kv(x, y, w, "MAC", b); y += kv(x, y, w, "IP address", IPS(n.ip)); y += kv(x, y, w, "Gateway", IPS(n.gw)); y += kv(x, y, w, "DNS", IPS(n.dns)); snprintf(b, sizeof b, "%u / %u", n.rx, n.tx); y += kv(x, y, w, "Packets in / out", b); y += 20;
        text_para(&U.g, F_REG, 14, R(x + 6, y, w - 12, 80), "The connection comes from VirtualBox. If it says not connected, check the VM's Network settings: Adapter 1 enabled, attached to NAT.", TA_LEFT, T.sub, 1.45f); y += 80; break; }
    case P_DISPLAY: {
        ui_card(R(x, y, w, 70)); bool d = T.dark; text_box(&U.g, F_BOLD, 17, R(x + 20, y, 240, 70), "Dark mode", TA_LEFT, T.text); if (ui_toggle(ID(20), R(x + 20, y, w - 40, 70), &d)) { theme_set(d); conf_set_int("dark", d); } y += 86;
        text_box(&U.g, F_BOLD, 15, R(x + 6, y, w, 24), "Wallpaper", TA_LEFT, T.sub); y += 30; static const u32 wc[4][2] = { { 0xFF243B9B, 0xFF1FA79B }, { 0xFF93345C, 0xFFFF8A5C }, { 0xFF125B4A, 0xFF8FCB55 }, { 0xFF161B2E, 0xFF3B3358 } }; int cur = CLAMP(conf_int("wallpaper", 0), 0, 3), ww = (w - 36) / 4;
        for (int i = 0; i < 4; i++) { rect_t q = R(x + i * (ww + 12), y, ww, 120); gfx_rrect_grad(&U.g, q, 18, wc[i][0], wc[i][1]); if (cur == i) { gfx_rrect_line(&U.g, q, 18, 4, T.accent); gfx_circle(&U.g, q.x + ww / 2.0f, q.y + 60, 15, T.accent); icon_at(&U.g, IC_CHECK, q.x + ww / 2.0f - 10, q.y + 50, 20, T.on_accent); } if (ui_hit(ID(21 + i), q)) conf_set_int("wallpaper", i); } y += 138;
        text_box(&U.g, F_BOLD, 15, R(x + 6, y, w, 24), "Screen size", TA_LEFT, T.sub); y += 30; static const struct { int h; const char *n, *s; } sz[] = { { 640, "Small", "480 x 640, for laptop screens" }, { 720, "Medium", "480 x 720" }, { 800, "Normal", "480 x 800" }, { 960, "Tall", "480 x 960" } };
        if (!g_vid.dispi) { text_para(&U.g, F_REG, 15, R(x + 6, y, w - 12, 60), "This computer's display adapter does not allow changing the size.", TA_LEFT, T.sub, 1.4f); y += 50; }
        else { ui_card(R(x, y, w, 8 + 62 * 4)); y += 4; for (int i = 0; i < 4; i++) { bool on = U.H == sz[i].h; if (ui_row(ID(30 + i), R(x, y, w, 62), IC_PHONE, on ? T.accent : T.sub, sz[i].n, sz[i].s, false) && !on) { conf_set_int("height", sz[i].h); ui_unclip(c); ui_resize(480, sz[i].h); U.g = gc_for(U.scr); U.clip = R(0, 0, U.W, U.H); return; } if (on) icon_at(&U.g, IC_CHECK, x + w - 42, y + 20, 22, T.accent); y += 62; } y += 14; }
        break; }
    case P_STORAGE: {
        u32 f, t; vfs_free_space(&f, &t); ui_card(R(x, y, w, 150)); snprintf(b, sizeof b, "%u MB", (t - f) >> 10); text_at(&U.g, F_BOLD, 36, x + 20, y + 52, b, -1, T.text); snprintf(b, sizeof b, "used of %u MB", t >> 10); text_at(&U.g, F_REG, 16, x + 22, y + 78, b, -1, T.sub); ui_progress(R(x + 20, y + 104, w - 40, 12), t ? (float)(t - f) / t : 0, T.line, T.accent); y += 166;
        ui_card(R(x, y, w, 40 * 3 + 12)); y += 6; y += kv(x, y, w, "Drive", g_os.dev ? (g_os.dev->model[0] ? g_os.dev->model : g_os.dev->name) : "none"); snprintf(b, sizeof b, "%u MB", g_os.dev ? (u32)(g_os.dev->sectors / 2048) : 0); y += kv(x, y, w, "Drive size", b); y += kv(x, y, w, "Kept after power off", g_os.dev && g_os.dev->ram ? "No (memory)" : "Yes"); y += 20; if (ui_button(ID(40), R(x, y, w, 50), "Open Storage", BTN_SOFT)) app_open(&APP_FILES, NULL); y += 66; break; }
    case P_APPS: {
        int n = 0; for (int i = 0; i < g_npkg; i++) n += !g_pkg[i].system; if (!n) { text_box(&U.g, F_REG, 17, R(x, y + 120, w, 28), "No apps installed yet", TA_CENTER, T.sub); if (ui_button(ID(41), R(x + 60, y + 170, w - 120, 50), "Unknown sources", BTN_SOFT)) app_open(&APP_UNKNOWN, NULL); y += 240; break; }
        ui_card(R(x, y, w, 8 + n * 70)); y += 4; for (int i = 0; i < g_npkg; i++) { pkg_t *p = &g_pkg[i]; if (p->system) continue; u32 id = ID(100 + i); snprintf(b, sizeof b, "%s   %s", p->type == PK_APK ? "APK" : "SAPP", fmt_size(p->size, b1, 24)); bool hit = ui_hit(id, R(x, y, w, 70)); if (p->icon) gfx_blit_scaled(&U.g, p->icon, R(x + 16, y + 13, 44, 44), 255, 11); text_box(&U.g, F_BOLD, 17, R(x + 74, y + 12, w - 110, 24), p->label, TA_LEFT, T.text); text_box(&U.g, F_REG, 14, R(x + 74, y + 37, w - 110, 20), b, TA_LEFT, T.sub); icon_at(&U.g, IC_CHEVRON, x + w - 36, y + 24, 22, T.sub); if (hit) { strlcpy(s->pkg, p->id, sizeof s->pkg); page(s, P_APP); } y += 70; } y += 14; break; }
    case P_APP: {
        pkg_t *p = pkg_find(s->pkg); if (!p) { page(s, P_APPS); break; }
        ui_card(R(x, y, w, 110)); if (p->icon) gfx_blit_scaled(&U.g, p->icon, R(x + 20, y + 21, 68, 68), 255, 17); text_box(&U.g, F_BOLD, 21, R(x + 106, y + 26, w - 120, 30), p->label, TA_LEFT, T.text); snprintf(b, sizeof b, "Version %s", p->version); text_box(&U.g, F_REG, 15, R(x + 106, y + 58, w - 120, 22), b, TA_LEFT, T.sub); y += 124;
        ui_card(R(x, y, w, 40 * 3 + 12)); y += 6; y += kv(x, y, w, "Type", p->type == PK_APK ? "Android app (APK)" : "SansasOS app (SAPP)"); y += kv(x, y, w, "Size", fmt_size(p->size, b, 24)); y += kv(x, y, w, "ID", p->id); y += 20;
        if (ui_button(ID(50), R(x, y, w, 50), "Open", BTN_FILL)) pkg_launch(p); y += 62; if (!p->system) { if (ui_button(ID(51), R(x, y, w / 2 - 6, 50), "Erase data", BTN_GHOST)) dialog("Erase app data?", "Saved games and settings of this app will be removed.", "Cancel", "Erase", clear_cb, kstrdup(p->id)); if (ui_button(ID(52), R(x + w / 2 + 6, y, w / 2 - 6, 50), "Uninstall", BTN_DANGER)) ask_uninstall(p->id); y += 66; } break; }
    case P_DEV: {
        ui_card(R(x, y, w, 76)); bool d = dev_mode(); text_box(&U.g, F_BOLD, 18, R(x + 20, y, 260, 76), "Developer mode", TA_LEFT, T.text); if (ui_toggle(ID(60), R(x + 20, y, w - 40, 76), &d)) { set_dev_mode(d); toast(d ? "Developer mode is on" : "Developer mode is off"); } y += 92;
        const char *t = "Turning this on lets you:\n\n- open Unknown sources, where you can download and install APK and SAPP files\n- see and change system files in Storage\n\nChanging system files makes the device corrupt. It then needs a Device reset."; int ph = text_para(NULL, F_REG, 16, R(0, 0, w - 40, 0), t, TA_LEFT, 0, 1.45f); ui_card(R(x, y, w, ph + 36)); text_para(&U.g, F_REG, 16, R(x + 20, y + 18, w - 40, ph), t, TA_LEFT, T.text, 1.45f); y += ph + 52;
        if (d) { if (ui_button(ID(61), R(x, y, w, 50), "Open Unknown sources", BTN_SOFT)) app_open(&APP_UNKNOWN, NULL); y += 66; } break; }
    case P_ABOUT: {
        ui_card(R(x, y, w, 210)); logo_draw(&U.g, x + w / 2.0f, y + 78, 96); text_box(&U.g, F_BOLD, 26, R(x, y + 136, w, 34), OS_NAME, TA_CENTER, T.text); text_box(&U.g, F_REG, 15, R(x, y + 170, w, 22), "Version " OS_VERSION, TA_CENTER, T.sub); y += 226; u32 ca, cb, cc, cd; char br[49] = {0}; for (u32 i = 0; i < 3; i++) { cpuid(0x80000002 + i, &ca, &cb, &cc, &cd); u32 q[4] = { ca, cb, cc, cd }; memcpy(br + 16 * i, q, 16); } char *bp = br; while (*bp == ' ') bp++;
        ui_card(R(x, y, w, 40 * 8 + 12)); y += 6; y += kv(x, y, w, "Device name", "SansasOS"); y += kv(x, y, w, "Kernel", "Sansas kernel " OS_VERSION); snprintf(b, sizeof b, "%u", g_os.h.build); if (ui_hit(ID(70), R(x, y, w, 40)) && !dev_mode()) { if (++s->taps >= 7) { set_dev_mode(true); toast("You are now a developer"); s->taps = 0; } else if (s->taps > 2) toast("%d more taps to turn on developer mode", 7 - s->taps); } y += kv(x, y, w, "Build", b); y += kv(x, y, w, "Runs on", g_platform); y += kv(x, y, w, "Processor", *bp ? bp : "x86"); snprintf(b, sizeof b, "%u MB, %u MB free", (kmem_total() >> 20) + 2, kmem_free() >> 20); y += kv(x, y, w, "Memory", b);
        snprintf(b, sizeof b, "%dx%d", U.W, U.H); y += kv(x, y, w, "Screen", b); u32 up = now_ms() / 1000; snprintf(b, sizeof b, "%u:%02u:%02u", up / 3600, up / 60 % 60, up % 60); y += kv(x, y, w, "Up time", b); y += 20; break; }
    case P_SYSTEM: {
        bool newer = simg_build() > g_os.h.build; ui_card(R(x, y, w, 8 + 70 * 5)); y += 4; snprintf(b, sizeof b, newer ? "Version %s is on the disc" : "Up to date (%s)", newer ? simg_version() : g_os.h.version); if (ROW(80, IC_UPDATE, 0xFF1E88E5, "System update", b)) { if (!simg_count()) toast("Insert the SansasOS disc first"); else dialog("System update", newer ? "A newer SansasOS is on the disc. Your data stays." : "You already have the newest version. Install it again? Your data stays.", "Cancel", newer ? "Update" : "Reinstall", update_cb, NULL); } y += 70;
        if (ROW(81, IC_MENU, 0xFF475569, "System menu", "Also opens with the F2 key")) shell_end(-1); y += 70; if (ROW(82, IC_POWER, 0xFF0E8F9E, "Power", "Power off or restart")) { extern void show_power_menu(void); show_power_menu(); } y += 70;
        if (ROW(83, IC_DELETE, T.danger, "Factory reset", "Erase my data, keep SansasOS")) dialog("Factory reset?", "Your notes, downloads, installed apps and settings will be erased.", "Cancel", "Erase", factory_cb, NULL); y += 70; if (ROW(84, IC_REFRESH, T.danger, "Device reset", "Erase the OSDrive and install again")) dialog("Device reset?", "Everything on the OSDrive will be erased and SansasOS installed again.", "Cancel", "Erase", device_cb, NULL); y += 84; break; }
    }
    ui_scroll_end(&s->sc, v, c, y - y0 + 6);
}
const appdef_t APP_SETTINGS = { .id = "settings", .name = "Settings", .tile = TILE_SETTINGS, .open = s_open, .frame = s_frame, .back = s_back, .close = s_close };
