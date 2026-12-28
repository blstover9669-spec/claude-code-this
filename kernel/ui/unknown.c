/* Unknown sources: where APK and .sapp files come from, the Warning, and the installer. */
#include "shell.h"
#include "../net/net.h"

/* ---- the gate in front of every unknown file ---- */
static const char WARN[] = "Unknown apps can be dangerous and can give your device a risk save your files if you are suspicious(your opinion)";
static void warn_cb(void *arg, int b) { if (b == 1) app_open(&APP_INSTALLER, arg); kfree(arg); }
static void dev_cb(void *arg, int b) { (void)arg; if (b == 1) app_open(&APP_SETTINGS, "developer"); }
void open_package(const char *path) {
    if (!dev_mode()) { dialog("Developer mode is off", "Developer mode needs to be on before you can open apps from unknown sources.", "Cancel", "Open settings", dev_cb, NULL); return; }
    dialog("Warning", WARN, "Cancel", "OK", warn_cb, kstrdup(path));                    /* shown every single time */
}

/* ---- list of files ---- */
typedef struct { char path[200], name[120]; u32 size; int place; } item_t;               /* place 0 device, 1 disc */
typedef struct { item_t *it; int n, cap, sel; scroll_t sc; edit_t url; dl_t *dl; } unk_t;
static void add(unk_t *u, const char *dir, const dirent_t *d, int place) {
    if (u->n == u->cap) { int c = MAX(16, u->cap * 2); item_t *p = krealloc(u->it, c * sizeof *p); if (!p) return; u->it = p; u->cap = c; }
    item_t *i = &u->it[u->n++]; snprintf(i->path, sizeof i->path, "%s/%s", dir, d->name); strlcpy(i->name, d->name, sizeof i->name); i->size = d->size; i->place = place;
}
static void scan_dir(unk_t *u, const char *dir, int place, int depth) {
    dirent_t *d; int n = vfs_list(dir, &d);
    for (int i = 0; i < n && u->n < 300; i++) { if (d[i].dir) { if (depth) { char p[220]; snprintf(p, sizeof p, "%s/%s", dir, d[i].name); scan_dir(u, p, place, depth - 1); } } else if (is_package(d[i].name)) add(u, dir, &d[i], place); }
    kfree(d);
}
static void rescan(unk_t *u) { u->n = 0; u->sel = -1; scan_dir(u, "/data/download", 0, 1); int k = iso_refresh(); for (int i = 0; i < k; i++) { char p[12]; snprintf(p, sizeof p, "/cdrom%d", i); scan_dir(u, p, 1, 3); } kprintf("unknown sources: %d files\n", u->n); }
static void unk_open(app_t *a, const char *arg) { if (!a->st) { unk_t *u = kzalloc(sizeof *u); a->st = u; edit_set(&u->url, ""); } rescan(a->st); }
static void unk_close(app_t *a) { unk_t *u = a->st; if (u->dl) dl_cancel(u->dl); edit_free(&u->url); kfree(u->it); kfree(u); }
static void start_dl(unk_t *u) {
    if (!u->url.len) { toast("Type or paste a link first"); return; }
    if (net_status() != 2) { toast("No network: %s", net_text()); return; }
    if (u->dl) { dl_cancel(u->dl); }
    u->dl = dl_start(u->url.s, "/data/download"); U.focus = 0;
}
static void unk_frame(app_t *a, rect_t r) {
    unk_t *u = a->st; bool bk = false; int h = ui_header(r, "Unknown sources", &bk); if (bk) app_close(a);
    if (!dev_mode()) {
        int y = r.y + r.h / 2 - 170; gfx_circle(&U.g, r.x + r.w / 2.0f, y + 44, 52, with_a(T.warn, 40)); icon_at(&U.g, IC_LOCK, r.x + r.w / 2.0f - 28, y + 15, 56, T.warn);
        text_box(&U.g, F_BOLD, 22, R(r.x + 20, y + 118, r.w - 40, 30), "Developer mode is off", TA_CENTER, T.text);
        text_para(&U.g, F_REG, 17, R(r.x + 40, y + 156, r.w - 80, 100), "Developer mode needs to be on to download and install APK and SAPP files here.", TA_CENTER, T.sub, 1.45f);
        if (ui_button(ID(0), R(r.x + 60, y + 246, r.w - 120, 52), "Open settings", BTN_FILL)) app_open(&APP_SETTINGS, "developer");
        return;
    }
    if (ui_icon_btn(ID(1), R(r.x + r.w - 56, r.y + 6, 48, 48), IC_REFRESH, T.text)) { rescan(u); toast("Looked for files again"); }
    rect_t v = R(r.x, r.y + h, r.w, r.h - h); clipsave_t c = ui_scroll_begin(ID(2), &u->sc, v); int x = r.x + 16, w = r.w - 32, y = v.y + 4 - (int)u->sc.y, y0 = y;
    /* download box */
    bool busy = u->dl && !u->dl->done; int bh = u->dl ? 176 : 132; ui_card(R(x, y, w, bh)); text_box(&U.g, F_BOLD, 17, R(x + 18, y + 12, w - 36, 24), "Download an app", TA_LEFT, T.text);
    if (ui_field(ID(3), R(x + 14, y + 46, w - 28 - 116, 48), &u->url, "Link to .apk or .sapp", 0)) start_dl(u);
    if (ui_button(ID(4), R(x + w - 118, y + 46, 104, 48), busy ? "Stop" : "Get", busy ? BTN_GHOST : BTN_FILL)) { if (busy) { dl_cancel(u->dl); u->dl = NULL; busy = false; } else start_dl(u); }
    text_box(&U.g, F_REG, 13, R(x + 18, y + 100, w - 36, 20), net_text(), TA_LEFT, T.sub);
    if (u->dl) {
        dl_t *d = u->dl; char s[160], b1[16], b2[16];
        if (!d->done) { if (d->total) snprintf(s, sizeof s, "%s  %s of %s", d->name, fmt_size(d->got, b1, 16), fmt_size(d->total, b2, 16)); else snprintf(s, sizeof s, "%s  %s", d->h.stage[0] ? d->h.stage : "Starting", d->got ? fmt_size(d->got, b1, 16) : ""); ui_progress(R(x + 18, y + 156, w - 36, 6), d->total ? (float)d->got / d->total : 0, T.line, T.accent); U.anim = true; }
        else if (d->rc) snprintf(s, sizeof s, "Failed: %s", d->status); else snprintf(s, sizeof s, "Saved %s", d->name);
        text_box(&U.g, F_REG, 14, R(x + 18, y + 128, w - 36, 22), s, TA_LEFT, d->done && d->rc ? T.danger : T.text);
        static dl_t *seen; if (d->done && !d->rc && seen != d) { seen = d; int keep = u->sel; rescan(u); u->sel = keep; for (int i = 0; i < u->n; i++) if (!strcmp(u->it[i].name, d->name) && !u->it[i].place) u->sel = i; toast("Downloaded %s", d->name); }
    }
    y += bh + 14;
    for (int place = 0; place < 2; place++) {
        int cnt = 0; for (int i = 0; i < u->n; i++) cnt += u->it[i].place == place;
        text_box(&U.g, F_BOLD, 15, R(x + 6, y, w, 26), place ? "On the disc" : "Downloads", TA_LEFT, T.sub); y += 30;
        if (!cnt) { text_para(&U.g, F_REG, 15, R(x + 6, y, w - 12, 60), place ? "No disc with apps. In VirtualBox you can put APK or SAPP files on an ISO and insert it, then tap refresh." : "Nothing downloaded yet.", TA_LEFT, T.sub, 1.4f); y += place ? 62 : 34; continue; }
        int hgt = 0; for (int i = 0; i < u->n; i++) if (u->it[i].place == place) hgt += u->sel == i ? 124 : 68;
        ui_card(R(x, y, w, hgt)); int iy = y;
        for (int i = 0; i < u->n; i++) {
            item_t *t = &u->it[i]; if (t->place != place) continue;
            bool on = u->sel == i, apk = str_ends(t->name, ".apk"); int rh = on ? 124 : 68; rect_t q = R(x, iy, w, rh); if (on) gfx_rrect(&U.g, inset(q, 5), 16, with_a(T.accent, T.dark ? 44 : 24));
            bool hit = ui_hit(ID(100 + i), R(x, iy, w, 68)); tile_draw(&U.g, apk ? TILE_APK : TILE_SAPP, R(x + 16, iy + 12, 44, 44)); char s[60], b[16]; snprintf(s, sizeof s, "%s   %s", apk ? "Android app" : "SansasOS app", fmt_size(t->size, b, 16));
            text_box(&U.g, F_BOLD, 16, R(x + 74, iy + 12, w - 90, 24), t->name, TA_LEFT, T.text); text_box(&U.g, F_REG, 13, R(x + 74, iy + 36, w - 90, 20), s, TA_LEFT, T.sub);
            if (hit) { if (U.clicks == 2) open_package(t->path); else u->sel = i; }
            if (on && ui_button(ID(500 + i), R(x + 74, iy + 70, 130, 42), "Install", BTN_FILL)) open_package(t->path);
            if (on && !place && ui_button(ID(900 + i), R(x + 214, iy + 70, 110, 42), "Delete", BTN_GHOST)) { vfs_delete(t->path); rescan(u); break; }
            iy += rh;
        }
        y += hgt + 16;
    }
    text_para(&U.g, F_REG, 13, R(x + 6, y, w - 12, 40), "Double-click a file to open it.", TA_LEFT, T.sub, 1.4f); y += 34;
    ui_scroll_end(&u->sc, v, c, y - y0);
}
const appdef_t APP_UNKNOWN = { .id = "unknown", .name = "Unknown sources", .tile = TILE_UNKNOWN, .open = unk_open, .frame = unk_frame, .close = unk_close };

