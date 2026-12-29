/* Phone shell: home screen (it starts on "Files"), status and navigation bars, app switching,
 * dialogs, bottom sheets, toasts, quick settings and the on-screen keyboard. */
#include "shell.h"

enum { SB = 32, NB = 50 };
static app_t *apps; static bool at_home, recents, shade; static int end_act; static bitmap_t *wall, *off; static int wall_id = -1;
static struct { int kind; app_t *a; u32 t0; rect_t from; bool ready; } tr;                /* kind 1 open, 2 back to home */
static float shade_t; static scroll_t home_sc; static float rec_x;

/* ---- toast ---- */
static char toast_s[200]; static u32 toast_t;
void toast(const char *f, ...) { va_list ap; va_start(ap, f); vsnprintf(toast_s, sizeof toast_s, f, ap); va_end(ap); toast_t = now_ms(); kprintf("toast: %s\n", toast_s); ev_kick(); }
static void draw_toast(void) {
    if (!toast_s[0]) return;
    u32 el = now_ms() - toast_t; if (el > 2900) { toast_s[0] = 0; return; }
    int a = el < 150 ? el * 256 / 150 : el > 2600 ? (2900 - el) * 256 / 300 : 256, w = MIN((int)text_w(F_REG, 15, toast_s, -1) + 44, U.W - 40); tline_t ln[4]; int n = MIN(text_wrap(F_REG, 15, toast_s, w - 40, ln, 4), 4), h = n * 21 + 22;
    rect_t r = R((U.W - w) / 2, U.H - NB - 40 - h, w, h); U.g.alpha = a; gfx_rrect(&U.g, r, 21, 0xF0222638); text_para(&U.g, F_REG, 15, R(r.x + 20, r.y + 11, w - 40, h), toast_s, TA_CENTER, 0xFFFFFFFF, 1.4f); U.g.alpha = 256; U.anim = true;
}

/* ---- dialogs and sheets ---- */
typedef struct { char title[96], *msg, b0[28], b1[28]; dlg_fn fn; void *arg; bool input, warn; edit_t ed; void (*tfn)(void *, const char *); u32 t0; int n; char items[8][48]; menu_fn mfn; } dlg_t;
static dlg_t dlgs[6]; static int nd;
static dlg_t *dlg_new(const char *title) { if (nd == ARRAY_LEN(dlgs)) return NULL; dlg_t *d = &dlgs[nd++]; memset(d, 0, sizeof *d); strlcpy(d->title, title, sizeof d->title); d->t0 = now_ms(); U.last_focus = U.focus = 0; U.dirty = true; ev_kick(); return d; }
bool dialog_open(void) { return nd > 0; }
void dialog(const char *t, const char *m, const char *b0, const char *b1, dlg_fn fn, void *arg) {
    dlg_t *d = dlg_new(t); if (!d) return;
    d->msg = kstrdup(m ? m : ""); if (b0) strlcpy(d->b0, b0, 28); if (b1) strlcpy(d->b1, b1, 28); d->fn = fn; d->arg = arg; d->warn = !strcmp(t, "Warning"); kprintf("dialog: %s: %s\n", t, m ? m : "");
}
void dialog_input(const char *t, const char *init, const char *ok, void (*fn)(void *, const char *), void *arg) { dlg_t *d = dlg_new(t); if (!d) return; d->input = true; d->tfn = fn; d->arg = arg; strlcpy(d->b0, "Cancel", 28); strlcpy(d->b1, ok, 28); edit_set(&d->ed, init); d->ed.sel = 0; }
void sheet(const char *t, const char *const *it, int n, menu_fn fn, void *arg) { dlg_t *d = dlg_new(t); if (!d) return; d->n = MIN(n, 8); for (int i = 0; i < d->n; i++) strlcpy(d->items[i], it[i], 48); d->mfn = fn; d->arg = arg; }
static void dlg_pop(int btn) {
    dlg_t d = dlgs[--nd]; char *txt = d.input && d.ed.s ? kstrdup(d.ed.s) : NULL; edit_free(&d.ed); U.focus = 0; U.active = 0; U.dirty = true;
    if (d.mfn) { if (btn >= 0) d.mfn(d.arg, btn); } else if (d.input) { if (btn == 1 && d.tfn && txt) d.tfn(d.arg, txt); } else if (d.fn) d.fn(d.arg, btn);
    kfree(txt); kfree(d.msg);
}
static void draw_dialogs(int kb) {
    for (int i = 0; i < nd; i++) {
        dlg_t *d = &dlgs[i]; bool top = i == nd - 1; u32 el = now_ms() - d->t0; float k = MIN(el / 160.0f, 1.0f); k = 1 - (1 - k) * (1 - k); if (k < 1) U.anim = true;
        U.enabled = top && el > 60; gfx_rect(&U.g, R(0, 0, U.W, U.H), with_a(0, (int)(120 * k))); int btn = -2;
        if (d->mfn) {                                                                   /* bottom sheet */
            int rh = 56, h = 62 + d->n * rh + 22; rect_t r = R(0, U.H - (int)(h * k), U.W, h + 40); gfx_rrect(&U.g, r, 28, T.card); text_box(&U.g, F_BOLD, 18, R(26, r.y + 14, U.W - 52, 36), d->title, TA_LEFT, T.sub);
            for (int m = 0; m < d->n; m++) { rect_t q = R(10, r.y + 56 + m * rh, U.W - 20, rh); if (ui_hit(ID(m), q)) btn = m; if (ui_held(ID(m))) gfx_rrect(&U.g, q, 16, with_a(T.sub, 40)); bool del = stristr(d->items[m], "delete") || stristr(d->items[m], "uninstall") || stristr(d->items[m], "erase"); text_box(&U.g, F_REG, 18, inset(q, 16), d->items[m], TA_LEFT, del ? T.danger : T.text); }
            if (U.enabled && U.released && U.clicks && U.my < r.y && U.py < r.y && (i32)(U.press_t - d->t0) > 0) btn = -1;      /* not the finger that is still down from the long press */
        } else {
            int w = MIN(U.W - 44, 420), iw = w - 52, mh = d->input ? 62 : text_para(NULL, F_REG, 17, R(0, 0, iw, 0), d->msg, TA_LEFT, 0, 1.42f), top_h = d->warn ? 74 : 26, h = top_h + 36 + mh + 28 + 50 + 22, avail = U.H - kb;
            rect_t r = R((U.W - w) / 2, (avail - h) / 2 + (int)((1 - k) * 26), w, h); U.g.alpha = (int)(256 * k); gfx_shadow(&U.g, r, 28, 14, 60); gfx_rrect(&U.g, r, 28, T.card);
            if (d->warn) { warn_icon(&U.g, r.x + w / 2.0f, r.y + 44, 40); text_box(&U.g, F_BOLD, 22, R(r.x + 26, r.y + top_h, iw, 32), d->title, TA_CENTER, T.text); } else text_box(&U.g, F_BOLD, 21, R(r.x + 26, r.y + top_h, iw, 28), d->title, TA_LEFT, T.text);
            int y = r.y + top_h + 42;
            if (d->input) { u32 id = ID(100 + i); if (top && el < 400 && !U.focus) { U.focus = id; U.touch_kb = true; } if (ui_field(id, R(r.x + 24, y, w - 48, 50), &d->ed, "", 0)) btn = 1; }
            else text_para(&U.g, F_REG, 17, R(r.x + 26, y, iw, mh), d->msg, d->warn ? TA_CENTER : TA_LEFT, T.dark ? 0xFFC9CDE0 : 0xFF3B4059, 1.42f);
            int by = r.y + h - 72; bool two = d->b1[0]; int bw = two ? (w - 48 - 12) / 2 : w - 48;
            if (ui_button(ID(200), R(r.x + 24, by, bw, 50), d->b0, two ? BTN_GHOST : BTN_FILL)) btn = 0;
            bool danger = stristr(d->b1, "delete") || stristr(d->b1, "uninstall") || stristr(d->b1, "erase");
            if (two && ui_button(ID(201), R(r.x + 24 + bw + 12, by, bw, 50), d->b1, danger ? BTN_DANGER : BTN_FILL)) btn = 1;
            if (top && ui_key(KEY_ENTER)) btn = two ? 1 : 0;
            U.g.alpha = 256;
        }
        if (top && ui_key(KEY_ESC)) btn = -1;
        if (btn != -2) { dlg_pop(btn); return; }
    }
}

