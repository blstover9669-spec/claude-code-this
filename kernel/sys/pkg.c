/* Installed apps: APK files and SansasOS's own .sapp files. */
#include "../ui/shell.h"
#include "../fs/zip.h"
pkg_t g_pkg[96]; int g_npkg;
extern int apk_inspect(const u8 *d, u32 len, pkginfo_t *o);

bool is_package(const char *n) { return str_ends(n, ".apk") || str_ends(n, ".sapp"); }

/* letter-on-gradient icon for apps that ship without a picture */
static bitmap_t *letter_icon(const char *s, u32 a, u32 b) {
    bitmap_t *m = bmp_new(96, 96); if (!m) return NULL; gc_t g = gc_for(m); gfx_rrect_grad(&g, R(0, 0, 96, 96), 0, a, b);
    float fs = strlen(s) > 2 ? 34 : 52; text_box(&g, F_BOLD, fs, R(4, 0, 88, 96), s, TA_CENTER, 0xFFFFFFFF); return m;
}
u32 parse_color(const char *s, u32 def) {
    while (*s == ' ') s++;
    if (*s++ != '#') return def;
    u32 v = 0; int n = 0; for (; n < 8; n++, s++) { int c = *s | 32, d = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1; if (d < 0) break; v = v << 4 | (u32)d; }
    if (n == 3) return 0xFF000000u | (v >> 8 & 15) * 0x110000 | (v >> 4 & 15) * 0x1100 | (v & 15) * 0x11;
    return n == 6 ? 0xFF000000u | v : n == 8 ? v : def;
}
/* "key: value" lines, ended by --- or the end; returns the offset of the program text */
static int sapp_header(const char *t, int len, pkginfo_t *o, char *icon, int icap) {
    int p = 0; icon[0] = 0; if (len > 3 && !memcmp(t, "\xEF\xBB\xBF", 3)) p = 3;
    if (!str_starts(t + p, "#sansas-app")) return -1;
    while (p < len) {
        const char *l = t + p, *e = memchr_(l, '\n', len - p); int n = e ? (int)(e - l) : len - p; p += n + (e ? 1 : 0); while (n && (l[n - 1] == '\r' || l[n - 1] == ' ')) n--;
        if (n >= 3 && !strncmp(l, "---", 3)) return p;
        const char *c = memchr_(l, ':', n); if (!c || l[0] == '#') continue;
        char v[160]; const char *q = c + 1; while (q < l + n && *q == ' ') q++; int vn = MIN((int)(l + n - q), 159); memcpy(v, q, vn); v[vn] = 0; int kn = (int)(c - l);
#define KEY(s) (kn == (int)sizeof(s) - 1 && !strnicmp(l, s, kn))
        if (KEY("name")) strlcpy(o->p.label, v, sizeof o->p.label); else if (KEY("id")) strlcpy(o->p.id, v, sizeof o->p.id); else if (KEY("version")) strlcpy(o->p.version, v, sizeof o->p.version);
        else if (KEY("type")) o->p.game = !stricmp(v, "game"); else if (KEY("icon")) strlcpy(icon, v, icap); else if (KEY("about") || KEY("author")) str_printf(&o->notes, "%s\n", v);
        else if (KEY("uses")) { str_puts(&o->perms, v); str_putc(&o->perms, '\n'); }
    }
    return p;
}
static void safe_id(char *id) { for (char *p = id; *p; p++) if (!((*p >= 'a' && *p <= 'z') || (*p >= 'A' && *p <= 'Z') || (*p >= '0' && *p <= '9') || *p == '.' || *p == '_' || *p == '-')) *p = '_'; }
/* program text of a .sapp, plain or zipped; caller frees */
int sapp_load(const u8 *d, u32 len, pkginfo_t *o, char **code, u32 *clen, zip_t *z) {
    char icon[160]; memset(z, 0, sizeof *z); u8 *txt = NULL; u32 tn = 0; int off;
    if (len > 4 && d[0] == 'P' && d[1] == 'K') {
        if (!zip_open(z, d, len)) { strlcpy(o->err, "The file is damaged.", sizeof o->err); return E_INVAL; }
        if (zip_get(z, "app.txt", &txt, &tn)) { strlcpy(o->err, "This package has no app.txt.", sizeof o->err); return E_INVAL; }
        off = sapp_header((char *)txt, (int)tn, o, icon, sizeof icon); kfree(txt); txt = NULL;
        if (off < 0 || zip_get(z, "main.sas", &txt, &tn)) { strlcpy(o->err, "This package has no main.sas program.", sizeof o->err); return E_INVAL; }
        if (code) { *code = (char *)txt; *clen = tn; } else kfree(txt);
        u8 *pn; u32 pl; if (!zip_get(z, "icon.png", &pn, &pl)) { bitmap_t *b = img_decode(pn, pl); kfree(pn); if (b) { o->p.icon = img_scale(b, 96, 96); bmp_free(b); } }
    } else {
        char *t = kstrndup((const char *)d, len); if (!t) return E_NOMEM; off = sapp_header(t, (int)len, o, icon, sizeof icon);
        if (off < 0) { kfree(t); strlcpy(o->err, "This is not a SansasOS app: the first line must be #sansas-app.", sizeof o->err); return E_INVAL; }
        if (code) { *code = kstrdup(t + off); *clen = strlen(t + off); } kfree(t);
    }
    if (!o->p.label[0]) strlcpy(o->p.label, "App", sizeof o->p.label);
    if (!o->p.version[0]) strlcpy(o->p.version, "1.0", sizeof o->p.version);
    if (!o->p.id[0]) { snprintf(o->p.id, sizeof o->p.id, "sapp.%s", o->p.label); }
    safe_id(o->p.id);
    if (!o->p.icon) { char g[24]; int i = 0; const char *q = icon; while (*q && *q != ' ' && i < 23) g[i++] = *q++; g[i] = 0; u32 a = parse_color(q, 0xFF22B8A6); while (*q == ' ') q++; while (*q && *q != ' ') q++; u32 b = parse_color(q, mix(a, 0xFF000000, 90)); if (!i) { const char *s = o->p.label; utf8_next(&s, s + strlen(s)); i = (int)(s - o->p.label); memcpy(g, o->p.label, i); g[i] = 0; } o->p.icon = letter_icon(g, a, b); }
    o->p.type = PK_SAPP; return 0;
}
int pkg_inspect(const char *path, pkginfo_t *o) {
    memset(o, 0, sizeof *o); int r = vfs_read(path, &o->data, &o->len);
    if (r) { snprintf(o->err, sizeof o->err, "Cannot read the file: %s.", err_text(r)); return r; }
    o->p.size = o->len; strlcpy(o->p.path, path, sizeof o->p.path);
    if (str_ends(path, ".apk")) { o->p.type = PK_APK; r = apk_inspect(o->data, o->len, o); safe_id(o->p.id); if (!r && !o->p.icon) { char g[8]; const char *s = o->p.label; utf8_next(&s, s + strlen(s)); int i = (int)(s - o->p.label); memcpy(g, o->p.label, i); g[i] = 0; o->p.icon = letter_icon(g, 0xFF3FBF73, 0xFF1C7F4A); } return r; }
    zip_t z; r = sapp_load(o->data, o->len, o, NULL, NULL, &z); zip_close(&z); return r;
}
void pkginfo_free(pkginfo_t *i) { kfree(i->data); str_free(&i->perms); str_free(&i->notes); bmp_free(i->p.icon); memset(i, 0, sizeof *i); }

