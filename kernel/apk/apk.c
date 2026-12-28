/* Running APK files: starts a virtual machine per app, combines its windows into the app's screen
 * area and passes touches and keys to it.  Also reads an APK's manifest for the installer. */
#include "nat.h"
#include "res.h"
#include "win.h"
#include "os.h"
#include "../ui/shell.h"

extern jvm *jvm_boot(const u8 **dex, const u32 *len, int n, u32 heap); extern void res_end(jvm *vm);
typedef struct { jvm *vm; surf_t *s; pkg_t p; win_t *wins, *all; int nid; bool closing, shown; int sw, sh; u8 *apk; u32 napk; zip_t z; u8 *dex[8]; int ndex; mutex_t lock; } host_t;
#define HOST(vm) ((host_t *)(vm)->app)

/* ---- the framework: read once, shared by all running apps ---- */
#define FW "/system/framework/"
static const char *const FWD[] = { FW "core.dex", FW "framework.dex", FW "framework2.dex" }; static u8 *fw_d[3]; static u32 fw_n[3]; static mutex_t fw_lock; static int g_uid;
static bool fw_load(void) { mutex_lock(&fw_lock); bool ok = true; for (int i = 0; i < 3 && ok; i++) if (!fw_d[i] && vfs_read(FWD[i], (void **)&fw_d[i], &fw_n[i])) ok = false; mutex_unlock(&fw_lock); return ok; }
bool apk_ready(void) { dirent_t d; return vfs_stat(FWD[1], &d); }
int apk_load_file(jvm *vm, const char *path, u8 **d, u32 *n) { host_t *h = vm->app; if (h && !strcmp(path, h->p.path) && h->apk) { *d = kmalloc(h->napk + 1); if (!*d) return -12; memcpy(*d, h->apk, h->napk); *n = h->napk; return 0; } return vfs_read(path, (void **)d, n); }
jobj *apk_file(jthread *t, const char *name) { host_t *h = t->vm->app; if (!h) return NULL; int i = zip_find(&h->z, name); if (i < 0) return NULL; u8 *d; u32 n; if (zip_read(&h->z, i, &d, &n)) return NULL; jarr *x = arr_new(t, t->vm->c_bytes, n); if (x) memcpy(x->b, d, n); kfree(d); return (jobj *)x; }
void apk_exit(jvm *vm) { host_t *h = vm->app; if (h) { h->closing = true; wake(&h->s->q); } vm->dying = true; }