/* ---- long file work ---- */
static struct { char title[80]; int (*work)(void *); void (*done)(void *, int); void *arg; u64 plan, start; volatile bool on, finished; int rc; u32 t0; } bz;
static void busy_thread(void *a) { bz.rc = bz.work(bz.arg); bz.finished = true; ev_kick(); }
void busy(const char *t, u64 bytes, int (*work)(void *), void *arg, void (*done)(void *, int)) {
    if (bz.on) { toast("Still busy with the last one"); return; }
    strlcpy(bz.title, t, sizeof bz.title); bz.work = work; bz.done = done; bz.arg = arg; bz.plan = MAX(bytes, 1ull); bz.start = g_io_bytes; bz.t0 = now_ms(); bz.finished = false; bz.on = true; U.dirty = true;
    if (!thread_new("files", busy_thread, NULL, PRIO_WORK, 65536)) { bz.on = false; done(arg, E_NOMEM); }
}
static void draw_busy(void) {
    if (!bz.on) return;
    if (bz.finished) { bz.on = false; bz.done(bz.arg, bz.rc); U.dirty = true; return; }
    U.anim = true; if (now_ms() - bz.t0 < 150) return;                                  /* quick jobs need no window */
    float p = MIN((float)(g_io_bytes - bz.start) / (float)bz.plan, 0.99f); int w = MIN(U.W - 44, 420); rect_t r = R((U.W - w) / 2, U.H / 2 - 70, w, 128); gfx_rect(&U.g, R(0, 0, U.W, U.H), 0x70000000); gfx_rrect(&U.g, r, 28, T.card);
    text_box(&U.g, F_BOLD, 18, R(r.x + 26, r.y + 22, w - 110, 28), bz.title, TA_LEFT, T.text); char b[12]; snprintf(b, sizeof b, "%d%%", (int)(p * 100)); text_box(&U.g, F_REG, 16, R(r.x + w - 86, r.y + 22, 60, 28), b, TA_RIGHT, T.sub); ui_progress(R(r.x + 26, r.y + 76, w - 52, 8), p, T.line, T.accent);
}

