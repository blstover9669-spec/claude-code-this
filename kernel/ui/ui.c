/* Toolkit core: frame loop, input state, theme and widgets. */
#include "ui.h"
ui_t U; theme_t T;

theme_t theme_of(bool dark) {
    return dark ? (theme_t){ true, 0xFF0D0F18, 0xFF191C29, 0xFF232738, 0xFFF1F2F8, 0xFF989EB8, 0xFF2A2E41, 0xFF7F95FF, 0xFF0B1030, 0xFFFF6B6F, 0xFF45C98A, 0xFFFFB84D, 0xFF232738 }
             : (theme_t){ false, 0xFFF2F4FA, 0xFFFFFFFF, 0xFFEDF0F8, 0xFF14172B, 0xFF666C86, 0xFFE2E5F0, 0xFF3654F0, 0xFFFFFFFF, 0xFFD93A40, 0xFF22935B, 0xFFC77A08, 0xFFEDF0F8 };
}
void theme_set(bool dark) { T = theme_of(dark); U.dirty = true; }
void ui_resize(int w, int h) {
    video_canvas(w, h); if (g_vid.pw) { w = g_vid.cw; h = g_vid.ch; }
    bmp_free(U.scr); U.scr = bmp_new(w, h); if (!U.scr) panic("no memory for the screen");
    U.scr->opaque = true; U.W = w; U.H = h; U.dirty = true;
}
void ui_init(int w, int h) { theme_set(false); ui_resize(w, h); }
void ui_flush_input(void) { event_t e; while (ev_pop(&e)) {} U.down = U.pressed = U.released = false; U.active = 0; U.nkeys = 0; U.wheel = 0; U.clicks = 0; }

bool ui_wait(u32 idle) {
    u32 spent = now_ms() - U.now; if (spent > 8 && spent < 5000) sleep_ms(MIN(spent / 3, 15));      /* slow frames: leave time for downloads and apps, which run below the interface */
    for (u32 t0 = now_ms();;) {
        pointer_poll();
        if (U.dirty || ev_pending() || ((inb(0x3FD) & 1) && inb(0x3FD) != 0xFF)) return true;
        u32 n = now_ms();
        if (U.anim && (i32)(n - U.now) >= 15) return true;
        if (n - t0 >= idle && !U.anim) return false;
        ev_wait(U.anim ? MAX(1, 15 - (i32)(n - U.now)) : MIN(12u, idle - (n - t0)));     /* 12 ms: absolute pointers are polled */
    }
}
extern bool g_text_trace; bool g_ui_quiet;
static void test_hook(void) {                                                           /* serial 't' -> print the text of the next frame */
    if (g_text_trace) { kprintf("[t-end]\n"); g_text_trace = false; }
    if (inb(0x3FD) != 0xFF && (inb(0x3FD) & 1) && inb(0x3F8) == 't') { g_text_trace = true; kprintf("[t-start]\n"); U.dirty = true; }
}
void ui_begin(void) {
    bool want = g_text_trace; test_hook(); bool again = U.dirty && !want;
    u32 n = now_ms(); U.dt = MIN((n - U.now) / 1000.0f, 0.05f); U.now = n;
    U.pressed = U.released = U.longp = false; U.dx = U.dy = U.wheel = U.clicks = 0; U.nkeys = U.nups = 0; U.anim = false; U.dirty = again && g_text_trace;
    U.g = gc_for(U.scr); U.clip = R(0, 0, U.W, U.H); U.enabled = true;
    static event_t held; static bool have; event_t e;
    static u32 up_t; static int up_x, up_y; static bool longfired;
    while (have || ev_pop(&e)) {
        if (have) { e = held; have = false; }
        if ((e.type == EV_DOWN || e.type == EV_UP) && (U.pressed || U.released)) { held = e; have = true; U.dirty = true; break; }     /* one edge per frame */
        switch (e.type) {
        case EV_MOVE: U.dx += e.x - U.mx; U.dy += e.y - U.my; U.mx = e.x; U.my = e.y; break;
        case EV_DOWN: U.mx = U.px = e.x; U.my = U.py = e.y; U.dx = U.dy = 0; U.down = U.pressed = true; U.moved = false; U.press_t = e.t; U.active = 0; longfired = false; U.last_focus = U.focus; break;
        case EV_UP: U.mx = e.x; U.my = e.y; U.down = false; U.released = true;
            if (!U.moved) { U.clicks = e.t - up_t < 450 && ABS_(U.mx - up_x) < 24 && ABS_(U.my - up_y) < 24 ? 2 : 1; up_t = U.clicks == 2 ? 0 : e.t; up_x = U.mx; up_y = U.my; }
            break;
        case EV_WHEEL: U.wheel += e.wheel; break;
        case EV_KEY: if (U.nkeys < ARRAY_LEN(U.keys)) U.keys[U.nkeys++] = e; break;
        case EV_KEYUP: if (U.nups < ARRAY_LEN(U.ups)) U.ups[U.nups++] = e; break;
        }
    }
    if (U.down && (ABS_(U.mx - U.px) > 9 || ABS_(U.my - U.py) > 9)) U.moved = true;
    if (U.down && !U.moved && !longfired && n - U.press_t > 550) { U.longp = true; longfired = true; }
    if (U.down) U.anim = true;
}
void ui_end(void) {
    if (U.pressed || U.released || U.nkeys || U.wheel) U.dirty = true;                  /* show what the input changed */
    if (U.released) U.active = 0;
    if (!(g_ptr.abs && g_ptr.hostcur)) {                                                /* a touch dot, unless the VM window draws it */
        gc_t g = gc_for(U.scr); float r = U.down ? 9 : 11; gfx_circle(&g, g_ptr.x, g_ptr.y, r, U.down ? 0xB0FFFFFF : 0x60FFFFFF); gfx_ring(&g, g_ptr.x, g_ptr.y, r + 0.6f, 1.8f, 0xD0FFFFFF); gfx_ring(&g, g_ptr.x, g_ptr.y, r + 2, 1.2f, 0x80202430);
    }
    video_present(U.scr->px, U.scr->stride, 0, U.H);
}
bool ui_key(int k) { for (int i = 0; i < U.nkeys; i++) if (U.keys[i].key == k) { U.keys[i].key = 0; U.keys[i].ch = 0; return true; } return false; }