/* ---- windows ---- */
static win_t *win_id(host_t *h, int id) { for (win_t *w = h->wins; w; w = w->next) if (w->id == id) return w; return NULL; }
extern void *gfx_bitmap_handle(bitmap_t **out, int w, int h); extern void gfx_bitmap_drop(void *bm); extern void gfx_bitmap_alpha(void *bm, bool a);
static void combine(host_t *h) {                                                          /* bottom to top */
    surf_t *s = h->s; if (!s->back || s->back->w != h->sw || s->back->h != h->sh) { bitmap_t *n = bmp_new(h->sw, h->sh); if (!n) return; mutex_lock(&s->lock); bmp_free(s->back); s->back = n; mutex_unlock(&s->lock); }
    gc_t g = gc_for(s->back); bool any = false; for (win_t *w = h->wins; w; w = w->next) { if (!w->visible || !w->bm || !w->drawn) continue; if (!any) { if (w->media || !w->opaque || w->x > 0 || w->y > 0 || w->x + w->w < h->sw || w->y + w->h < h->sh) gfx_rect(&g, R(0, 0, h->sw, h->sh), 0xFF000000); any = true; } if (w->dim > 0) gfx_rect(&g, R(0, 0, h->sw, h->sh), (u32)(MIN(w->dim, 1) * 255) << 24); gfx_blit(&g, w->bm, w->x, w->y, (int)(CLAMP(w->alpha, 0, 1) * 256)); }
    if (any) { s->back->opaque = true; surf_show(s); }
}
void win_posted(jthread *t, win_t *w) {
    host_t *h = HOST(t->vm); u32 now = now_ms(), el = now - w->posted; if (w->media && el < 16) { u32 f = irq_save(); gil_unlock(t); wait_on(&w->posted, 16 - el); irq_restore(f); gil_lock(t); } w->posted = now_ms(); if (*t->vm->stop || !w->alive) return; mutex_lock(&h->lock); combine(h); mutex_unlock(&h->lock);
}
#define WN "sansas/app/Native"
N(w_add) { host_t *h = HOST(t->vm); win_t *w = kzalloc(sizeof *w); w->id = ++h->nid; w->type = (int)a[0]; w->parent = win_id(h, (int)a[1]); w->media = a[2]; w->alive = true; w->alpha = 1; win_t **p = &h->wins; if (w->media && w->parent) while (*p && *p != w->parent) p = &(*p)->next; else while (*p && !(w->type < 2000 && (*p)->type >= 2000)) p = &(*p)->next; w->next = *p; *p = w; r[0] = (u32)w->id; }
N(w_place) {
    host_t *h = HOST(t->vm); win_t *w = win_id(h, (int)a[0]); if (!w) return; int W = (int)a[3], H = (int)a[4]; bool vis = a[5]; bool moved = w->x != (int)a[1] || w->y != (int)a[2] || w->visible != vis || w->alpha != FL(a[7]) || w->dim != FL(a[8]); w->x = (int)a[1]; w->y = (int)a[2]; w->visible = vis; w->opaque = a[6]; w->alpha = FL(a[7]); w->dim = FL(a[8]);
    if (vis && W > 0 && H > 0 && (!w->bm || w->bm->w != W || w->bm->h != H)) { bitmap_t *b; void *n = gfx_bitmap_handle(&b, W, H); if (!n) { jthrow(t, "java/lang/OutOfMemoryError", "window %dx%d", W, H); return; } mutex_lock(&h->lock); if (w->bmh) gfx_bitmap_drop(w->bmh); w->bmh = n; w->bm = b; w->w = W; w->h = H; w->fresh = true; w->drawn = false; mutex_unlock(&h->lock); r[0] = 1; }
    if (w->bmh) gfx_bitmap_alpha(w->bmh, !w->opaque); if (moved && w->drawn) { mutex_lock(&h->lock); combine(h); mutex_unlock(&h->lock); }
}
N(w_surf) { host_t *h = HOST(t->vm); RJ(r, (u32)win_id(h, (int)a[0])); } N(w_rem) { host_t *h = HOST(t->vm); mutex_lock(&h->lock); for (win_t **p = &h->wins; *p; p = &(*p)->next) if ((*p)->id == (int)a[0]) { win_t *w = *p; *p = w->next; w->alive = false; w->visible = false; if (w->bmh && !w->locked) { gfx_bitmap_drop(w->bmh); w->bmh = NULL; w->bm = NULL; } w->next = h->all; h->all = w; for (win_t *q = h->wins; q; q = q->next) if (q->parent == w) q->parent = NULL; break; } if (h->wins) combine(h); mutex_unlock(&h->lock); }
N(w_kb) { HOST(t->vm)->s->want_kb = a[0]; ev_kick(); } N(w_light) { HOST(t->vm)->s->light_bars = a[0]; } N(w_close) { apk_exit(t->vm); }
N(w_crash) { surf_t *s = HOST(t->vm)->s; if (!s->crash[0] && a[0]) str_utf8(REF(a[0]), s->crash, sizeof s->crash); apk_exit(t->vm); } N(w_msg) { char b[200]; str_utf8(REF(a[0]), b, sizeof b); toast("%s", b); } extern bool phone_open_link(const char *url); N(w_open) { char b[600]; str_utf8(REF(a[0]), b, sizeof b); r[0] = phone_open_link(b); } N(w_online) { r[0] = (u32)net_status(); } N(w_zero) { r[0] = 0; }
/* the first certificate inside META-INF/x.RSA (PKCS #7): what Android calls the app's signature */
static const u8 *der(const u8 **p, const u8 *e, int *tag, u32 *n) { const u8 *s = *p; if (s + 2 > e) return NULL; *tag = *s++; u32 l = *s++; if (l & 128) { int k = l & 127; l = 0; if (k > 4 || s + k > e) return NULL; while (k--) l = l << 8 | *s++; } if (l > (u32)(e - s)) return NULL; *n = l; *p = s + l; return s; }
N(w_cert) { host_t *h = HOST(t->vm); for (int i = 0; i < h->z.n; i++) { const char *nm = h->z.e[i].name; if (strncmp(nm, "META-INF/", 9) || !(str_ends(nm, ".RSA") || str_ends(nm, ".DSA") || str_ends(nm, ".EC"))) continue; u8 *d; u32 n; if (zip_read(&h->z, i, &d, &n)) return; const u8 *p = d, *e = d + n, *q; int tag; u32 l; if ((q = der(&p, e, &tag, &l))) { p = q; e = q + l; der(&p, e, &tag, &l); q = der(&p, e, &tag, &l); if (q) { p = q; e = q + l; q = der(&p, e, &tag, &l); if (q) { p = q; e = q + l; const u8 *c = NULL; while (p < e) { q = der(&p, e, &tag, &l); if (!q) break; if (tag == 0xA0) { const u8 *z = q, *s = q; if (der(&z, q + l, &tag, &l)) { c = s; l = (u32)(z - s); } break; } } if (c) { jarr *x = arr_new(t, t->vm->c_bytes, l); if (x) memcpy(x->b, c, l); r[0] = (u32)x; } } } } kfree(d); return; } }
static const natdef_j WT[] = { { WN, "winAdd", w_add }, { WN, "winPlace", w_place }, { WN, "winSurface", w_surf }, { WN, "winRemove", w_rem }, { WN, "keyboard", w_kb }, { WN, "lightBars", w_light }, { WN, "close", w_close }, { WN, "crash", w_crash }, { WN, "message", w_msg }, { WN, "open", w_open }, { WN, "online", w_online }, { WN, "permission", w_zero }, { WN, "certificate", w_cert } };