/* ---- wallpaper ---- */
static void blob(gc_t *g, float x, float y, float r, u32 c) { u32 cs[2] = { c, c & 0xFFFFFF }; paint_t p = { .kind = PAINT_RADIAL, .alpha = 255, .x0 = x, .y0 = y, .r = r, .ns = 2, .cols = cs }; gfx_fill_noaa(g, R(x - r, y - r, 2 * r, 2 * r), &p); }
static void make_wall(void) {
    static const u32 st[4][5] = { { 0xFF10163F, 0xFF243B9B, 0xC04C6FFF, 0xA01FC7B4, 0x90A25BFF }, { 0xFF2A1033, 0xFF93345C, 0xC0FF8A5C, 0xA0FFC15E, 0x90D0479A }, { 0xFF06251F, 0xFF125B4A, 0xC02FBF86, 0xA0B8E05A, 0x9023A7C9 }, { 0xFF07080F, 0xFF161B2E, 0x902E3A6B, 0x80374A7C, 0x70513A78 } };
    int id = CLAMP(conf_int("wallpaper", 0), 0, 3); if (id == wall_id && wall && wall->w == U.W && wall->h == U.H) return;
    bmp_free(wall); wall = bmp_new(U.W, U.H); wall_id = id; if (!wall) return;
    wall->opaque = true; gc_t g = gc_for(wall); paint_t p = grad_v(0, U.H, st[id]); gfx_fill_noaa(&g, R(0, 0, U.W, U.H), &p);
    blob(&g, U.W * 0.15f, U.H * 0.18f, U.W * 0.75f, st[id][2]); blob(&g, U.W * 0.98f, U.H * 0.42f, U.W * 0.7f, st[id][3]); blob(&g, U.W * 0.25f, U.H * 0.9f, U.W * 0.85f, st[id][4]);
}

/* ---- apps ---- */
app_t *app_top(void) { return at_home ? NULL : apps; }
static void snap(app_t *a) {                                                            /* small picture for Recent apps */
    if (!a || !U.scr) return;
    int h = U.H - (a->fullscreen ? 0 : SB) - NB, y = a->fullscreen ? 0 : SB; bitmap_t v = { U.W, h, U.scr->stride, U.scr->px + y * U.scr->stride, true }; bmp_free(a->shot); a->shot = img_scale(&v, U.W * 11 / 20, h * 11 / 20);
}
static void unlink_app(app_t *a) { for (app_t **p = &apps; *p; p = &(*p)->next) if (*p == a) { *p = a->next; break; } }
static void focus_change(void) { U.focus = 0; U.active = 0; U.dirty = true; }
app_t *app_open(const appdef_t *d, const char *arg) {
    app_t *a = NULL, *prev = app_top(); char key[128]; snprintf(key, sizeof key, "%s:%s", d->id, d->multi && arg ? arg : "");
    for (app_t *p = apps; p; p = p->next) if (!strcmp(p->key, key)) a = p;
    if (prev && prev != a) snap(prev);
    if (!a) { a = kzalloc(sizeof *a); if (!a) { toast("Not enough memory"); return NULL; } a->def = d; strlcpy(a->key, key, sizeof a->key); strlcpy(a->title, d->name, sizeof a->title); a->next = apps; apps = a; a->opened = now_ms(); d->open(a, arg); }
    else { unlink_app(a); a->next = apps; apps = a; if (arg) d->open(a, arg); }
    if (prev != a) a->opener = prev; a->from = R(U.px - 38, U.py - 38, 76, 76); at_home = recents = shade = false; focus_change();
    if (prev != a && !a->closing) { tr.kind = 1; tr.a = a; tr.t0 = now_ms(); tr.from = a->from; tr.ready = false; }
    kprintf("app: open %s\n", a->key); return a;
}
static void app_free(app_t *a) { unlink_app(a); for (app_t *p = apps; p; p = p->next) if (p->opener == a) p->opener = a->opener; if (a->def->close) a->def->close(a); bmp_free(a->shot); if (tr.a == a) tr.kind = 0; kfree(a); }
void app_close(app_t *a) { a->closing = true; U.dirty = true; ev_kick(); }                /* freed at the end of the frame */
static void reap_apps(void) {
    for (app_t *a = apps, *n; a; a = n) { n = a->next; if (!a->closing) continue; bool top = a == apps && !at_home; app_t *op = a->opener; kprintf("app: close %s\n", a->key); app_free(a); if (top) { at_home = !op; if (op) { unlink_app(op); op->next = apps; apps = op; } focus_change(); } }
    if (!apps) at_home = true;
}
void go_home(void) { app_t *a = app_top(); recents = shade = false; if (a) { snap(a); tr.kind = 2; tr.a = a; tr.t0 = now_ms(); tr.from = a->from; at_home = true; } home_sc.y = 0; focus_change(); }
void shell_end(int act) { end_act = act; U.dirty = true; ev_kick(); }
static void back(void) {
    if (shade) { shade = false; return; }
    if (recents) { recents = false; return; }
    if (U.focus && U.touch_kb) { U.focus = 0; return; }
    app_t *a = app_top(); if (!a) return;
    U.focus = 0; if (!a->def->back || !a->def->back(a)) app_close(a);
}

/* ---- developer mode ---- */
static int dev = -1;
bool dev_mode(void) { if (dev < 0) dev = conf_int("developer_mode", 0); return dev; }
void set_dev_mode(bool on) { dev = on; conf_set_int("developer_mode", on); kprintf("developer mode %s\n", on ? "on" : "off"); }

