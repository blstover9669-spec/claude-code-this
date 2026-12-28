/* Storage browser and the text / picture viewer. */
#include "shell.h"

char *fmt_size(u32 n, char *b, int cap) { if (n < 1024) snprintf(b, cap, "%u B", n); else if (n < 1 << 20) snprintf(b, cap, "%u KB", (n + 1023) >> 10); else snprintf(b, cap, "%u.%u MB", n >> 20, (n >> 10) % 1024 * 10 / 1024); return b; }
typedef struct { char dir[200]; dirent_t *d; int n; scroll_t sc; char clip[260]; bool cut; char target[260]; } fb_t;
static bool is_text(const char *n) { static const char *const e[] = { ".txt", ".sas", ".md", ".conf", ".prop", ".json", ".xml", ".html", ".htm", ".log", ".csv", ".java", ".c", ".h", "meta" }; for (int i = 0; i < ARRAY_LEN(e); i++) if (str_ends(n, e[i])) return true; return false; }
static bool is_image(const char *n) { return str_ends(n, ".png") || str_ends(n, ".jpg") || str_ends(n, ".jpeg") || str_ends(n, ".gif") || str_ends(n, ".bmp"); }
static bool sysfile(const char *p) { return str_starts(p, "/system"); }
/* certificates that the owner of the phone trusts in addition to the built-in authorities */
static bool is_cert(const char *n) { return str_ends(n, ".der") || str_ends(n, ".crt") || str_ends(n, ".cer") || str_ends(n, ".pem"); }
static void cert_cb(void *arg, int b) {
    const char *p = arg; u8 *d; u32 n; char o[300]; if (b == 1 && !vfs_read(p, (void **)&d, &n)) {
        char *q = strstr((char *)d, "-----BEGIN CERTIFICATE-----"); if (q) { u32 v = 0, k = 0, m = 0; for (q += 27; *q && *q != '-'; q++) { const char *t = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", *c = strchr(t, *q); if (!c || *q == '=') continue; v = v << 6 | (u32)(c - t); if (++k % 4 == 0) { d[m++] = (u8)(v >> 16); d[m++] = (u8)(v >> 8); d[m++] = (u8)v; } } if (k % 4 == 3) { d[m++] = (u8)(v >> 10); d[m++] = (u8)(v >> 2); } else if (k % 4 == 2) d[m++] = (u8)(v >> 4); n = m; }
        snprintf(o, sizeof o, "/data/certs/%s", path_base(p)); int r = n > 100 && d[0] == 0x30 ? vfs_write(o, d, n) : E_INVAL; if (r) toast("This is not a certificate"); else { extern void tls_forget(void); tls_forget(); toast("Certificate installed"); } kfree(d); } kfree(arg);
}
void open_path(const char *p) { if (is_cert(p)) { dialog("Install certificate", "Whoever made this certificate will be able to read and change your secure connections. Only install it if you fully trust where it came from.", "Cancel", "Install", cert_cb, kstrdup(p)); return; } if (is_package(p)) open_package(p); else if (is_text(p) || is_image(p)) app_open(&APP_VIEWER, p); else app_open(&APP_VIEWER, p); }
static void load(fb_t *f) { kfree(f->d); f->d = NULL; f->n = MAX(vfs_list(f->dir[0] ? f->dir : "/", &f->d), 0); }
static void go(fb_t *f, const char *dir) { strlcpy(f->dir, dir, sizeof f->dir); f->sc = (scroll_t){0}; load(f); }
static void fb_open(app_t *a, const char *arg) { if (!a->st) { a->st = kzalloc(sizeof(fb_t)); iso_refresh(); go(a->st, arg ? arg : ""); } else if (arg) go(a->st, arg); else load(a->st); }
static void fb_close(app_t *a) { fb_t *f = a->st; kfree(f->d); kfree(f); }
static bool fb_back(app_t *a) { fb_t *f = a->st; if (!f->dir[0]) return false; char *s = strrchr(f->dir, '/'); if (s) *s = 0; char d[200]; strlcpy(d, f->dir, sizeof d); go(f, d); return true; }
static fb_t *cur(void) { app_t *a = app_top(); return a && a->def == &APP_FILES ? a->st : NULL; }
static void report(int r, const char *ok) { if (r) toast("Could not do that: %s", err_text(r)); else if (ok) toast("%s", ok); fb_t *f = cur(); if (f) load(f); }
typedef struct { char from[260], to[300]; bool move; } cp_t;
static int cp_work(void *a) { cp_t *c = a; return c->move ? vfs_rename(c->from, c->to) : vfs_copy(c->from, c->to); }
static void cp_done(void *a, int rc) { report(rc, ((cp_t *)a)->move ? "Moved" : "Copied"); kfree(a); }
static void rename_cb(void *arg, const char *t) { char n[260]; const char *p = arg; strlcpy(n, p, sizeof n); char *s = strrchr(n, '/'); if (s && *t && !strchr(t, '/')) { s[1] = 0; strlcat(n, t, sizeof n); report(vfs_rename(p, n), NULL); } kfree(arg); }
static void del_cb(void *arg, int b) { if (b == 1) report(vfs_delete(arg), "Deleted"); kfree(arg); }
static void newdir_cb(void *arg, const char *t) { char n[260]; fb_t *f = cur(); if (f && *t && !strchr(t, '/')) { snprintf(n, sizeof n, "%s/%s", f->dir, t); report(vfs_mkdir(n), NULL); } }
static void newfile_cb(void *arg, const char *t) { char n[260]; fb_t *f = cur(); if (f && *t && !strchr(t, '/')) { snprintf(n, sizeof n, "%s/%s", f->dir, t); if (vfs_stat(n, NULL)) { toast("That name is taken"); return; } const char *body = str_ends(t, ".sapp") ? "#sansas-app\nname: My app\nid: my.app\nversion: 1.0\nicon: Hi #3654F0\n---\nvar n = 0\n\nfn draw() {\n  clear(\"#F2F4FA\")\n  text(\"Count: \" + n, 40, 120, 40, \"#14172B\")\n  if button(\"Add one\", 40, 200, 200, 60) { n = n + 1 }\n}\n" : ""; report(vfs_write(n, body, strlen(body)), NULL); } }
static void item_menu(void *arg, int i) {
    char *p = arg; fb_t *f = cur(); if (!f) { kfree(arg); return; }
    if (i == 0) { if (is_package(p)) open_package(p); else open_path(p); } else if (i == 1) { strlcpy(f->clip, p, sizeof f->clip); f->cut = false; toast("Open a folder and tap Paste"); } else if (i == 2) { strlcpy(f->clip, p, sizeof f->clip); f->cut = true; toast("Open a folder and tap Paste"); }
    else if (i == 3) { dialog_input("Rename", path_base(p), "Rename", rename_cb, kstrdup(p)); } else if (i == 4) { char m[400]; snprintf(m, sizeof m, sysfile(p) ? "%s is a system file. If you delete it your device becomes corrupt and will not boot until you do a Device reset." : "%s will be gone for good.", path_base(p)); dialog("Delete?", m, "Cancel", "Delete", del_cb, kstrdup(p)); }
    else if (i == 5) app_open(&APP_VIEWER, p);
    kfree(arg);
}
static void add_menu(void *arg, int i) { if (i == 0) dialog_input("New folder", "Folder", "Create", newdir_cb, NULL); else dialog_input(i == 1 ? "New text file" : "New SansasOS app", i == 1 ? "file.txt" : "myapp.sapp", "Create", newfile_cb, NULL); }
static void fb_frame(app_t *a, rect_t r) {
    fb_t *f = a->st; bool bk = false; int h = ui_header(r, f->dir[0] ? path_base(f->dir) : "Storage", &bk); if (bk && !fb_back(a)) { app_close(a); return; }
    bool wr = str_starts(f->dir, "/data") || (sysfile(f->dir) && dev_mode()); int by = r.x + r.w - 56;
    if (wr) { if (ui_icon_btn(ID(0), R(by, r.y + 6, 48, 48), IC_ADD, T.text)) { static const char *const it[] = { "New folder", "New text file", "New SansasOS app (.sapp)" }; sheet("Create", it, 3, add_menu, NULL); } if (f->clip[0] && ui_button(ID(1), R(by - 84, r.y + 11, 78, 38), "Paste", BTN_SOFT)) { char t[300]; snprintf(t, sizeof t, "%s/%s", f->dir, path_base(f->clip)); dirent_t d; if (vfs_stat(t, NULL)) report(E_EXIST, NULL); else if (!vfs_stat(f->clip, &d)) report(E_NOENT, NULL); else { cp_t *c = kzalloc(sizeof *c); if (c) { strlcpy(c->from, f->clip, sizeof c->from); strlcpy(c->to, t, sizeof c->to); c->move = f->cut; busy(f->cut ? "Moving" : "Copying", 2ull * d.size, cp_work, c, cp_done); f->clip[0] = 0; } } } }
    rect_t v = R(r.x, r.y + h, r.w, r.h - h); clipsave_t c = ui_scroll_begin(ID(2), &f->sc, v); int x = r.x + 16, w = r.w - 32, y = v.y + 2 - (int)f->sc.y, y0 = y;
    if (!f->dir[0]) {
        u32 fr, tot; vfs_free_space(&fr, &tot); char s[90]; snprintf(s, sizeof s, "%u MB free of %u MB%s", fr >> 10, tot >> 10, g_os.dev && g_os.dev->ram ? " (temporary)" : ""); ui_card(R(x, y, w, 92)); text_box(&U.g, F_BOLD, 17, R(x + 18, y + 12, w - 36, 24), "OSDrive", TA_LEFT, T.text); ui_progress(R(x + 18, y + 44, w - 36, 9), tot ? (float)(tot - fr) / tot : 0, T.line, T.accent); text_box(&U.g, F_REG, 14, R(x + 18, y + 60, w - 36, 22), s, TA_LEFT, T.sub); y += 106;
        ui_card(R(x, y, w, 8 + 68 * (3 + (dev_mode() ? 1 : 0)))); int i = 0; y += 4;
#define PLACE(ic, col, nm, sub, path) do { if (ui_row(ID(10 + i++), R(x, y, w, 68), ic, col, nm, sub, true)) { go(f, path); } y += 68; } while (0)
        PLACE(IC_DOWNLOAD, 0xFFE8604C, "Downloads", "Apps and files you downloaded", "/data/download"); PLACE(IC_NOTE, 0xFFE0A100, "Notes", "Saved notes", "/data/notes"); PLACE(IC_FOLDER, 0xFF1E88E5, "All files", "Everything on the data partition", "/data"); if (dev_mode()) PLACE(IC_CHIP, 0xFFC2410C, "System", "Changing these files corrupts the device", "/system");
        y += 18; dirent_t *d; int n = vfs_list("/", &d); for (int k = 0; k < n; k++) if (str_starts(d[k].name, "cdrom")) { char p[40]; snprintf(p, sizeof p, "/%s", d[k].name); ui_card(R(x, y, w, 68)); PLACE(IC_DISC, 0xFF7C4DFF, "Disc", "Files on the inserted ISO", p); y += 10; } kfree(d);
    } else if (!f->n) { icon_at(&U.g, IC_FOLDER, r.x + r.w / 2.0f - 30, y + 120, 60, T.line); text_box(&U.g, F_REG, 17, R(x, y + 190, w, 28), "This folder is empty", TA_CENTER, T.sub); }
    else {
        ui_card(R(x, y, w, f->n * 64 + 8)); y += 4;
        for (int i = 0; i < f->n; i++, y += 64) {
            dirent_t *d = &f->d[i]; if (y > v.y + v.h || y + 64 < v.y) continue;
            char s[60], b[16]; datetime_t t; unix_to_date(d->mtime, &t); if (d->dir) strlcpy(s, "Folder", sizeof s); else if (d->mtime) snprintf(s, sizeof s, "%s   %04d-%02d-%02d", fmt_size(d->size, b, 16), t.year, t.month, t.day); else fmt_size(d->size, s, sizeof s);
            int ic = d->dir ? IC_FOLDER : str_ends(d->name, ".apk") ? IC_ANDROID : str_ends(d->name, ".sapp") ? IC_CODE : is_image(d->name) ? IC_IMAGE : IC_FILE; u32 col = d->dir ? 0xFF1E88E5 : str_ends(d->name, ".apk") ? 0xFF2E9E54 : str_ends(d->name, ".sapp") ? 0xFF0E8F9E : is_image(d->name) ? 0xFFB3479B : 0xFF68738F;
            u32 id = ID(100 + i); bool hit = ui_row(id, R(x, y, w, 64), ic, col, d->name, s, d->dir); char p[330]; snprintf(p, sizeof p, "%s/%s", f->dir, d->name);
            if (U.longp && U.active == id) { static const char *const it[] = { "Open", "Copy", "Move", "Rename", "Delete", "View as text" }; U.active = 1; sheet(d->name, it, d->dir ? 5 : 6, item_menu, kstrdup(p)); }
            else if (hit) { if (d->dir) { go(f, p); break; } open_path(p); }
        }
        text_box(&U.g, F_REG, 13, R(x + 6, y + 10, w, 20), "Hold an item for more options", TA_LEFT, T.sub); y += 36;
    }
    ui_scroll_end(&f->sc, v, c, y - y0 + 10);
}
const appdef_t APP_FILES = { .id = "files", .name = "Storage", .tile = TILE_FILES, .open = fb_open, .frame = fb_frame, .back = fb_back, .close = fb_close };

/* ---- viewer ---- */
typedef struct { char path[260]; edit_t ed; bitmap_t *img; bool edit, ro, big; char err[100]; } vw_t;
static void vw_save(vw_t *v) { if (!v->edit || !v->ed.changed || v->ro) return; int r = vfs_write(v->path, v->ed.s, v->ed.len); if (r) toast("Not saved: %s", err_text(r)); else { toast("Saved"); v->ed.changed = false; } }
static void vw_open(app_t *a, const char *p) {
    vw_t *v = a->st; if (v) { vw_save(v); edit_free(&v->ed); bmp_free(v->img); kfree(v); }
    a->st = v = kzalloc(sizeof *v); strlcpy(v->path, p ? p : "", sizeof v->path); strlcpy(a->title, path_base(v->path), sizeof a->title); void *b; u32 n; int r = vfs_read(v->path, &b, &n); if (r) { snprintf(v->err, sizeof v->err, "Cannot open the file: %s", err_text(r)); return; }
    if ((v->img = img_decode(b, n))) { kfree(b); return; }
    v->ro = str_starts(v->path, "/cdrom") || (sysfile(v->path) && !dev_mode()); bool bin = false; if (n > 200000) { n = 200000; v->ro = true; v->big = true; } for (u32 i = 0; i < MIN(n, 4000u); i++) if (!((u8 *)b)[i]) bin = true;
    if (bin) { v->ro = true; str_t s = {0}; const u8 *q = b; for (u32 i = 0; i < MIN(n, 4096u); i += 8) { str_printf(&s, "%05x ", i); for (u32 k = i; k < i + 8 && k < n; k++) str_printf(&s, "%02x ", q[k]); for (u32 k = i; k < i + 8 && k < n; k++) str_putc(&s, q[k] >= 32 && q[k] < 127 ? (char)q[k] : '.'); str_putc(&s, '\n'); } edit_set(&v->ed, s.s ? s.s : ""); str_free(&s); v->big = true; }
    else { ((char *)b)[n] = 0; edit_set(&v->ed, b); } v->ed.cur = v->ed.sel = 0; v->edit = true; kfree(b);
}
static void vw_close(app_t *a) { vw_t *v = a->st; vw_save(v); edit_free(&v->ed); bmp_free(v->img); kfree(v); }
static void vw_frame(app_t *a, rect_t r) {
    vw_t *v = a->st; bool bk = false; int h = ui_header(r, a->title, &bk); if (bk) { app_close(a); return; }
    rect_t q = R(r.x + 12, r.y + h, r.w - 24, r.h - h - 12);
    if (v->err[0]) text_para(&U.g, F_REG, 17, inset(q, 20), v->err, TA_CENTER, T.sub, 1.4f);
    else if (v->img) { float k = MIN((float)q.w / v->img->w, (float)q.h / v->img->h); k = MIN(k, 4); int w = (int)(v->img->w * k), hh = (int)(v->img->h * k); gfx_blit_scaled(&U.g, v->img, R(q.x + (q.w - w) / 2, q.y + (q.h - hh) / 2, w, hh), 255, 0); char s[40]; snprintf(s, sizeof s, "%d x %d", v->img->w, v->img->h); text_box(&U.g, F_REG, 13, R(r.x + r.w - 110, r.y, 98, h), s, TA_RIGHT, T.sub); }
    else {
        gfx_rrect(&U.g, q, 18, T.card); bool en = U.enabled; int nk = U.nkeys; if (v->ro) { int k = 0; for (int i = 0; i < U.nkeys; i++) if (U.keys[i].key >= KEY_UP && U.keys[i].key <= KEY_PGDN) U.keys[k++] = U.keys[i]; U.nkeys = k; }
        ui_field(ID(1), inset(q, 6), &v->ed, "", TF_MULTI | TF_MONO | TF_PLAIN); U.enabled = en; (void)nk; if (v->ro && U.focus == ID(1)) U.touch_kb = false;
        if (v->ro) text_box(&U.g, F_REG, 13, R(r.x + r.w - 110, r.y, 96, h), v->big ? "Preview" : "Read only", TA_RIGHT, T.sub);
        else if (is_package(v->path) && ui_button(ID(2), R(r.x + r.w - 92, r.y + 11, 80, 38), "Run", BTN_FILL)) { vw_save(v); open_package(v->path); }
        else if (!is_package(v->path) && v->ed.changed && ui_button(ID(3), R(r.x + r.w - 92, r.y + 11, 80, 38), "Save", BTN_FILL)) vw_save(v);
    }
}
const appdef_t APP_VIEWER = { .id = "viewer", .name = "Viewer", .tile = TILE_FILES, .open = vw_open, .frame = vw_frame, .close = vw_close };