/* ---- events: called by the main message queue when it has nothing else to do ---- */
void *apk_wait_obj(jvm *vm) { host_t *h = vm->app; return h ? (void *)&h->s->q : NULL; }
static bool send(jthread *t, int type, int x, int y, int code, int ch, int meta) { jcalls(t, "sansas/app/Main", "event", "(IIIIII)V", NULL, type, x, y, code, ch, meta); return true; }
bool apk_events(jthread *t) {
    host_t *h = HOST(t->vm); if (!h) return false; surf_t *s = h->s; event_t e; bool vis = now_ms() - s->seen < 1000; if (vis != h->shown) { h->shown = vis; return send(t, 7, vis, 0, 0, 0, 0); }
    if (s->w != h->sw || s->h != h->sh) { h->sw = s->w; h->sh = s->h; return send(t, 6, s->w, s->h, 0, 0, 0); } if (!surf_poll(s, &e, 0)) return false;
    static const struct { u16 k; u8 a; } K[] = { { KEY_ESC, 4 }, { KEY_ENTER, 66 }, { KEY_BACKSPACE, 67 }, { KEY_TAB, 61 }, { KEY_UP, 19 }, { KEY_DOWN, 20 }, { KEY_LEFT, 21 }, { KEY_RIGHT, 22 }, { KEY_HOME, 122 }, { KEY_END, 123 }, { KEY_PGUP, 92 }, { KEY_PGDN, 93 }, { KEY_DEL, 112 }, { KEY_MENU, 82 } };
    switch (e.type) { case EV_DOWN: return send(t, 1, e.x, e.y, 0, 0, 0); case EV_MOVE: return send(t, 2, e.x, e.y, 0, 0, 0); case EV_UP: return send(t, 3, e.x, e.y, 0, 0, 0); case EV_WHEEL: return send(t, 4, e.x, e.y, e.wheel, 0, 0); case EV_KEY: { int code = 0; for (int i = 0; i < ARRAY_LEN(K); i++) if (K[i].k == e.key) code = K[i].a; if (!code && !e.ch) return false; return send(t, 5, 0, 0, code, code ? 0 : (int)e.ch, (e.mods & MOD_SHIFT ? 1 : 0) | (e.mods & MOD_ALT ? 2 : 0) | (e.mods & MOD_CTRL ? 0x1000 : 0)); } } return false;
}