/* ---- status bar, navigation bar ---- */
static void status_bar(bool light) {
    u32 c = light ? 0xFFFFFFFF : T.text; datetime_t t; rtc_now(&t); char b[16]; snprintf(b, sizeof b, "%02d:%02d", t.hour, t.min);
    text_box(&U.g, F_BOLD, 15, R(18, 2, 80, SB - 2), b, TA_LEFT, c); int x = U.W - 18;
    int ns = net_status(); if (ns) { icon_at(&U.g, ns == 2 ? IC_WIFI : IC_WIFI_OFF, x - 18, 8, 18, ns == 2 ? c : with_a(c, 140)); x -= 26; }
    if (dev_mode()) { icon_at(&U.g, IC_CODE, x - 18, 8, 18, c); x -= 26; }
    if (!shade && U.enabled && !nd && ((U.pressed && U.my < SB) || (U.down && U.py < SB && U.my > SB + 20))) { shade = true; shade_t = 0; U.active = 1; U.moved = true; }
}
static void nav_bar(bool light, u32 bg) {
    rect_t r = R(0, U.H - NB, U.W, NB); if (bg) gfx_rect(&U.g, r, bg);
    u32 c = light ? 0xFFFFFFFF : T.text; int w = U.W / 3; float y = r.y + NB / 2.0f; static const u8 k[3] = { 0, 1, 2 };
    for (int i = 0; i < 3; i++) {
        rect_t q = R(i * w, r.y, w, NB); float x = q.x + w / 2.0f; if (ui_held(ID(k[i]))) gfx_circle(&U.g, x, y, 22, with_a(c, 40));
        if (i == 0) { pt_t p[3] = { { x + 6, y - 9 }, { x + 6, y + 9 }, { x - 9, y } }; gfx_poly(&U.g, p, 3, c); } else if (i == 1) gfx_ring(&U.g, x, y, 9, 2.4f, c); else gfx_rrect_line(&U.g, R(x - 8, y - 8, 17, 17), 4, 2.4f, c);
        if (ui_hit(ID(k[i]), q)) { if (i == 0) back(); else if (i == 1) go_home(); else { if (app_top()) snap(app_top()); recents = !recents; shade = false; rec_x = 0; focus_change(); } }
    }
}

/* ---- on-screen keyboard ---- */
static int kb_h(void) { return U.focus && U.touch_kb ? 236 : 0; }
static bool kb_shift, kb_sym;
static void soft(int key, u32 ch) { ev_push((event_t){ .type = EV_KEY, .key = (u16)key, .ch = ch, .mods = 0x80 }); }
static void keyboard(void) {
    int h = kb_h(); if (!h) return;
    static const char *const rows[2][3] = { { "qwertyuiop", "asdfghjkl", "zxcvbnm" }, { "1234567890", "@#$%&-+()/", "*\"':;!?=" } };
    rect_t r = R(0, U.H - NB - h, U.W, h); gfx_rect(&U.g, r, T.dark ? 0xFF141724 : 0xFFDFE3EE); u32 key = T.dark ? 0xFF2B3044 : 0xFFFFFFFF, key2 = T.dark ? 0xFF1F2333 : 0xFFC9CFDF; int kh = (h - 14) / 4;
    bool en = U.enabled; if (U.pressed && in_rect(r, U.mx, U.my)) U.active = ID(999);
    for (int y = 0; y < 3; y++) {
        const char *s = rows[kb_sym][y]; int n = strlen(s), kw = (U.W - 8) / 10, x0 = (U.W - n * kw) / 2;
        for (int i = 0; i < n; i++) {
            rect_t q = R(x0 + i * kw, r.y + 6 + y * kh, kw, kh); char c = s[i]; if (kb_shift && c >= 'a' && c <= 'z') c -= 32;
            u32 id = ID(100 + y * 16 + i); bool hit = ui_hit(id, q); rect_t v = R(q.x + 3, q.y + 4, q.w - 6, q.h - 8); gfx_rrect(&U.g, v, 9, ui_held(id) ? T.accent : key); char t[2] = { c, 0 }; text_box(&U.g, F_REG, 21, v, t, TA_CENTER, ui_held(id) ? T.on_accent : T.text);
            if (hit) { soft(s[i], (u8)c); kb_shift = false; }
        }
        if (y == 2) {
            int sw = (U.W - n * kw) / 2 - 4; rect_t a = R(4, r.y + 6 + y * kh, sw, kh), b = R(U.W - 4 - sw, a.y, sw, kh);
            rect_t va = R(a.x + 2, a.y + 4, a.w - 6, a.h - 8), vb = R(b.x + 4, b.y + 4, b.w - 6, b.h - 8);
            gfx_rrect(&U.g, va, 9, kb_shift ? T.accent : key2); icon_at(&U.g, IC_UP, va.x + va.w / 2.0f - 10, va.y + va.h / 2.0f - 10, 20, kb_shift ? T.on_accent : T.text); if (ui_hit(ID(1), a)) kb_shift = !kb_shift;
            static u32 rep; bool hb = ui_hit(ID(2), b); gfx_rrect(&U.g, vb, 9, ui_held(ID(2)) ? T.accent : key2); icon_at(&U.g, IC_BACK, vb.x + vb.w / 2.0f - 11, vb.y + vb.h / 2.0f - 11, 22, T.text);
            if (ui_held(ID(2)) && now_ms() - U.press_t > 450) { if (now_ms() - rep > 55) { soft(KEY_BACKSPACE, 0); rep = now_ms(); } U.press_t = MIN(U.press_t, now_ms() - 451); } else if (hb && now_ms() - U.press_t < 600) soft(KEY_BACKSPACE, 0);
        }
    }
    int y = r.y + 6 + 3 * kh, x = 4; static const int wd[5] = { 74, 48, 0, 48, 82 }; int spw = U.W - 8 - 74 - 48 - 48 - 82;
    for (int i = 0; i < 5; i++) {
        int w = wd[i] ? wd[i] : spw; rect_t q = R(x, y, w, kh), v = R(x + 3, y + 4, w - 6, kh - 8); x += w; u32 id = ID(10 + i); bool hit = ui_hit(id, q); gfx_rrect(&U.g, v, 9, i == 4 ? T.accent : ui_held(id) ? T.accent : i == 0 ? key2 : key);
        if (i == 4) icon_at(&U.g, IC_CHECK, v.x + v.w / 2.0f - 11, v.y + v.h / 2.0f - 11, 22, T.on_accent); else text_box(&U.g, F_REG, i == 0 ? 15 : 20, v, i == 0 ? (kb_sym ? "abc" : "?123") : i == 1 ? "," : i == 2 ? "" : ".", TA_CENTER, T.text);
        if (hit) { if (i == 0) kb_sym = !kb_sym; else if (i == 1) soft(',', ','); else if (i == 2) soft(' ', ' '); else if (i == 3) soft('.', '.'); else soft(KEY_ENTER, '\n'); }
    }
    U.enabled = en;
}

