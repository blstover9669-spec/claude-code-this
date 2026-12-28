/* Parts that are not finished yet. They say so on screen instead of pretending to work. */
#include "../ui/shell.h"
#include "../net/net.h"
void net_start(void) {} int net_status(void) { return 0; } const char *net_text(void) { return "Network is not finished in this build"; } void net_info(netinfo_t *o) { memset(o, 0, sizeof *o); }
dl_t *dl_start(const char *u, const char *d) { return NULL; } void dl_cancel(dl_t *d) {}
surf_t *apk_start(pkg_t *p, int w, int h) { return NULL; }
int apk_inspect(const u8 *d, u32 len, pkginfo_t *o) { strlcpy(o->err, "Running APK files is not finished in this test build. SAPP files already work.", sizeof o->err); return -1; }
int http_get(http_t *h) { return -1; } void http_free(http_t *h) {}
int g_volume = 60; void snd_tone(int f, int m, int k) {} bool snd_ready(void) { return false; }
static void g_open(app_t *a, const char *g) {}
static void g_frame(app_t *a, rect_t r) { bool bk = false; int h = ui_header(r, "Google", &bk); if (bk) app_close(a); text_para(&U.g, F_REG, 18, R(r.x + 40, r.y + h + 180, r.w - 80, 200), "Google is not finished in this test build. It needs the network part, which comes next.", TA_CENTER, T.sub, 1.5f); }
const appdef_t APP_GOOGLE = { .id = "google", .name = "Google", .tile = TILE_GOOGLE, .open = g_open, .frame = g_frame };