/* ---- life of an app ---- */
static void apk_main(void *arg) {
    host_t *h = arg; surf_t *s = h->s; const u8 *d[3]; jthread *t = NULL; u32 t0 = now_ms(); char nm[40], mk[200]; int r;
    if (!fw_load()) { strlcpy(s->crash, "The Android part of the system is missing. Do a Device reset.", sizeof s->crash); goto end; }
    if ((r = vfs_read(h->p.path, (void **)&h->apk, &h->napk))) { snprintf(s->crash, sizeof s->crash, "Cannot read the app: %s", err_text(r)); goto end; } if (!zip_open(&h->z, h->apk, h->napk)) { strlcpy(s->crash, "The APK file is damaged.", sizeof s->crash); goto end; }
    for (int i = 0; i < 3; i++) d[i] = fw_d[i]; size_t lim = kmem_free() / 2; h->vm = jvm_boot(d, fw_n, 3, (u32)MIN(lim, 160u << 20)); if (!h->vm) { strlcpy(s->crash, "Not enough memory to start this app.", sizeof s->crash); goto end; }
    jvm *vm = h->vm; vm->app = h; vm->surf = s; vm->stop = &s->quit; vm->uid = ++g_uid; strlcpy(vm->pkg, h->p.id, sizeof vm->pkg); nat_register(WT, ARRAY_LEN(WT)); t = vm->threads;
    for (int i = 0; i < 8; i++) { u32 n; snprintf(nm, sizeof nm, i ? "classes%d.dex" : "classes.dex", i + 1); if (zip_get(&h->z, nm, &h->dex[i], &n)) break; h->ndex++; if (!dex_add(vm, h->dex[i], n, true)) { snprintf(s->crash, sizeof s->crash, "%s is damaged.", nm); goto end; } } if (!h->ndex) { strlcpy(s->crash, "This APK contains no program code.", sizeof s->crash); goto end; }
    snprintf(mk, sizeof mk, "/data/user/%s", vm->pkg); vfs_mkdir("/data/user"); vfs_mkdir(mk); vfs_mkdir("/data/sdcard"); kprintf("apk: %s: machine ready after %u ms\n", vm->pkg, now_ms() - t0);
    { volatile u32 p = (u32)str_new8(t, vm->pkg), f = (u32)str_new8(t, h->p.path); jcalls(t, "sansas/app/Main", "start", "(Ljava/lang/String;Ljava/lang/String;II)V", NULL, p, f, h->sw, h->sh); }
    if (t->exc && !vm->dying && !s->quit) { exc_dump(t, t->exc); if (!s->crash[0]) exc_text(t, t->exc, s->crash, sizeof s->crash); }
end:
    if (h->vm) {
        jvm *vm = h->vm; bool q = s->quit; s->quit = true; vm->dying = true; if (t) { gil_unlock(t); for (int i = 0; i < 400 && vm->nlive > 1; i++) { for (jthread *k = vm->threads; k; k = k->next) { if (k->wait_obj && k->wait_obj->mon) wake(&k->wait_obj->mon->waiting); wake(&k->interrupted); wake(&k->parked); } sleep_ms(5); } gil_lock(t); }
        for (jthread *k = vm->threads; k; k = k->next) if (k != t) kprintf("apk: thread %s still here: %s%s\n", k->tname, k->wait_obj ? "waits on " : "runs ", k->wait_obj ? k->wait_obj->cls->desc : k->fp && k->fp->m ? k->fp->m->name : "?");
        kprintf("apk: %s ended, %u KB used, %u collections, %u threads left\n", vm->pkg, vm->used >> 10, vm->gcs, vm->nlive - 1); (void)q;
        if (vm->nlive <= 1) { os_end(vm); res_end(vm); for (int k = 0; k < 2; k++) for (win_t *w = k ? h->all : h->wins, *n; w; w = n) { n = w->next; if (w->bmh) gfx_bitmap_drop(w->bmh); kfree(w); } thread_detach(t); jvm_free(vm); for (int i = 0; i < h->ndex; i++) kfree(h->dex[i]); } else { g_app_stuck = true; os_end(vm); s->th = NULL; s->dead = true; ev_kick(); return; }
    }
    zip_close(&h->z); kfree(h->apk); kfree(h); s->th = NULL; s->dead = true; ev_kick();
}
static void apk_stop(surf_t *s) { wake(&s->q); }
surf_t *apk_start(pkg_t *p, int w, int hh) {
    surf_t *s = kzalloc(sizeof *s); host_t *h = kzalloc(sizeof *h); if (!s || !h) { kfree(s); kfree(h); return NULL; } s->w = h->sw = w; s->h = h->sh = hh; s->seen = now_ms(); s->stop = apk_stop; h->s = s; h->p = *p; h->p.icon = NULL; h->shown = true; s->rt = h;
    s->th = thread_new("apk", apk_main, h, PRIO_APP, 512 << 10); if (!s->th) { kfree(s); kfree(h); return NULL; } s->th->app = s; return s;
}
void apk_unload(void) { for (int i = 0; i < 3; i++) { kfree(fw_d[i]); fw_d[i] = NULL; } }

