/* Runs an APK on the host with a script of touches: apkrun ROOT FILE.apk OUTDIR "wait 500; tap 100 200; shot a; ..." */
#include "../../kernel/apk/vm.h"
#include "../../kernel/ui/shell.h"
#include "../../kernel/apk/os.h"
#undef printf
#include <dirent.h>
extern int printf(const char *, ...); typedef struct _IO_FILE FILE; extern FILE *fopen(const char *, const char *); extern int fclose(FILE *), fprintf(FILE *, const char *, ...), remove(const char *), rename(const char *, const char *), mkdir(const char *, unsigned), system(const char *); extern size_t fwrite(const void *, size_t, size_t, FILE *); extern double atof(const char *); extern int sscanf(const char *, const char *, ...); extern void exit(int);
struct hstat { int dir, ex; long size, mtime; }; extern struct hstat host_stat(const char *p);
extern void host_init(void); extern u8 *host_file(const char *p, u32 *n); static const char *root; static char *rp(const char *p) { static char b[4][900]; static int k; k = (k + 1) & 3; snprintf(b[k], 900, "%s%s", root, p); return b[k]; }
int vfs_read(const char *p, void **b, u32 *n) { struct hstat s = host_stat(rp(p)); if (!s.ex || s.dir) return E_NOENT; *b = host_file(rp(p), n); return *b ? 0 : E_IO; }
int vfs_mkdir(const char *p) { char *q = rp(p); for (char *s = q + strlen(root) + 1; *s; s++) if (*s == '/') { *s = 0; mkdir(q, 0755); *s = '/'; } mkdir(q, 0755); return 0; }
int vfs_write(const char *p, const void *b, u32 n) { char d[600]; strlcpy(d, p, sizeof d); char *s = strrchr(d, '/'); if (s) { *s = 0; vfs_mkdir(d); } FILE *f = fopen(rp(p), "wb"); if (!f) return E_IO; fwrite(b, 1, n, f); fclose(f); return 0; }
int vfs_delete(const char *p) { char c[1000]; snprintf(c, sizeof c, "rm -rf '%s'", rp(p)); system(c); return 0; } int vfs_rename(const char *a, const char *b) { return rename(rp(a), rp(b)) ? E_IO : 0; }
bool vfs_stat(const char *p, dirent_t *o) { struct hstat s = host_stat(rp(p)); if (!s.ex) return false; if (o) { memset(o, 0, sizeof *o); strlcpy(o->name, path_base(p), sizeof o->name); o->dir = s.dir; o->size = (u32)s.size; o->mtime = (u32)s.mtime; } return true; }
const char *path_base(const char *p) { const char *s = strrchr(p, '/'); return s ? s + 1 : p; }
extern int host_list(const char *p, char names[][120], int max);
int vfs_list(const char *p, dirent_t **o) { static char nm[2000][120]; int n = host_list(rp(p), nm, 2000); if (n < 0) { *o = NULL; return E_NOENT; } *o = kzalloc((n + 1) * sizeof(dirent_t)); for (int i = 0; i < n; i++) { char b[700]; snprintf(b, sizeof b, "%s/%s", p, nm[i]); vfs_stat(b, &(*o)[i]); } return n; }
void vfs_free_space(u32 *f, u32 *t) { *f = 900000; *t = 1000000; } const char *err_text(int e) { return "error"; }
void surf_post(surf_t *s, event_t e) { e.t = now_ms(); s->q[s->qh++ % 64] = e; wake(&s->q); } bool surf_poll(surf_t *s, event_t *e, u32 ms) { if (s->qh == s->qt && ms && !s->quit) wait_on(&s->q, ms); bool ok = s->qh != s->qt; if (ok) *e = s->q[s->qt++ % 64]; return ok; }
#include "../../kernel/net/net.h"
int http_get(http_t *h) { return -1; } void http_free(http_t *h) {} void conf_set_int(const char *k, int v) {}
static int frames; void surf_show(surf_t *s) { bitmap_t *t = s->front; s->front = s->back; s->back = t; s->started = true; frames++; } bool g_app_stuck; void ev_kick(void) {} int net_status(void) { return 0; } bool phone_open_link(const char *u) { kprintf("link: %s\n", u); return true; }
void toast(const char *f, ...) { char b[300]; va_list ap; va_start(ap, f); vsnprintf(b, sizeof b, f, ap); va_end(ap); kprintf("phone message: %s\n", b); } void rand_bytes(void *o, size_t n) { static u32 x = 12345; for (size_t i = 0; i < n; i++) { x = x * 1103515245 + 12345; ((u8 *)o)[i] = (u8)(x >> 16); } }
static void shot(surf_t *s, const char *dir, const char *nm) { char p[600]; snprintf(p, sizeof p, "%s/%s.ppm", dir, nm); if (!s->front) { kprintf("no frame yet for %s\n", nm); return; } FILE *f = fopen(p, "wb"); fprintf(f, "P6 %d %d 255\n", s->front->w, s->front->h); for (int i = 0; i < s->front->w * s->front->h; i++) { u32 c = s->front->px[i]; u8 b[3] = { (u8)(c >> 16), (u8)(c >> 8), (u8)c }; fwrite(b, 1, 3, f); } fclose(f); kprintf("shot %s at %u ms (%d frames)%s\n", nm, now_ms(), frames, s->want_kb ? " keyboard" : ""); }
static surf_t *S; static void pause_(u32 ms) { u32 t = now_ms(); while (now_ms() - t < ms && !S->dead) { S->seen = now_ms(); sleep_ms(5); } }
int main(int c, char **v) {
    host_init(); snd_init(); root = v[1]; const char *out = v[3]; u32 n; u8 *d = host_file(v[2], &n); if (!d) return printf("cannot read %s\n", v[2]), 1; if (!fonts_load()) return printf("no fonts\n"), 1; pkginfo_t in = {0}; int r = apk_inspect(d, n, &in); printf("inspect %d: id=%s label=%s version=%s game=%d icon=%dx%d\n%s%s%s\n", r, in.p.id, in.p.label, in.p.version, in.p.game, in.p.icon ? in.p.icon->w : 0, in.p.icon ? in.p.icon->h : 0, in.err, in.perms.s ? in.perms.s : "", in.notes.s ? in.notes.s : ""); if (r) return 1;
    snprintf(in.p.path, sizeof in.p.path, "/data/app/%s/base.apk", in.p.id); vfs_write(in.p.path, d, n); vfs_mkdir("/data/user"); S = apk_start(&in.p, 480, 720); u32 t0 = now_ms(); while (!S->started && !S->dead && now_ms() - t0 < 60000) pause_(20); printf("first frame after %u ms\n", now_ms() - t0);
    for (const char *p = c > 4 ? v[4] : "wait 1000; shot end"; *p && !S->dead;) {
        char w[200]; int i = 0; while (*p == ' ' || *p == ';') p++; while (*p && *p != ';' && i < 199) w[i++] = *p++; w[i] = 0; int x, y, x2, y2; char a[190];
        if (sscanf(w, "wait %d", &x) == 1) pause_((u32)x); else if (sscanf(w, "shot %s", a) == 1) shot(S, out, a); else if (sscanf(w, "tap %d %d", &x, &y) == 2) { surf_post(S, (event_t){ .type = EV_DOWN, .x = (i16)x, .y = (i16)y }); pause_(60); surf_post(S, (event_t){ .type = EV_UP, .x = (i16)x, .y = (i16)y }); pause_(40); }
        else if (sscanf(w, "drag %d %d %d %d", &x, &y, &x2, &y2) == 4) { surf_post(S, (event_t){ .type = EV_DOWN, .x = (i16)x, .y = (i16)y }); for (int k = 1; k <= 12; k++) { pause_(14); surf_post(S, (event_t){ .type = EV_MOVE, .x = (i16)(x + (x2 - x) * k / 12), .y = (i16)(y + (y2 - y) * k / 12) }); } surf_post(S, (event_t){ .type = EV_UP, .x = (i16)x2, .y = (i16)y2 }); }
        else if (sscanf(w, "text %[^\n]", a) == 1) for (char *q = a; *q; q++) { surf_post(S, (event_t){ .type = EV_KEY, .ch = (u8)*q, .key = (u16)(u8)*q }); pause_(20); } else if (!strncmp(w, "back", 4)) surf_post(S, (event_t){ .type = EV_KEY, .key = KEY_ESC }); else if (!strncmp(w, "enter", 5)) surf_post(S, (event_t){ .type = EV_KEY, .key = KEY_ENTER }); else if (!strncmp(w, "del", 3)) surf_post(S, (event_t){ .type = EV_KEY, .key = KEY_BACKSPACE }); else if (sscanf(w, "size %d %d", &x, &y) == 2) { S->w = x; S->h = y; } else if (sscanf(w, "hide %d", &x) == 1) { u32 t = now_ms(); while (now_ms() - t < (u32)x) sleep_ms(5); }
    }
    if (S->crash[0]) printf("CRASH TEXT: %s\n", S->crash); printf("%s, %d frames\n", S->dead ? "ended by itself" : "stopping", frames); S->quit = true; wake(&S->q); t0 = now_ms(); while (!S->dead && now_ms() - t0 < 5000) sleep_ms(5); printf("%s\n", S->dead ? "clean end" : "DID NOT END"); exit(S->crash[0] ? 2 : 0);
}