/* ---- home screen ---- */
static void pkg_menu(void *arg, int it) {
    pkg_t *p = pkg_find(arg); if (p) { if (it == 0) pkg_launch(p); else if (it == 1) { char a[140]; snprintf(a, sizeof a, "app:%s", p->id); app_open(&APP_SETTINGS, a); } else if (it == 2) { char a[140]; snprintf(a, sizeof a, "uninstall:%s", p->id); app_open(&APP_SETTINGS, a); } }
    kfree(arg);
}
static bool home_icon(u32 id, int x, int y, int cw, int isz, int tile, const bitmap_t *ic, const char *name) {
    rect_t cell = R(x, y, cw, isz + 34), r = R(x + (cw - isz) / 2, y, isz, isz); bool hit = ui_hit(id, cell); if (ui_held(id)) r = inset(r, 3);
    if (ic) gfx_blit_scaled(&U.g, ic, r, 255, r.w * 0.24f); else tile_draw(&U.g, tile, r);
    text_box(&U.g, F_REG, 14, R(x + 2, y + isz + 6, cw - 4, 22), name, TA_CENTER, 0xFFFFFFFF); return hit;
}
static void draw_home(void) {
    if (wall) gfx_blit(&U.g, wall, 0, 0, 255);
    datetime_t t; rtc_now(&t); static const char *const dn[] = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }, *const mn[] = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" };
    int dock_h = 92; rect_t v = R(0, SB, U.W, U.H - SB - NB - dock_h); clipsave_t c = ui_scroll_begin(ID(0), &home_sc, v); int y = SB + 22 - (int)home_sc.y, x = 18, w = U.W - 36; char b[64];
    snprintf(b, sizeof b, "%02d:%02d", t.hour, t.min); text_at(&U.g, F_BOLD, 60, x + 8, y + 52, b, -1, 0xFFFFFFFF); snprintf(b, sizeof b, "%s, %s %d", dn[t.wday], mn[t.month - 1], t.day); text_at(&U.g, F_REG, 17, x + 11, y + 82, b, -1, 0xE0FFFFFF); y += 110;
    /* the phone starts on Files */
    static const struct { const appdef_t *d; const char *n; int t; } fl[4] = { { &APP_GOOGLE, "Google", TILE_GOOGLE }, { &APP_GAMES, "Games", TILE_GAMES }, { &APP_NOTES, "Notes", TILE_NOTES }, { &APP_UNKNOWN, "Unknown sources", TILE_UNKNOWN } };
    int ch = 292; gfx_rrect(&U.g, R(x, y, w, ch), 30, 0x3CFFFFFF); text_at(&U.g, F_BOLD, 22, x + 22, y + 38, "Files", -1, 0xFFFFFFFF);
    for (int i = 0; i < 4; i++) {
        int hw = (w - 36) / 2; rect_t q = R(x + 12 + (i & 1) * (hw + 12), y + 56 + (i / 2) * 114, hw, 104); u32 id = ID(10 + i); bool hit = ui_hit(id, q); gfx_rrect(&U.g, q, 22, ui_held(id) ? 0x50FFFFFF : 0x2CFFFFFF);
        tile_draw(&U.g, fl[i].t, R(q.x + 14, q.y + 13, 46, 46)); text_box(&U.g, F_BOLD, 16, R(q.x + 14, q.y + 66, q.w - 20, 28), fl[i].n, TA_LEFT, 0xFFFFFFFF); if (i == 3 && !dev_mode()) icon_at(&U.g, IC_LOCK, q.x + q.w - 36, q.y + 14, 20, 0xC0FFFFFF);
        if (hit) app_open(fl[i].d, NULL);
    }
    y += ch + 18; int n = 0; for (int i = 0; i < g_npkg; i++) if (!g_pkg[i].system) n++;
    if (n) {
        int cw = (w - 8) / 4, rows = (n + 3) / 4, k = 0, ah = 54 + rows * 104 + 6; gfx_rrect(&U.g, R(x, y, w, ah), 30, 0x3CFFFFFF); text_at(&U.g, F_BOLD, 22, x + 22, y + 38, "Apps", -1, 0xFFFFFFFF);
        for (int i = 0; i < g_npkg; i++) { pkg_t *p = &g_pkg[i]; if (p->system) continue; int cx = x + 4 + (k % 4) * cw, cy = y + 56 + (k / 4) * 104; u32 id = ID(100 + i); if (home_icon(id, cx, cy, cw, 60, p->type == PK_APK ? TILE_APK : TILE_SAPP, p->icon, p->label)) pkg_launch(p); if (U.longp && U.active == id) { static const char *const it[] = { "Open", "App info", "Uninstall" }; sheet(p->label, it, 3, pkg_menu, kstrdup(p->id)); } k++; }
        y += ah + 18;
    }
    ui_scroll_end(&home_sc, v, c, y + (int)home_sc.y - SB);
    /* dock */
    int dy = U.H - NB - dock_h; gfx_rrect(&U.g, R(x, dy + 2, w, dock_h - 10), 28, 0x46FFFFFF); static const struct { int t; const char *n; } dk[2] = { { TILE_FILES, "Storage" }, { TILE_SETTINGS, "Settings" } };
    int cw = w / 2; for (int i = 0; i < 2; i++) { rect_t q = R(x + i * cw, dy + 2, cw, dock_h - 10); u32 id = ID(50 + i); bool hit = ui_hit(id, q); int s = ui_held(id) ? 42 : 46; tile_draw(&U.g, dk[i].t, R(q.x + (cw - s) / 2, q.y + 9 + (46 - s) / 2, s, s)); text_box(&U.g, F_REG, 12, R(q.x, q.y + 57, cw, 18), dk[i].n, TA_CENTER, 0xFFFFFFFF); if (hit) app_open(i ? &APP_SETTINGS : &APP_FILES, NULL); }
}