/* ---- the installer's view of an APK ---- */
static bitmap_t *pic(rtab_t *tb, u32 id) {                                                /* best bitmap of a drawable, NULL for XML ones */
    static const int D[] = { 320, 480, 240, 640, 160 }; for (int i = 0; i < 5; i++) { rval_t v; if (!res_value(tb, id, D[i], &v)) return NULL; for (int k = 0; k < 10 && v.type == RV_REF; k++) if (!res_value(tb, v.data, D[i], &v)) return NULL; char p[260]; if (!res_text(tb, &v, p, sizeof p) || v.cookie < 0) return NULL; if (str_ends(p, ".xml")) return NULL; u8 *d; u32 n; if (zip_get(&tb->f[v.cookie]->z, p, &d, &n)) continue; bitmap_t *b = img_decode(d, n); kfree(d); if (b) { bitmap_t *s = b->w == 96 && b->h == 96 ? b : img_scale(b, 96, 96); if (s != b) bmp_free(b); return s; } } return NULL;
}
static void attr_text(rtab_t *tb, axp_t *p, u32 id, char *o, int cap) {
    int i = axp_find(p, id); o[0] = 0; if (i < 0) return; const u8 *q = axp_attr(p, i); u32 d = *(const u32 *)(q + 16); if (q[15] == RV_STRING) { pool_get(&p->x->pool, d, o, cap); return; } if (q[15] == RV_REF) { rval_t v; if (res_get(tb, d, &v)) { if (v.type == RV_STRING) res_text(tb, &v, o, cap); else snprintf(o, cap, "%d", (int)v.data); } return; } if (q[15] >= 0x10) snprintf(o, cap, "%d", (int)d);
}
int apk_inspect(const u8 *d, u32 len, pkginfo_t *o) {
    if (!apk_ready()) { strlcpy(o->err, "This build has no Android support.", sizeof o->err); return -1; } rfile_t *f = rfile_open(d, len, "apk"); if (!f) { strlcpy(o->err, "The APK file is damaged.", sizeof o->err); return -1; } int rc = -1; u8 *m; u32 mn; axml_t *x = NULL;
    if (zip_get(&f->z, "AndroidManifest.xml", &m, &mn) || !(x = axml_open(m, mn))) { strlcpy(o->err, "This is not an Android app: it has no manifest.", sizeof o->err); goto out; }
    rtab_t *tb = kzalloc(sizeof *tb); tb->f[0] = f; tb->n = 1; tb->cfg = (rcfg_t){ .lang = { 'e', 'n' }, .country = { 'U', 'S' }, .orient = 1, .touch = 3, .density = 320, .kbd = 1, .nav = 1, .inflags = 1, .w = 480, .h = 800, .sdk = 23, .layout = 0x12, .uimode = 0x11, .swdp = 320, .wdp = 320, .hdp = 533 };
    axp_t p = { .x = x }; char e[80], b[260]; int min = 1, np = 0; bool app = false, dexed = zip_find(&f->z, "classes.dex") >= 0; u32 icon = 0; static const struct { const char *n, *t; } PT[] = { { "INTERNET", "Full internet access" }, { "CAMERA", "Take pictures and videos" }, { "RECORD_AUDIO", "Record audio" }, { "ACCESS_FINE_LOCATION", "See your exact location" }, { "ACCESS_COARSE_LOCATION", "See your approximate location" }, { "READ_CONTACTS", "Read your contacts" }, { "WRITE_EXTERNAL_STORAGE", "Read and change files in Storage" }, { "READ_EXTERNAL_STORAGE", "Read files in Storage" }, { "VIBRATE", "Control vibration" }, { "WAKE_LOCK", "Keep the phone awake" }, { "RECEIVE_BOOT_COMPLETED", "Start when the phone starts" }, { "ACCESS_NETWORK_STATE", "See network connections" }, { "READ_PHONE_STATE", "Read the phone's identity" }, { "SEND_SMS", "Send text messages" }, { "CALL_PHONE", "Make phone calls" }, { "BLUETOOTH", "Use Bluetooth" } };
    while (axp_next(&p) != AX_END_DOC) {
        if (p.ev != AX_START) continue; pool_get(&x->pool, *(const u32 *)(p.cur + 20), e, sizeof e);
        if (!strcmp(e, "manifest")) { for (int i = 0; i < axp_attrs(&p); i++) { const u8 *q = axp_attr(&p, i); pool_get(&x->pool, *(const u32 *)(q + 4), b, sizeof b); if (!strcmp(b, "package")) pool_get(&x->pool, *(const u32 *)(q + 8), o->p.id, sizeof o->p.id); } attr_text(tb, &p, 0x0101021c, o->p.version, sizeof o->p.version); }
        else if (!strcmp(e, "uses-sdk")) { attr_text(tb, &p, 0x0101020c, b, sizeof b); if (b[0]) min = atoi(b); if (b[0] && !min) min = 99; }
        else if (!strcmp(e, "uses-permission")) { attr_text(tb, &p, 0x01010003, b, sizeof b); const char *n = strrchr(b, '.'); n = n ? n + 1 : b; for (int i = 0; i < ARRAY_LEN(PT); i++) if (!strcmp(PT[i].n, n) && !(o->perms.s && strstr(o->perms.s, PT[i].t))) { str_printf(&o->perms, "%s\n", PT[i].t); np++; } }
        else if (!strcmp(e, "application") && !app) { app = true; attr_text(tb, &p, 0x01010001, o->p.label, sizeof o->p.label); int i = axp_find(&p, 0x01010002); if (i >= 0 && axp_attr(&p, i)[15] == RV_REF) icon = *(const u32 *)(axp_attr(&p, i) + 16); i = axp_find(&p, 0x010103f4); if (i >= 0 && *(const u32 *)(axp_attr(&p, i) + 16)) o->p.game = true; i = axp_find(&p, 0x01010545); (void)i; }
    }
    if (icon) o->p.icon = pic(tb, icon); kfree(tb); (void)np; if (!o->p.label[0]) strlcpy(o->p.label, o->p.id, sizeof o->p.label); if (!o->p.version[0]) strlcpy(o->p.version, "1.0", sizeof o->p.version); o->p.type = PK_APK;
    bool native = false; for (int i = 0; i < f->z.n && !native; i++) native = !strncmp(f->z.e[i].name, "lib/", 4) && str_ends(f->z.e[i].name, ".so");
    if (!o->p.id[0]) strlcpy(o->err, "The manifest names no app.", sizeof o->err); else if (!dexed) strlcpy(o->err, "This APK has no program code. It may be one part of a split app.", sizeof o->err); else if (min > 23) snprintf(o->err, sizeof o->err, "This app needs a newer Android (API %d). SansasOS runs apps made for Android 6.0 or older (API 23).", min); else rc = 0;
    if (!rc && native) str_puts(&o->notes, "This app contains native ARM or x86 code. SansasOS cannot run native code, so the app may close by itself.\n");
out: axml_close(x); rfile_close(f); return rc;
}
