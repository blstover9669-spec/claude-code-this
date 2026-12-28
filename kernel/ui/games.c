/* Games: the built-in ones plus every installed app that calls itself a game. */
#include "shell.h"
static scroll_t sc;
static void g_open(app_t *a, const char *arg) { sc = (scroll_t){0}; }
static void g_frame(app_t *a, rect_t r) {
    bool bk = false; int h = ui_header(r, "Games", &bk); if (bk) { app_close(a); return; }
    rect_t v = R(r.x, r.y + h, r.w, r.h - h); clipsave_t c = ui_scroll_begin(ID(0), &sc, v); int x = r.x + 16, w = r.w - 32, y = v.y + 4 - (int)sc.y, y0 = y, k = 0, cw = (w - 14) / 2, ch = 176;
    for (int i = 0; i < g_npkg; i++) {
        pkg_t *p = &g_pkg[i]; if (!p->game) continue;
        rect_t q = R(x + (k & 1) * (cw + 14), y + (k / 2) * (ch + 14), cw, ch); u32 id = ID(10 + i); bool hit = ui_hit(id, q); gfx_rrect(&U.g, q, 24, ui_held(id) ? T.card2 : T.card); rect_t ic = R(q.x + (cw - 84) / 2, q.y + 18, 84, 84);
        if (p->icon) gfx_blit_scaled(&U.g, p->icon, ic, 255, 21); else tile_draw(&U.g, p->type == PK_APK ? TILE_APK : TILE_SAPP, ic);
        text_box(&U.g, F_BOLD, 17, R(q.x + 8, q.y + 112, cw - 16, 26), p->label, TA_CENTER, T.text); text_box(&U.g, F_REG, 13, R(q.x + 8, q.y + 138, cw - 16, 20), p->type == PK_APK ? "APK" : "SAPP", TA_CENTER, T.sub); if (hit) pkg_launch(p); k++;
    }
    if (!k) text_box(&U.g, F_REG, 17, R(x, y + 160, w, 28), "No games installed", TA_CENTER, T.sub);
    ui_scroll_end(&sc, v, c, y - y0 + (k + 1) / 2 * (ch + 14) + 10);
}
const appdef_t APP_GAMES = { .id = "games", .name = "Games", .tile = TILE_GAMES, .open = g_open, .frame = g_frame };