/* ---- hit testing ---- */
clipsave_t ui_clip(rect_t r) {
    clipsave_t s = { U.g, U.clip }; gc_clip(&U.g, r);
    int x0 = MAX(U.clip.x, r.x), y0 = MAX(U.clip.y, r.y), x1 = MIN(U.clip.x + U.clip.w, r.x + r.w), y1 = MIN(U.clip.y + U.clip.h, r.y + r.h);
    U.clip = R(x0, y0, MAX(x1 - x0, 0), MAX(y1 - y0, 0)); return s;
}
void ui_unclip(clipsave_t s) { U.g = s.g; U.clip = s.clip; }
bool ui_hit(u32 id, rect_t r) {
    if (!U.enabled) return false;
    if (U.pressed && in_rect(r, U.mx, U.my) && in_rect(U.clip, U.mx, U.my)) U.active = id;       /* later (inner) widgets win */
    return U.released && U.active == id && !U.moved && in_rect(r, U.mx, U.my);
}
bool ui_held(u32 id) { return U.enabled && U.active == id && U.down && !U.moved; }

/* ---- widgets ---- */
bool ui_button(u32 id, rect_t r, const char *s, int st) {
    bool hit = ui_hit(id, r), on = ui_held(id); u32 bg = T.accent, fg = T.on_accent;
    if (st == BTN_SOFT) { bg = mix(T.card, T.accent, 40); fg = T.dark ? mix(T.accent, 0xFFFFFFFF, 80) : T.accent; } else if (st == BTN_DANGER) { bg = T.danger; fg = T.dark ? 0xFF2A0608 : 0xFFFFFFFF; }
    else if (st == BTN_TEXT) { bg = 0; fg = T.accent; } else if (st == BTN_GHOST) { bg = T.card2; fg = T.text; }
    if (on) bg = bg ? mix(bg, T.dark ? 0xFFFFFFFF : 0xFF000000, 36) : with_a(T.accent, 40);
    if (bg) gfx_rrect(&U.g, r, MIN(r.h / 2.0f, 22), bg);
    text_box(&U.g, F_BOLD, r.h >= 40 ? 17 : 15, inset(r, 6), s, TA_CENTER, fg);
    return hit;
}
bool ui_icon_btn(u32 id, rect_t r, int ic, u32 c) {
    bool hit = ui_hit(id, r); float s = MIN(MIN(r.w, r.h) * 0.6f, 28); if (ui_held(id)) gfx_circle(&U.g, r.x + r.w / 2.0f, r.y + r.h / 2.0f, MIN(r.w, r.h) / 2.0f, with_a(c, 36));
    icon_at(&U.g, ic, r.x + (r.w - s) / 2, r.y + (r.h - s) / 2, s, c); return hit;
}
bool ui_toggle(u32 id, rect_t r, bool *on) {
    bool hit = ui_hit(id, r); if (hit) { *on = !*on; U.dirty = true; }
    int w = 50, h = 30; rect_t b = R(r.x + r.w - w, r.y + (r.h - h) / 2, w, h);
    gfx_rrect(&U.g, b, h / 2.0f, *on ? T.accent : mix(T.line, T.sub, 90)); gfx_circle(&U.g, *on ? b.x + w - h / 2.0f : b.x + h / 2.0f, b.y + h / 2.0f, h / 2.0f - 4, 0xFFFFFFFF);
    return hit;
}
bool ui_slider(u32 id, rect_t r, float *v) {
    bool ch = false; if (U.enabled && U.pressed && in_rect(r, U.mx, U.my) && in_rect(U.clip, U.mx, U.my)) U.active = id;
    float pad = 14; if (U.active == id && (U.down || U.released)) { float n = CLAMP((U.mx - r.x - pad) / (r.w - 2 * pad), 0.0f, 1.0f); if (n != *v) { *v = n; ch = true; } }
    float y = r.y + r.h / 2.0f, x = r.x + pad + *v * (r.w - 2 * pad);
    gfx_rrect(&U.g, R(r.x + pad, y - 3, r.w - 2 * pad, 6), 3, mix(T.line, T.sub, 60)); gfx_rrect(&U.g, R(r.x + pad, y - 3, x - r.x - pad, 6), 3, T.accent); gfx_circle(&U.g, x, y, 11, T.accent);
    return ch;
}
void ui_progress(rect_t r, float v, u32 track, u32 fill) { gfx_rrect(&U.g, r, r.h / 2.0f, track); int w = (int)(r.w * CLAMP(v, 0.0f, 1.0f)); if (w > 0) gfx_rrect(&U.g, R(r.x, r.y, MAX(w, r.h), r.h), r.h / 2.0f, fill); }
void ui_spinner(float x, float y, float r, u32 c) { float t = U.now / 1000.0f; gfx_ring(&U.g, x, y, r, r * 0.2f, with_a(c, 50)); gfx_arc(&U.g, x, y, r, r * 0.2f, t * 5.5f, 1.2f + 0.9f * sinf(t * 3), c); U.anim = true; }

