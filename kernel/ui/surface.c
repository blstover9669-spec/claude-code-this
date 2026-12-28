/* Hosts running apps (.sapp and APK): each draws into its own surface on its own thread. */
#include "shell.h"

void surf_post(surf_t *s, event_t e) {
    u32 f = irq_save(); e.t = now_ms();
    if (e.type == EV_MOVE && s->qh != s->qt && s->q[(s->qh - 1) % 64].type == EV_MOVE) s->q[(s->qh - 1) % 64] = e; else if (s->qh - s->qt < 64) s->q[s->qh++ % 64] = e;
    irq_restore(f); wake(&s->q);
}
bool surf_poll(surf_t *s, event_t *e, u32 ms) {
    u32 f = irq_save(); if (s->qh == s->qt && ms && !s->quit) wait_on(&s->q, ms);
    bool ok = s->qh != s->qt; if (ok) *e = s->q[s->qt++ % 64]; irq_restore(f); return ok;
}
/* a CPU fault inside an app ends that app only */
static void app_fault(void *app) { surf_t *s = app; strlcpy(s->crash, "The app did something the system could not recover from.", sizeof s->crash); s->th = NULL; s->dead = true; ev_kick(); }
extern void (*g_app_fault)(void *);
void surf_init(void) { g_app_fault = app_fault; }
void surf_show(surf_t *s) { mutex_lock(&s->lock); bitmap_t *t = s->front; s->front = s->back; s->back = t; s->fresh = true; s->started = true; mutex_unlock(&s->lock); ev_kick(); }

typedef struct { surf_t *s; pkg_t p; int kbh; u32 t0; bool asked; } run_t;
static void run_open(app_t *a, const char *id) {
    if (a->st) return;
    pkg_t *p = pkg_find(id); run_t *r = kzalloc(sizeof *r); a->st = r; if (!p) { toast("App not found"); app_close(a); return; }
    r->p = *p; r->p.icon = NULL; r->t0 = now_ms(); strlcpy(a->title, p->label, sizeof a->title); a->bg = 0xFF000000; a->dark_bg = true;
    if (p->icon) a->icon = img_scale(p->icon, 64, 64);
}
static void run_close(app_t *a) {
    run_t *r = a->st; if (!r) return;
    surf_t *s = r->s;
    if (s) {                                                                            /* ask, then insist */
        s->quit = true; if (s->th) s->th->kill = true; if (s->stop) s->stop(s);
        wake(&s->q); u32 t = now_ms(); while (!s->dead && now_ms() - t < 3000) sleep_ms(2);
        if (s->dead) { bmp_free(s->front); bmp_free(s->back); kfree(s); } else { g_app_stuck = true; kprintf("app %s did not stop\n", r->p.id); }
    }
    bmp_free(a->icon); a->icon = NULL; kfree(r);
}
static void crash_btn(void *arg, int b) { (void)b; kfree(arg); }
static void run_frame(app_t *a, rect_t r) {
    run_t *q = a->st; if (!q || a->closing) return;
    if (!q->s) {
        if (U.enabled || now_ms() - q->t0 > 250) { q->s = q->p.type == PK_APK ? apk_start(&q->p, r.w, r.h) : sapp_start(&q->p, r.w, r.h); if (!q->s) { toast("%s could not start", q->p.label); app_close(a); return; } }
        gfx_rect(&U.g, r, 0xFF000000); if (a->icon) gfx_blit_scaled(&U.g, a->icon, R(r.x + r.w / 2 - 44, r.y + r.h / 2 - 60, 88, 88), 255, 22); U.anim = true; return;
    }
    surf_t *s = q->s; if (now_ms() - s->seen > 300) wake(&s->q); s->seen = now_ms(); if (s->w != r.w || s->h != r.h) { s->w = r.w; s->h = r.h; surf_post(s, (event_t){ .type = EV_NONE }); }
    mutex_lock(&s->lock); if (s->started && s->front) gfx_blit(&U.g, s->front, r.x, r.y, 255); s->fresh = false; mutex_unlock(&s->lock); a->dark_bg = !s->light_bars; a->bg = s->light_bars ? 0xFFFFFFFF : 0xFF000000;
    if (!s->started && !s->dead) { if (a->icon) gfx_blit_scaled(&U.g, a->icon, R(r.x + r.w / 2 - 44, r.y + r.h / 2 - 60, 88, 88), 255, 22); ui_spinner(r.x + r.w / 2.0f, r.y + r.h / 2.0f + 80, 15, 0xFFFFFFFF); }
    if (U.enabled && !s->dead) {
        event_t e = { .x = (i16)(U.mx - r.x), .y = (i16)(U.my - r.y) }; bool in = in_rect(r, U.mx, U.my); static bool cap;
        if (U.pressed && in) { cap = true; U.active = ID(1); e.type = EV_DOWN; surf_post(s, e); } else if (cap && (U.dx || U.dy) && U.down) { e.type = EV_MOVE; surf_post(s, e); }
        if (U.released && cap) { cap = false; e.type = EV_UP; surf_post(s, e); }
        if (U.wheel && in) { e.type = EV_WHEEL; e.wheel = (i16)U.wheel; surf_post(s, e); }
        for (int i = 0; i < U.nkeys; i++) if (U.keys[i].key && U.keys[i].key != KEY_VOLUP && U.keys[i].key != KEY_VOLDOWN) { surf_post(s, U.keys[i]); U.keys[i].key = 0; }
        if (s->want_kb && U.focus != ID(77)) { U.focus = ID(77); U.touch_kb = true; U.dirty = true; } else if (!s->want_kb && U.focus == ID(77)) { U.focus = 0; U.dirty = true; }
    }
    if (s->dead) {
        if (s->crash[0] && !q->asked) { q->asked = true; char t[100]; snprintf(t, sizeof t, "%s has stopped", q->p.label); dialog(t, s->crash, "Close app", NULL, crash_btn, NULL); kprintf("app crash: %s: %s\n", q->p.id, s->crash); }
        app_close(a);
    }
}
static bool run_back(app_t *a) { run_t *q = a->st; if (!q || !q->s || q->s->dead || !q->s->started) return false; if (q->s->want_kb) { q->s->want_kb = false; } surf_post(q->s, (event_t){ .type = EV_KEY, .key = KEY_ESC }); return true; }
const appdef_t APP_RUN = { .id = "run", .name = "App", .tile = TILE_APK, .open = run_open, .frame = run_frame, .back = run_back, .close = run_close, .multi = true };
