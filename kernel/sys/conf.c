/* Settings, kept in /data/settings.conf as key=value lines. */
#include "sys.h"
static str_t conf; static bool loaded; static mutex_t lock;                         /* read from many threads */
static void load(void) { if (loaded) return; loaded = true; void *b; u32 n; str_free(&conf); if (!vfs_read("/data/settings.conf", &b, &n)) { str_putn(&conf, b, n); kfree(b); } else str_puts(&conf, ""); }
void conf_reload(void) { mutex_lock(&lock); loaded = false; load(); mutex_unlock(&lock); }
static char *find(const char *k) { load(); int l = strlen(k); for (char *p = conf.s; p && *p;) { if (!strncmp(p, k, l) && p[l] == '=') return p; p = strchr(p, '\n'); if (p) p++; } return NULL; }
int conf_str(const char *k, char *out, int cap, const char *def) {
    mutex_lock(&lock); char *p = find(k); if (!p) { mutex_unlock(&lock); return (int)strlcpy(out, def, cap); }
    p += strlen(k) + 1; char *e = strchr(p, '\n'); int n = MIN(e ? (int)(e - p) : (int)strlen(p), cap - 1); memcpy(out, p, n); out[n] = 0; mutex_unlock(&lock); return n;
}
int conf_int(const char *k, int def) { char b[24]; conf_str(k, b, sizeof b, ""); return b[0] ? atoi(b) : def; }
void conf_set(const char *k, const char *v) {
    mutex_lock(&lock); char *p = find(k); str_t n = {0};
    if (p) { str_putn(&n, conf.s, (int)(p - conf.s)); char *e = strchr(p, '\n'); if (e) str_puts(&n, e + 1); } else str_puts(&n, conf.s ? conf.s : "");
    str_puts(&n, k); str_putc(&n, '='); str_puts(&n, v); str_putc(&n, '\n'); str_free(&conf); conf = n; vfs_write("/data/settings.conf", conf.s, conf.len); mutex_unlock(&lock);
}
void conf_set_int(const char *k, int v) { char b[16]; snprintf(b, sizeof b, "%d", v); conf_set(k, b); }