int pkg_install(pkginfo_t *in) {
    char d[160], f[200]; snprintf(d, sizeof d, "/data/app/%s", in->p.id); str_t m = {0}; int r;
    str_printf(&m, "label=%s\nversion=%s\ntype=%s\ngame=%d\nsize=%u\n", in->p.label, in->p.version, in->p.type == PK_APK ? "apk" : "sapp", in->p.game, in->len);
    extern osdrive_t g_os; sfs_begin(g_os.data);
    snprintf(f, sizeof f, "%s/base.%s", d, in->p.type == PK_APK ? "apk" : "sapp"); r = vfs_write(f, in->data, in->len);
    if (!r && in->p.icon) { bitmap_t *b = in->p.icon; u32 n = 8 + (u32)b->w * b->h * 4; u8 *t = kmalloc(n); if (t) { memcpy(t, &b->w, 4); memcpy(t + 4, &b->h, 4); memcpy(t + 8, b->px, n - 8); snprintf(f, sizeof f, "%s/icon", d); r = vfs_write(f, t, n); kfree(t); } }
    if (!r) { snprintf(f, sizeof f, "%s/meta", d); r = vfs_write(f, m.s, m.len); }
    if (r) vfs_delete(d);
    int c = sfs_commit(g_os.data); str_free(&m); kprintf("package: install %s %s: %s\n", in->p.id, in->p.version, err_text(r ? r : c)); return r ? r : c;
}
int pkg_uninstall(const char *id) {
    char d[160]; snprintf(d, sizeof d, "/data/user/%s", id); vfs_delete(d); snprintf(d, sizeof d, "/data/app/%s", id); int r = vfs_delete(d); kprintf("package: uninstall %s: %s\n", id, err_text(r)); pkg_scan(); return r;
}
pkg_t *pkg_find(const char *id) { for (int i = 0; i < g_npkg; i++) if (!strcmp(g_pkg[i].id, id)) return &g_pkg[i]; return NULL; }
static void meta_get(const char *m, const char *k, char *o, int cap) { int l = strlen(k); o[0] = 0; for (const char *p = m; p && *p; p = strchr(p, '\n') ? strchr(p, '\n') + 1 : NULL) if (!strncmp(p, k, l) && p[l] == '=') { const char *e = strchr(p, '\n'); int n = e ? (int)(e - p - l - 1) : (int)strlen(p + l + 1); n = MIN(n, cap - 1); memcpy(o, p + l + 1, n); o[n] = 0; return; } }
static int by_name(const pkg_t *a, const pkg_t *b) { return stricmp(a->label, b->label); }
void pkg_scan(void) {
    for (int i = 0; i < g_npkg; i++) bmp_free(g_pkg[i].icon);
    g_npkg = 0; dirent_t *d; int n = vfs_list("/data/app", &d); char f[256], t[24];
    for (int i = 0; i < n && g_npkg < ARRAY_LEN(g_pkg); i++) {
        if (!d[i].dir) continue;
        void *b; u32 l; snprintf(f, sizeof f, "/data/app/%s/meta", d[i].name); if (vfs_read(f, &b, &l)) continue;
        pkg_t *p = &g_pkg[g_npkg++]; memset(p, 0, sizeof *p); strlcpy(p->id, d[i].name, sizeof p->id); meta_get(b, "label", p->label, sizeof p->label); meta_get(b, "version", p->version, sizeof p->version);
        meta_get(b, "type", t, sizeof t); p->type = !strcmp(t, "apk") ? PK_APK : PK_SAPP; meta_get(b, "game", t, sizeof t); p->game = t[0] == '1'; meta_get(b, "size", t, sizeof t); p->size = (u32)atoi(t); kfree(b);
        snprintf(p->path, sizeof p->path, "/data/app/%s/base.%s", p->id, p->type == PK_APK ? "apk" : "sapp"); snprintf(f, sizeof f, "/data/app/%s/icon", p->id);
        if (!vfs_read(f, &b, &l)) { int w = *(int *)b, h = *((int *)b + 1); if (l > 8 && w > 0 && h > 0 && w <= 512 && h <= 512 && l == 8 + (u32)w * h * 4 && (p->icon = bmp_new(w, h))) memcpy(p->icon->px, (u8 *)b + 8, l - 8); kfree(b); }
    }
    kfree(d); int user = g_npkg; n = vfs_list("/system/games", &d);
    for (int i = 0; i < n && g_npkg < ARRAY_LEN(g_pkg); i++) { if (!is_package(d[i].name)) continue; snprintf(f, sizeof f, "/system/games/%s", d[i].name); pkginfo_t in; if (!pkg_inspect(f, &in)) { pkg_t *p = &g_pkg[g_npkg++]; *p = in.p; p->system = p->game = true; in.p.icon = NULL; } else kprintf("games: %s: %s\n", d[i].name, in.err); pkginfo_free(&in); }
    kfree(d); (void)user;
    for (int i = 1; i < g_npkg; i++) for (int k = i; k > 0 && by_name(&g_pkg[k - 1], &g_pkg[k]) > 0; k--) { pkg_t x = g_pkg[k]; g_pkg[k] = g_pkg[k - 1]; g_pkg[k - 1] = x; }
}
void pkg_launch(pkg_t *p) { kprintf("package: launch %s\n", p->id); app_open(&APP_RUN, p->id); }