/* ---- scrolling with momentum ---- */
clipsave_t ui_scroll_begin(u32 id, scroll_t *s, rect_t r) {
    bool in = in_rect(r, U.px, U.py) && in_rect(U.clip, U.px, U.py), over = in_rect(r, U.mx, U.my) && in_rect(U.clip, U.mx, U.my); float max = (float)MAX(s->content - r.h, 0);
    if (U.enabled) {
        if (U.pressed && over) { s->v = 0; s->drag = false; }
        if (U.down && in && U.moved && !s->drag && ABS_(U.my - U.py) > ABS_(U.mx - U.px) && max > 0 && U.active != 1) { s->drag = true; U.active = 1; }    /* takes over from the pressed widget */
        if (s->drag && U.down) { s->y -= U.dy; if (U.dt > 0) s->v = s->v * 0.6f + 0.4f * (-U.dy / MAX(U.dt, 0.008f)); }
        if (s->drag && U.released) s->drag = false;
        if (U.wheel && over) { s->y += U.wheel * 48; s->v = 0; }
    }
    if (!U.down && fabsf(s->v) > 8) { s->y += s->v * U.dt; s->v *= 1 - MIN(U.dt * 4.2f, 0.9f); U.anim = true; } else if (!U.down) s->v = 0;
    if (s->y < 0) { s->y = 0; if (!U.down) s->v = 0; }
    if (s->y > max) { s->y = max; if (!U.down) s->v = 0; }
    return ui_clip(r);
}
void ui_scroll_end(scroll_t *s, rect_t r, clipsave_t c, int h) {
    s->content = h;
    if (h > r.h && (s->drag || s->v != 0 || U.wheel)) { int bh = MAX(30, r.h * r.h / h), by = r.y + (int)((r.h - bh) * s->y / (h - r.h)); gfx_rrect(&U.g, R(r.x + r.w - 6, by, 4, bh), 2, with_a(T.sub, 150)); }
    ui_unclip(c);
}
void ui_card(rect_t r) { gfx_rrect(&U.g, r, 20, T.card); }
bool ui_row(u32 id, rect_t r, int ic, u32 tint, const char *title, const char *sub, bool chev) {
    bool hit = ui_hit(id, r); if (ui_held(id)) gfx_rrect(&U.g, inset(r, 4), 14, with_a(T.sub, 36));
    int x = r.x + 18;
    if (ic) { gfx_circle(&U.g, x + 20, r.y + r.h / 2.0f, 20, with_a(tint, T.dark ? 54 : 34)); icon_at(&U.g, ic, x + 9, r.y + r.h / 2.0f - 11, 22, T.dark ? mix(tint, 0xFFFFFFFF, 70) : tint); x += 56; }
    int w = r.x + r.w - x - (chev ? 40 : 16); bool two = sub && *sub;
    text_box(&U.g, F_BOLD, 17, R(x, r.y + (two ? r.h / 2 - 23 : r.h / 2 - 12), w, 24), title, TA_LEFT, T.text);
    if (two) text_box(&U.g, F_REG, 14, R(x, r.y + r.h / 2 + 2, w, 20), sub, TA_LEFT, T.sub);
    if (chev) icon_at(&U.g, IC_CHEVRON, r.x + r.w - 36, r.y + r.h / 2.0f - 11, 22, T.sub);
    return hit;
}
int ui_header(rect_t r, const char *title, bool *back) {
    int h = 60; if (back) { if (ui_icon_btn(ID(0), R(r.x + 6, r.y + 6, 48, 48), IC_BACK, T.text)) *back = true; }
    text_box(&U.g, F_BOLD, 23, R(r.x + (back ? 60 : 22), r.y, r.w - 130, h), title, TA_LEFT, T.text); return h;
}