/* ---- recent apps ---- */
static void draw_recents(void) {
    if (wall) gfx_blit(&U.g, wall, 0, 0, 255);
    gfx_rect(&U.g, R(0, 0, U.W, U.H), 0x90000010); int n = 0; for (app_t *a = apps; a; a = a->next) n++;
    if (!n) { text_box(&U.g, F_REG, 18, R(0, 0, U.W, U.H), "No recent apps", TA_CENTER, 0xC0FFFFFF); if (U.released && U.clicks && U.my < U.H - NB && U.my > SB) recents = false; return; }
    int cw = U.W * 11 / 20, ch = (U.H - SB - NB) * 11 / 20, top = (U.H - ch) / 2 - 6, i = 0; float max = (float)(n - 1) * (cw + 22); static bool dragv;
    if (U.pressed) dragv = false;
    if (U.down && U.moved) { if (ABS_(U.my - U.py) > ABS_(U.mx - U.px) * 2 && U.py > top) dragv = true; if (!dragv) rec_x -= U.dx; }
    if (ui_key(KEY_RIGHT)) rec_x += cw + 22;
    if (ui_key(KEY_LEFT)) rec_x -= cw + 22;
    rec_x = CLAMP(rec_x - U.wheel * -40.0f, 0.0f, max);
    for (app_t *a = apps; a; a = a->next, i++) {
        rect_t r = R((U.W - cw) / 2 + i * (cw + 22) - rec_x, top, cw, ch); if (r.x > U.W || r.x + cw < 0) continue;
        if (dragv && in_rect(r, U.px, U.py)) { r.y += MIN(U.my - U.py, 0); if (U.released && U.py - U.my > 110) { app_close(a); continue; } }
        gfx_shadow(&U.g, r, 24, 16, 80); if (a->shot) gfx_blit_scaled(&U.g, a->shot, r, 255, 24); else gfx_rrect(&U.g, r, 24, T.bg);
        if (a->icon) gfx_blit_scaled(&U.g, a->icon, R(r.x + 4, r.y - 42, 32, 32), 255, 8); else tile_draw(&U.g, a->def->tile, R(r.x + 4, r.y - 42, 32, 32));
        text_box(&U.g, F_BOLD, 16, R(r.x + 46, r.y - 42, cw - 90, 32), a->title, TA_LEFT, 0xFFFFFFFF); u32 id = ID(2 * i);
        if (ui_hit(id, r)) { unlink_app(a); a->next = apps; apps = a; recents = at_home = false; focus_change(); return; }
        if (ui_icon_btn(ID(2 * i + 1), R(r.x + cw - 40, r.y - 46, 40, 40), IC_CLOSE, 0xFFFFFFFF)) { app_close(a); return; }
    }
    if (ui_button(ID(900), R(U.W / 2 - 70, top + ch + 26, 140, 44), "Close all", BTN_GHOST)) { for (app_t *a = apps; a; a = a->next) a->closing = true; recents = false; at_home = true; }
}

