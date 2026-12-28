/* Parts that are not finished yet. They say so on screen instead of pretending to work. */
#include "../ui/shell.h"
#include "../net/net.h"
bool phone_open_link(const char *url) { return false; }
int g_volume = 60; void snd_tone(int f, int m, int k) {} bool snd_ready(void) { return false; }
static void g_open(app_t *a, const char *g) {}
static void g_frame(app_t *a, rect_t r) { bool bk = false; int h = ui_header(r, "Google", &bk); if (bk) app_close(a); text_para(&U.g, F_REG, 18, R(r.x + 40, r.y + h + 180, r.w - 80, 200), "Google is not finished in this test build. It needs the network part, which comes next.", TA_CENTER, T.sub, 1.5f); }
const appdef_t APP_GOOGLE = { .id = "google", .name = "Google", .tile = TILE_GOOGLE, .open = g_open, .frame = g_frame };