/* ---- installer ---- */
enum { ST_READ, ST_READY, ST_BAD, ST_INST, ST_DONE, ST_FAIL };
typedef struct { char path[200]; volatile int st; volatile bool gone, busy; pkginfo_t in; int rc; bool update; u32 t0; u64 io0; scroll_t sc; } inst_t;
static void inst_free(inst_t *i) { pkginfo_free(&i->in); kfree(i); }
static void read_job(void *p) { inst_t *i = p; int r = pkg_inspect(i->path, &i->in); u32 f = irq_save(); i->st = r ? ST_BAD : ST_READY; i->busy = false; bool gone = i->gone; irq_restore(f); if (gone) inst_free(i); else ev_kick(); }
static void inst_job(void *p) { inst_t *i = p; int r = pkg_install(&i->in); u32 f = irq_save(); i->rc = r; i->st = r ? ST_FAIL : ST_DONE; i->busy = false; bool gone = i->gone; irq_restore(f); if (gone) inst_free(i); else ev_kick(); }
static void inst_open(app_t *a, const char *arg) {
    if (a->st) { inst_t *o = a->st; if (o->busy) o->gone = true; else inst_free(o); }
    inst_t *i = kzalloc(sizeof *i); a->st = i; strlcpy(i->path, arg ? arg : "", sizeof i->path); i->busy = true; i->t0 = now_ms(); if (!thread_new("read-package", read_job, i, PRIO_WORK, 128 << 10)) { i->busy = false; i->st = ST_BAD; strlcpy(i->in.err, "Not enough memory.", 40); }
}
static void inst_close(app_t *a) { inst_t *i = a->st; if (i->busy) i->gone = true; else inst_free(i); }
static void inst_frame(app_t *a, rect_t r) {
    inst_t *i = a->st; bool bk = false; int h = ui_header(r, "Installer", &bk), w = r.w - 48, x = r.x + 24, y = r.y + h + 14, by = r.y + r.h - 74; if (bk) { app_close(a); return; }
    if (i->st == ST_READ) { ui_spinner(r.x + r.w / 2.0f, r.y + r.h / 2.0f - 30, 24, T.accent); text_box(&U.g, F_REG, 17, R(x, r.y + r.h / 2 + 14, w, 30), "Reading the app file", TA_CENTER, T.sub); return; }
    pkg_t *p = &i->in.p;
    if (i->st == ST_BAD) {
        gfx_circle(&U.g, r.x + r.w / 2.0f, y + 90, 48, with_a(T.danger, 36)); icon_at(&U.g, IC_CLOSE, r.x + r.w / 2.0f - 26, y + 64, 52, T.danger); text_box(&U.g, F_BOLD, 22, R(x, y + 158, w, 32), "This app cannot be installed", TA_CENTER, T.text);
        text_para(&U.g, F_REG, 17, R(x, y + 200, w, 200), i->in.err[0] ? i->in.err : "The file is not a valid app.", TA_CENTER, T.sub, 1.45f); if (ui_button(ID(0), R(x, by, w, 52), "Close", BTN_FILL)) app_close(a); return;
    }
    if (p->icon) gfx_blit_scaled(&U.g, p->icon, R(x, y, 76, 76), 255, 19); else tile_draw(&U.g, p->type == PK_APK ? TILE_APK : TILE_SAPP, R(x, y, 76, 76));
    char s[140], b[16]; text_box(&U.g, F_BOLD, 23, R(x + 92, y + 6, w - 92, 32), p->label, TA_LEFT, T.text); snprintf(s, sizeof s, "Version %s   %s", p->version, fmt_size(i->in.len, b, 16)); text_box(&U.g, F_REG, 15, R(x + 92, y + 40, w - 92, 24), s, TA_LEFT, T.sub); y += 98;
    if (i->st == ST_READY) {
        rect_t v = R(r.x, y, r.w, by - y - 12); clipsave_t c = ui_scroll_begin(ID(5), &i->sc, v); int yy = y - (int)i->sc.y, y0 = yy;
        snprintf(s, sizeof s, "%s\n%s", p->type == PK_APK ? "Android app (APK)" : "SansasOS app (SAPP)", p->id); ui_card(R(x - 8, yy, w + 16, 68)); text_para(&U.g, F_REG, 15, R(x + 10, yy + 12, w - 20, 50), s, TA_LEFT, T.text, 1.45f); yy += 82;
        if (i->in.perms.len) { int ph = text_para(NULL, F_REG, 15, R(0, 0, w - 20, 0), i->in.perms.s, TA_LEFT, 0, 1.5f); ui_card(R(x - 8, yy, w + 16, ph + 46)); text_box(&U.g, F_BOLD, 15, R(x + 10, yy + 10, w - 20, 24), "This app asks for", TA_LEFT, T.sub); text_para(&U.g, F_REG, 15, R(x + 10, yy + 36, w - 20, ph), i->in.perms.s, TA_LEFT, T.text, 1.5f); yy += ph + 60; }
        if (i->in.notes.len) { int ph = text_para(NULL, F_REG, 15, R(0, 0, w - 20, 0), i->in.notes.s, TA_LEFT, 0, 1.5f); ui_card(R(x - 8, yy, w + 16, ph + 46)); text_box(&U.g, F_BOLD, 15, R(x + 10, yy + 10, w - 20, 24), p->type == PK_APK ? "Compatibility" : "About", TA_LEFT, T.sub); text_para(&U.g, F_REG, 15, R(x + 10, yy + 36, w - 20, ph), i->in.notes.s, TA_LEFT, T.text, 1.5f); yy += ph + 60; }
        ui_scroll_end(&i->sc, v, c, yy - y0); bool upd = false; for (int k = 0; k < g_npkg; k++) if (!g_pkg[k].system && !strcmp(g_pkg[k].id, p->id)) upd = true;
        if (ui_button(ID(1), R(x, by, w / 2 - 6, 52), "Cancel", BTN_GHOST)) app_close(a);
        if (ui_button(ID(2), R(x + w / 2 + 6, by, w / 2 - 6, 52), upd ? "Update" : "Install", BTN_FILL)) { i->st = ST_INST; i->busy = true; i->io0 = g_io_bytes; if (!thread_new("install", inst_job, i, PRIO_WORK, 128 << 10)) { i->busy = false; i->rc = E_NOMEM; i->st = ST_FAIL; } }
    } else if (i->st == ST_INST) { float k = (float)(g_io_bytes - i->io0) / (i->in.len + (p->icon ? 36864 : 0) + 16384); text_box(&U.g, F_REG, 17, R(x, y + 30, w, 28), "Installing", TA_CENTER, T.text); ui_progress(R(x, y + 74, w, 8), MIN(k, 0.99f), T.line, T.accent); U.anim = true; }      /* bytes written to the drive */
    else if (i->st == ST_DONE) {
        static inst_t *seen; if (seen != i) { seen = i; pkg_scan(); }
        gfx_circle(&U.g, r.x + r.w / 2.0f, y + 74, 40, with_a(T.ok, 40)); icon_at(&U.g, IC_CHECK, r.x + r.w / 2.0f - 24, y + 50, 48, T.ok); text_box(&U.g, F_BOLD, 20, R(x, y + 130, w, 30), "App installed", TA_CENTER, T.text);
        if (ui_button(ID(3), R(x, by, w / 2 - 6, 52), "Done", BTN_GHOST)) app_close(a);
        if (ui_button(ID(4), R(x + w / 2 + 6, by, w / 2 - 6, 52), "Open", BTN_FILL)) { char id[100]; strlcpy(id, p->id, sizeof id); app_close(a); app_open(&APP_RUN, id); }
    } else { text_box(&U.g, F_BOLD, 20, R(x, y + 60, w, 30), "Installation failed", TA_CENTER, T.danger); text_box(&U.g, F_REG, 16, R(x, y + 96, w, 26), err_text(i->rc), TA_CENTER, T.sub); if (ui_button(ID(6), R(x, by, w, 52), "Close", BTN_FILL)) app_close(a); }
}
const appdef_t APP_INSTALLER = { .id = "installer", .name = "Installer", .tile = TILE_APK, .open = inst_open, .frame = inst_frame, .close = inst_close };