/* ---- quick settings ---- */
static void power_menu(void *a, int i) { shell_end(i == 0 ? ACT_POWEROFF : ACT_RESTART); }
void show_power_menu(void) { static const char *const it[] = { "Power off", "Restart" }; sheet("Power", it, 2, power_menu, NULL); }
static void draw_shade(void) {
    if (!shade && shade_t <= 0) return;
    float goal = shade ? 1 : 0; if (shade_t != goal) { shade_t += CLAMP(goal - shade_t, -U.dt * 7 - 0.02f, U.dt * 7 + 0.02f); U.anim = true; }
    int h = 322, y0 = (int)((shade_t - 1) * h); gfx_rect(&U.g, R(0, 0, U.W, U.H), with_a(0, (int)(shade_t * 110))); rect_t r = R(0, y0 - 30, U.W, h + 30); gfx_rrect(&U.g, r, 28, T.card);
    text_box(&U.g, F_BOLD, 20, R(24, y0 + 40, 200, 30), "Quick settings", TA_LEFT, T.text); if (ui_icon_btn(ID(1), R(U.W - 66, y0 + 34, 44, 44), IC_POWER, T.text)) { shade = false; show_power_menu(); }
    if (ui_icon_btn(ID(2), R(U.W - 114, y0 + 34, 44, 44), IC_SETTINGS, T.text)) { shade = false; app_open(&APP_SETTINGS, NULL); }
    bool net = net_status() == 2, snd = g_volume > 0; struct { const char *n, *s; int ic; bool on; } q[4] = { { "Network", net_text(), net ? IC_WIFI : IC_WIFI_OFF, net }, { "Dark mode", T.dark ? "On" : "Off", IC_MOON, T.dark }, { "Sound", snd ? "On" : "Muted", snd ? IC_SOUND : IC_MUTE, snd }, { "Developer mode", dev_mode() ? "On" : "Off", IC_CODE, dev_mode() } };
    for (int i = 0; i < 4; i++) {
        if (i == 2 && !snd_ready()) continue;
        int w = (U.W - 48 - 12) / 2; rect_t b = R(24 + (i & 1) * (w + 12), y0 + 92 + (i / 2) * 74, w, 64); bool hit = ui_hit(ID(10 + i), b); u32 fg = q[i].on ? T.on_accent : T.text; gfx_rrect(&U.g, b, 22, q[i].on ? T.accent : T.card2); icon_at(&U.g, q[i].ic, b.x + 14, b.y + 20, 24, fg);
        text_box(&U.g, F_BOLD, 15, R(b.x + 48, b.y + 11, w - 54, 22), q[i].n, TA_LEFT, fg); text_box(&U.g, F_REG, 13, R(b.x + 48, b.y + 33, w - 54, 20), q[i].s, TA_LEFT, with_a(fg, 200));
        if (hit) { if (i == 0) { shade = false; app_open(&APP_SETTINGS, "network"); } else if (i == 1) { theme_set(!T.dark); conf_set_int("dark", T.dark); } else if (i == 2) { g_volume = snd ? 0 : 60; conf_set_int("volume", g_volume); } else set_dev_mode(!dev_mode()); }
    }
    if (snd_ready()) { float v = g_volume / 100.0f; u32 sid = ID(20); icon_at(&U.g, IC_SOUND, 28, y0 + 254, 24, T.sub); if (ui_slider(sid, R(58, y0 + 244, U.W - 84, 44), &v)) g_volume = (int)(v * 100 + 0.5f);
    if (U.released && U.active == sid) conf_set_int("volume", g_volume); }
    gfx_rrect(&U.g, R(U.W / 2 - 22, y0 + h - 14, 44, 5), 2.5f, T.line);
    if (shade && U.released && ((U.clicks && U.my > y0 + h && U.py > y0 + h) || U.py - U.my > 60)) shade = false;
}
static void draw_volume(void) {                                                         /* shown after the volume keys */
    static u32 t; static bool on; if (!snd_ready()) return; if (ui_key(KEY_VOLUP)) { g_volume = MIN(g_volume + 10, 100); t = now_ms(); on = true; conf_set_int("volume", g_volume); } if (ui_key(KEY_VOLDOWN)) { g_volume = MAX(g_volume - 10, 0); t = now_ms(); on = true; conf_set_int("volume", g_volume); } if (ui_key(KEY_MUTE)) { g_volume = g_volume ? 0 : 60; t = now_ms(); on = true; }
    if (!on || now_ms() - t > 1500) { on = false; return; } U.anim = true;
    rect_t r = R(U.W - 62, U.H / 2 - 110, 44, 200); gfx_shadow(&U.g, r, 22, 8, 60); gfx_rrect(&U.g, r, 22, T.card); int h = (r.h - 50) * g_volume / 100; gfx_rrect(&U.g, R(r.x + 18, r.y + 16, 8, r.h - 60), 4, T.line); if (h > 6) gfx_rrect(&U.g, R(r.x + 18, r.y + 16 + r.h - 60 - h * (r.h - 60) / (r.h - 50), 8, h * (r.h - 60) / (r.h - 50)), 4, T.accent); icon_at(&U.g, g_volume ? IC_SOUND : IC_MUTE, r.x + 11, r.y + r.h - 36, 22, T.text);
}

