/* temporary */
#include "../ui/shell.h"
#include "../net/net.h"
void net_start(void) {} int net_status(void) { return 1; } const char *net_text(void) { return "Not connected"; } void net_info(netinfo_t *o) { memset(o, 0, sizeof *o); }
dl_t *dl_start(const char *u, const char *d) { return NULL; } void dl_cancel(dl_t *d) {}
surf_t *apk_start(pkg_t *p, int w, int h) { return NULL; }
int apk_inspect(const u8 *d, u32 len, pkginfo_t *o) { strlcpy(o->err, "no apk yet", 100); return -1; }
int g_volume = 60; void snd_tone(int f, int m, int k) {}
static void o(app_t *a, const char *g) {} static void f(app_t *a, rect_t r) {}
const appdef_t APP_GOOGLE = { .id = "google", .name = "Google", .tile = TILE_GOOGLE, .open = o, .frame = f };
int http_get(http_t *h) { return -1; } void http_free(http_t *h) {}