/* ---- text editing ---- */
void edit_set(edit_t *e, const char *s) { int n = strlen(s); if (n + 1 > e->cap) { char *p = krealloc(e->s, n + 64); if (!p) return; e->s = p; e->cap = n + 64; } memcpy(e->s, s, n + 1); e->len = n; e->cur = e->sel = n; e->sx = 0; e->sc.y = 0; e->changed = false; }
void edit_free(edit_t *e) { kfree(e->s); memset(e, 0, sizeof *e); }
static void edit_del(edit_t *e) { int a = MIN(e->cur, e->sel), b = MAX(e->cur, e->sel); if (a == b) return; memmove(e->s + a, e->s + b, e->len - b + 1); e->len -= b - a; e->cur = e->sel = a; e->changed = true; }
void edit_insert(edit_t *e, const char *s, int n) {
    if (!e->s) edit_set(e, "");
    edit_del(e);
    if (e->len + n + 1 > e->cap) { int c = MAX(e->cap * 2, e->len + n + 64); char *p = krealloc(e->s, c); if (!p) return; e->s = p; e->cap = c; }
    memmove(e->s + e->cur + n, e->s + e->cur, e->len - e->cur + 1); memcpy(e->s + e->cur, s, n); e->len += n; e->cur += n; e->sel = e->cur; e->changed = true;
}
static int next_ch(edit_t *e, int p) { if (p >= e->len) return e->len; const char *q = e->s + p; utf8_next(&q, e->s + e->len); return (int)(q - e->s); }
static str_t clipb;
static int line_of(const tline_t *l, int n, int cur) { int i = 0; while (i + 1 < n && l[i + 1].start <= cur) i++; return i; }
const look_t *ui_look;
bool ui_field(u32 id, rect_t r, edit_t *e, const char *hint, int fl) {
    if (!e->s) edit_set(e, ""); const look_t *lk = ui_look; ui_look = NULL;
    bool multi = fl & TF_MULTI, enter = false; font_t *f = fl & TF_MONO ? F_MONO : F_REG; float fs = fl & TF_MONO ? 15 : 17, as, ds; if (lk) { f = lk->f; fs = lk->fs; } font_metrics(f, fs, &as, &ds, NULL);
    int lh = (int)(fs * 1.42f), pad = fl & TF_PLAIN ? 4 : 14; rect_t in = R(r.x + pad, r.y + (multi ? pad / 2 : 0), r.w - 2 * pad, r.h - (multi ? pad : 0)); bool foc = U.focus == id; if (lk) { lh = lk->lh; in = lk->in; pad = 0; }
    ui_hit(id, r);
    if (!(fl & TF_PLAIN) && !lk) { gfx_rrect(&U.g, r, multi ? 16 : MIN(r.h / 2.0f, 18), T.field); if (foc) gfx_rrect_line(&U.g, r, multi ? 16 : MIN(r.h / 2.0f, 18), 2, T.accent); }
    enum { ML = 2000 }; static tline_t ln[ML]; int nl = 1; ln[0] = (tline_t){ 0, e->len };
    int ww = lk ? in.w : in.w - 4; if (multi) { nl = MIN(text_wrap(f, fs, e->s, ww, ln, ML), ML); }
    /* keys */
    if (foc && U.enabled) for (int i = 0; i < U.nkeys; i++) {
        event_t *k = &U.keys[i]; bool sh = k->mods & MOD_SHIFT, ct = k->mods & MOD_CTRL; int c0 = e->cur; if (!k->key && !k->ch) continue;
        if (ct && k->key == 'a') { e->sel = 0; e->cur = e->len; k->key = 0; continue; }
        if (ct && (k->key == 'c' || k->key == 'x')) { int a = MIN(e->cur, e->sel), b = MAX(e->cur, e->sel); if (a != b) { str_free(&clipb); str_putn(&clipb, e->s + a, b - a); if (k->key == 'x') edit_del(e); } k->key = 0; continue; }
        if (ct && k->key == 'v') { if (clipb.s) edit_insert(e, clipb.s, clipb.len); k->key = 0; continue; }
        if (k->key == KEY_LEFT) e->cur = e->cur != e->sel && !sh ? MIN(e->cur, e->sel) : utf8_prev(e->s, e->cur);
        else if (k->key == KEY_RIGHT) e->cur = e->cur != e->sel && !sh ? MAX(e->cur, e->sel) : next_ch(e, e->cur);
        else if (k->key == KEY_HOME) { if (multi) { int l = line_of(ln, nl, e->cur); e->cur = ln[l].start; } else e->cur = 0; }
        else if (k->key == KEY_END) { if (multi) { int l = line_of(ln, nl, e->cur); e->cur = ln[l].start + ln[l].len; } else e->cur = e->len; }
        else if (multi && (k->key == KEY_UP || k->key == KEY_DOWN)) { int l = line_of(ln, nl, e->cur), t = l + (k->key == KEY_UP ? -1 : 1); if (t < 0) e->cur = 0; else if (t >= nl) e->cur = e->len; else { float x = text_w(f, fs, e->s + ln[l].start, e->cur - ln[l].start); e->cur = ln[t].start + text_fit(f, fs, e->s + ln[t].start, ln[t].len, x + 4); } }
        else if (k->key == KEY_BACKSPACE) { if (e->cur == e->sel) e->sel = utf8_prev(e->s, e->cur); edit_del(e); c0 = -1; }
        else if (k->key == KEY_DEL) { if (e->cur == e->sel) e->sel = next_ch(e, e->cur); edit_del(e); c0 = -1; }
        else if (k->key == KEY_ENTER && !multi) enter = true;
        else if (k->ch >= 32 || (multi && k->ch == '\n') || (multi && k->key == KEY_TAB)) { char b[5]; int n = k->key == KEY_TAB ? (memcpy(b, "    ", 4), 4) : utf8_put(b, k->ch); edit_insert(e, b, n); c0 = -1; }
        else continue;
        if (c0 >= 0 && !sh) e->sel = e->cur;
        k->key = 0; k->ch = 0; U.dirty = true;
        if (multi && c0 == -1) nl = MIN(text_wrap(f, fs, e->s, ww, ln, ML), ML);
    }
    ln[0].len = multi ? ln[0].len : e->len;
    char *shown = e->s, *mask = NULL; if (fl & TF_PASSWORD) { mask = kmalloc(e->len + 1); if (mask) { memset(mask, '*', e->len); mask[e->len] = 0; shown = mask; } }
    clipsave_t c;
    if (multi) c = ui_scroll_begin(id + 7, &e->sc, r); else c = ui_clip(lk ? R(in.x - 1, r.y, in.w + 3, r.h) : R(r.x + pad / 2, r.y, r.w - pad, r.h));
    int cl = multi ? line_of(ln, nl, e->cur) : 0; float cx = text_w(f, fs, shown + ln[cl].start, MAX(0, MIN(e->cur - ln[cl].start, multi ? 1 << 30 : e->len)));
    static int seen_cur; static u32 seen_id; bool moved = foc && (seen_cur != e->cur || seen_id != id); if (foc) { seen_cur = e->cur; seen_id = id; }
    if (!multi) { if (cx - e->sx > in.w - 4) e->sx = cx - in.w + 4; if (cx - e->sx < 0) e->sx = cx; if (!foc) e->sx = 0; }
    else if (moved) { float y = (float)cl * lh; if (y - e->sc.y > in.h - lh) e->sc.y = y - in.h + lh; if (y < e->sc.y) e->sc.y = y; }
    float bx = in.x - e->sx; int by = multi ? in.y - (int)e->sc.y : in.y + (in.h - lh) / 2; if (lk && lk->align && !multi) { float w = text_w(f, fs, shown, -1); if (w < in.w) bx += lk->align == 1 ? (in.w - w) / 2 : in.w - w; }
    /* pointer: place the caret, drag to select */
    bool scr = multi && e->sc.drag;
    if (U.enabled && U.active == id && (U.pressed || U.down || U.released) && !scr) {
        int l = multi ? CLAMP((U.my - by) / lh, 0, nl - 1) : 0; float x = U.mx - bx; int p = ln[l].start + text_fit(f, fs, shown + ln[l].start, ln[l].len, x + fs * 0.25f);
        if (U.pressed && !multi) { e->cur = e->sel = p; } else if (!multi) e->cur = p; else if (U.released && !U.moved) e->cur = e->sel = p;
        if (U.released && !U.moved) { U.focus = id; U.touch_kb = true; seen_cur = e->cur; seen_id = id; if (U.clicks == 2) { int a = p, b = p; while (a > 0 && e->s[a - 1] > ' ') a--; while (b < e->len && e->s[b] > ' ') b++; e->sel = a; e->cur = b; } }
        U.dirty = true;
    }
    u32 ink = lk ? lk->text : T.text, mark = lk ? lk->sel : T.accent; if (!e->len && hint) { float hx = bx; if (lk && lk->align && !multi) { float w = text_w(f, fs, hint, -1); hx = in.x + (w < in.w ? lk->align == 1 ? (in.w - w) / 2 : in.w - w : 0); } text_at(&U.g, f, fs, hx, by + (lh + as - ds) / 2, hint, -1, lk ? lk->hint : T.sub); }
    int sa = MIN(e->cur, e->sel), sb = MAX(e->cur, e->sel);
    for (int i = 0; i < nl; i++) {
        int y = by + i * lh; if (y > r.y + r.h) break;
        if (y + lh < r.y) continue;
        if (foc && sa != sb) { int a = MAX(sa, ln[i].start), b = MIN(sb, ln[i].start + ln[i].len); if (a < b) { float x0 = text_w(f, fs, shown + ln[i].start, a - ln[i].start), x1 = text_w(f, fs, shown + ln[i].start, b - ln[i].start); gfx_rect(&U.g, R(bx + x0, y, x1 - x0 + 1, lh), with_a(mark, 80)); } }
        if (mask) text_dots(&U.g, f, fs, bx, y + (lh + as - ds) / 2, ln[i].len, ink); else text_at(&U.g, f, fs, bx, y + (lh + as - ds) / 2, shown + ln[i].start, ln[i].len, ink);
    }
    if (foc) { static u32 blink; if (moved) blink = U.now; if (((U.now - blink) / 530) % 2 == 0) gfx_rect(&U.g, lk ? R(bx + cx, by + cl * lh + (lh - as - ds) / 2, 2, as + ds) : R(bx + cx, by + cl * lh + 2, 2, lh - 4), lk ? ink : T.accent); }
    if (multi) ui_scroll_end(&e->sc, r, c, nl * lh + pad + 8); else ui_unclip(c);
    kfree(mask);
    return enter;
}