/* ---- transitions ---- */
static float ease(float t) { t = CLAMP(t, 0.0f, 1.0f); return 1 - (1 - t) * (1 - t) * (1 - t); }
static void draw_app(app_t *a, rect_t r) { clipsave_t c = ui_clip(r); gfx_rect(&U.g, r, a->bg ? a->bg : T.bg); a->def->frame(a, r); ui_unclip(c); }
static bool transition(void) {
    float k = (now_ms() - tr.t0) / (tr.kind == 1 ? 210.0f : 180.0f); if (!tr.kind) return false;
    if (k >= 1 || !tr.a) { tr.kind = 0; return false; }
    U.anim = true; rect_t full = R(0, SB, U.W, U.H - SB - NB); float e = ease(k); if (tr.kind == 2) e = 1 - e;
    bool en = U.enabled; U.enabled = false; draw_home(); U.enabled = en;
    rect_t f = tr.from, r = R(f.x + (full.x - f.x) * e, f.y + (full.y - f.y) * e, f.w + (full.w - f.w) * e, f.h + (full.h - f.h) * e); int al = (int)(255 * MIN(1.0f, e * 2.2f)); const bitmap_t *src = NULL; bitmap_t view;
    if (tr.kind == 1) {
        if (!off || off->w != U.W || off->h != U.H) { bmp_free(off); off = bmp_new(U.W, U.H); if (off) off->opaque = true; }
        if (off) { if (!tr.ready) { gc_t g = U.g; bool a0 = U.anim; U.g = gc_for(off); U.enabled = false; draw_app(tr.a, full); U.g = g; U.enabled = en; U.anim = a0; tr.ready = true; } view = (bitmap_t){ U.W, full.h, off->stride, off->px + full.y * off->stride, true }; src = &view; }
    } else src = tr.a->shot;
    if (src) gfx_blit_scaled(&U.g, src, r, al, 26 * (1 - e) + 6);
    return true;
}

/* ---- main loop ---- */
static void close_all(void) { for (app_t *a = apps, *n; a; a = n) { n = a->next; app_free(a); } apps = NULL; at_home = true; while (nd) { edit_free(&dlgs[nd - 1].ed); kfree(dlgs[--nd].msg); } }
extern void net_start(void), surf_init(void);
int shell_run(void) {
    conf_reload(); dev = -1; theme_set(conf_int("dark", 0)); g_volume = conf_int("volume", 60); int want = CLAMP(conf_int("height", 800), 560, 1200); if (want != U.H) ui_resize(480, want);
    wall_id = -1; make_wall(); pkg_scan(); surf_init(); net_start(); snd_init(); at_home = true; recents = shade = false; end_act = 0; toast_s[0] = 0; ui_flush_input();
    if (g_os.h.flags & OSF_FRESH) { g_os.h.flags &= ~OSF_FRESH; osd_put_header(); toast("Welcome to SansasOS"); }
    kprintf("shell: home\n"); int minute = -1;
    for (;;) {
        bool due = ui_wait(500); datetime_t t; rtc_now(&t); if (!due && t.min == minute) continue;
        minute = t.min; { extern void google_poll(void); google_poll(); } ui_begin();
        for (int i = 0; i < U.nkeys; i++) if (!(U.keys[i].mods & 0x80) && U.keys[i].ch >= 32) U.touch_kb = false;                /* typing on the real keyboard hides the soft one */
        if (ui_key(KEY_F(2)) || (key_down(KEY_POWER) && key_down(KEY_VOLUP))) shell_end(ACT_MENU);       /* the kernel takes over */
        if (!nd && !bz.on) { if (ui_key(KEY_SUPER) || ui_key(KEY_F(3))) go_home(); if (ui_key(KEY_F(4))) { if (app_top()) snap(app_top()); recents = !recents; focus_change(); } if (ui_key(KEY_POWER)) show_power_menu(); if (ui_key(KEY_ESC)) back(); }
        make_wall(); int kb = kb_h(); app_t *a = app_top(); bool modal = nd > 0 || shade || shade_t > 0.01f || bz.on; bool kbtouch = kb && U.my > U.H - NB - kb && (U.down || U.released) && U.py > U.H - NB - kb;
        bool light = true, tran = transition();
        if (!tran) {
            U.enabled = !modal && !kbtouch;
            if (recents) { U.enabled = !modal && !(U.py > U.H - NB) && U.py > SB; draw_recents(); }
            else if (!a) draw_home();
            else { rect_t r = a->fullscreen ? R(0, 0, U.W, U.H - NB - kb) : R(0, SB, U.W, U.H - SB - NB - kb); if (!a->fullscreen) gfx_rect(&U.g, R(0, 0, U.W, SB), a->bg ? a->bg : T.bg); draw_app(a, r); light = a->dark_bg || T.dark; }
        }
        a = app_top(); U.enabled = !modal; U.clip = R(0, 0, U.W, U.H); if (!(a && a->fullscreen && !recents)) status_bar(light);
        U.enabled = !nd; if (!nd) keyboard();
        U.enabled = !nd && !bz.on; nav_bar(light, a && !recents && !tran ? (a->bg ? a->bg : T.bg) : 0);
        U.enabled = !nd && !bz.on; draw_shade(); draw_volume(); draw_busy(); draw_dialogs(kb); if (nd) { U.enabled = true; keyboard(); }
        draw_toast(); ui_end();
        if (U.pressed && U.last_focus && U.focus == U.last_focus && !kb) U.touch_kb = true;
        reap_apps();
        if (end_act && !(bz.on && !bz.finished)) { int act = end_act; bz.on = false; close_all(); sleep_ms(120); return act; }
    }
}
