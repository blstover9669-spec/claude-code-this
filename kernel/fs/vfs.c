/* CD discs (ISO 9660 with Joliet or Rock Ridge names) and the /system /data /cdromN namespace. */
#include "fs.h"

typedef struct { blkdev_t *d; u32 root, rlen; bool joliet, ok; char label[34]; u32 size; } iso_t;
static iso_t isos[4]; static int nisos;

int iso_refresh(void) {
    nisos = 0;
    for (int i = 0; i < g_nblk && nisos < 4; i++) {
        blkdev_t *d = g_blk[i]; if (!d->cd || blk_flush(d) || d->sectors < 20) continue;
        u8 *b = kmalloc(2048); if (!b) break;
        iso_t v = { .d = d };
        for (u32 s = 16; s < 32; s++) {
            if (blk_read(d, s, 1, b) || memcmp(b + 1, "CD001", 5) || b[0] == 255) break;
            bool jol = b[0] == 2 && b[88] == '%' && b[89] == '/' && (b[90] == '@' || b[90] == 'C' || b[90] == 'E');
            if (b[0] != 1 && !jol) continue;
            v.root = *(u32 *)(b + 156 + 2); v.rlen = *(u32 *)(b + 156 + 10); v.joliet = jol; v.ok = true;
            if (b[0] == 1) { memcpy(v.label, b + 40, 32); for (int k = 32; k && v.label[k - 1] == ' '; k--) v.label[k - 1] = 0; }
        }
        kfree(b); if (v.ok) isos[nisos++] = v;
    }
    return nisos;
}
/* walk one directory; cb returns true to stop */
typedef bool (*iso_cb)(void *u, const char *name, u32 lba, u32 len, bool dir);
static int iso_walk(iso_t *v, u32 lba, u32 len, iso_cb cb, void *u) {
    len = ALIGN_UP(MIN(len, 4u << 20), 2048u);
    u8 *b = kmalloc(len); if (!b) return E_NOMEM;
    if (blk_read(v->d, lba, len / 2048, b)) { kfree(b); return E_IO; }
    for (u32 o = 0; o < len;) {
        u8 *r = b + o; if (!r[0]) { o = (o / 2048 + 1) * 2048; continue; }
        if (o + r[0] > len) break;
        int nl = r[32]; char nm[128]; int k = 0;
        if (!(nl == 1 && r[33] <= 1)) {
            if (v->joliet) for (int i = 0; i + 1 < nl && k < 120; i += 2) { u32 c = r[33 + i] << 8 | r[34 + i]; if (c == ';') break; k += utf8_put(nm + k, c); }
            else {
                for (int i = 0; i < nl && r[33 + i] != ';' && k < 120; i++) { char c = (char)r[33 + i]; nm[k++] = c >= 'A' && c <= 'Z' ? c + 32 : c; }
                if (k && nm[k - 1] == '.') k--;
                for (int p = (33 + nl + 1) & ~1; p + 4 < r[0] && r[p + 2] >= 5; p += r[p + 2])                          /* Rock Ridge NM */
                    if (r[p] == 'N' && r[p + 1] == 'M' && !(r[p + 4] & 6)) { k = MIN(r[p + 2] - 5, 120); memcpy(nm, r + p + 5, k); break; }
            }
            nm[k] = 0;
            if (cb(u, nm, *(u32 *)(r + 2), *(u32 *)(r + 10), r[25] & 2)) { kfree(b); return 1; }
        }
        o += r[0];
    }
    kfree(b); return 0;
}
typedef struct { const char *want; int wl; u32 lba, len; bool dir; } find_t;
static bool find_cb(void *u, const char *nm, u32 lba, u32 len, bool dir) {
    find_t *f = u; if ((int)strlen(nm) != f->wl || strnicmp(nm, f->want, f->wl)) return false;
    f->lba = lba; f->len = len; f->dir = dir; return true;
}
static bool iso_lookup(iso_t *v, const char *path, find_t *f) {
    f->lba = v->root; f->len = v->rlen; f->dir = true;
    while (*path) {
        while (*path == '/') path++;
        if (!*path) break;
        const char *e = strchr(path, '/'); f->want = path; f->wl = e ? (int)(e - path) : (int)strlen(path);
        if (!f->dir || iso_walk(v, f->lba, f->len, find_cb, f) != 1) return false;
        path += f->wl;
    }
    return true;
}
typedef struct { dirent_t *d; int n, cap; } list_t;
static dirent_t *list_add(list_t *l) {
    if (l->n == l->cap) { int c = MAX(16, l->cap * 2); dirent_t *p = krealloc(l->d, c * sizeof *p); if (!p) return NULL; l->d = p; l->cap = c; }
    dirent_t *e = &l->d[l->n++]; memset(e, 0, sizeof *e); return e;
}
static bool list_cb(void *u, const char *nm, u32 lba, u32 len, bool dir) { (void)lba; dirent_t *e = list_add(u); if (!e) return true; strlcpy(e->name, nm, sizeof e->name); e->dir = dir; e->size = dir ? 0 : len; return false; }

/* ---- namespace ---- */
const char *path_base(const char *p) { const char *s = strrchr(p, '/'); return s ? s + 1 : p; }
static sfs_t *route(const char *path, const char **rest, iso_t **iso) {
    *iso = NULL;
    if (str_starts(path, "/system")) { *rest = path + 7; if (**rest == '/' || !**rest) return g_os.sys; }
    if (str_starts(path, "/data")) { *rest = path + 5; if (**rest == '/' || !**rest) return g_os.data; }
    if (str_starts(path, "/cdrom") && path[6] >= '0' && path[6] < '0' + nisos) { *rest = path + 7; *iso = &isos[path[6] - '0']; }
    return NULL;
}
int vfs_read(const char *path, void **buf, u32 *len) {
    const char *r; iso_t *v; sfs_t *s = route(path, &r, &v);
    if (s) return sfs_read(s, r, buf, len);
    if (!v) return E_NOENT;
    find_t f; if (!iso_lookup(v, r, &f) || f.dir) return E_NOENT;
    u8 *b = kmalloc(ALIGN_UP(f.len, 2048u) + 16); if (!b) return E_NOMEM;
    if (f.len && blk_read(v->d, f.lba, (f.len + 2047) / 2048, b)) { kfree(b); return E_IO; }
    b[f.len] = 0; *buf = b; if (len) *len = f.len; return 0;
}
int vfs_write(const char *p, const void *b, u32 n) { const char *r; iso_t *v; sfs_t *s = route(p, &r, &v); return s ? sfs_write(s, r, b, n) : v ? E_RO : E_NOENT; }
int vfs_mkdir(const char *p) { const char *r; iso_t *v; sfs_t *s = route(p, &r, &v); return s ? sfs_mkdir(s, r) : v ? E_RO : E_NOENT; }
int vfs_delete(const char *p) { const char *r; iso_t *v; sfs_t *s = route(p, &r, &v); return s ? (*r && strcmp(r, "/") ? sfs_delete(s, r) : E_INVAL) : v ? E_RO : E_NOENT; }
int vfs_rename(const char *a, const char *b) {
    const char *ra, *rb; iso_t *va, *vb; sfs_t *x = route(a, &ra, &va), *y = route(b, &rb, &vb);
    if (x && x == y) return sfs_rename(x, ra, rb);
    int r = vfs_copy(a, b); return r ? r : vfs_delete(a);
}
int vfs_copy(const char *a, const char *b) { void *d; u32 n; int r = vfs_read(a, &d, &n); if (r) return r; r = vfs_write(b, d, n); kfree(d); return r; }
bool vfs_stat(const char *p, dirent_t *o) {
    const char *r; iso_t *v; sfs_t *s = route(p, &r, &v); dirent_t e = {0}; strlcpy(e.name, path_base(p), sizeof e.name);
    if (s) { while (*r == '/') r++; if (!*r) e.dir = true; else { mutex_lock(&s->lock); node_t *n = sfs_find(s, r); if (n) { e.dir = n->dir; e.size = n->size; e.mtime = n->mtime; } mutex_unlock(&s->lock); if (!n) return false; } }
    else if (v) { find_t f; if (!iso_lookup(v, r, &f)) return false; e.dir = f.dir; e.size = f.dir ? 0 : f.len; }
    else return false;
    if (o) *o = e;
    return true;
}
int vfs_list(const char *dir, dirent_t **out) {
    const char *r; iso_t *v; list_t l = {0};
    *out = NULL;
    if (!strcmp(dir, "/") || !*dir) {
        dirent_t *e; if ((e = list_add(&l))) { strlcpy(e->name, "data", 8); e->dir = true; } if ((e = list_add(&l))) { strlcpy(e->name, "system", 8); e->dir = true; }
        for (int i = 0; i < nisos; i++) if ((e = list_add(&l))) { snprintf(e->name, sizeof e->name, "cdrom%d", i); e->dir = true; }
        *out = l.d; return l.n;
    }
    sfs_t *s = route(dir, &r, &v);
    if (s) {
        while (*r == '/') r++;
        int pl = strlen(r); while (pl && r[pl - 1] == '/') pl--;
        mutex_lock(&s->lock);
        for (int i = 0; i < s->nn; i++) {
            node_t *n = &s->n[i]; const char *q = n->path;
            if (pl) { if (strncmp(q, r, pl) || q[pl] != '/') continue; q += pl + 1; }
            if (strchr(q, '/')) continue;
            dirent_t *e = list_add(&l); if (!e) break;
            strlcpy(e->name, q, sizeof e->name); e->dir = n->dir; e->size = n->size; e->mtime = n->mtime;
        }
        mutex_unlock(&s->lock);
    } else if (v) { find_t f; if (!iso_lookup(v, r, &f) || !f.dir) return E_NOENT; iso_walk(v, f.lba, f.len, list_cb, &l); }
    else return E_NOENT;
    for (int i = 1; i < l.n; i++) for (int k = i; k > 0; k--) {                                    /* folders first, then by name */
        dirent_t *a = &l.d[k - 1], *b = &l.d[k]; if (a->dir > b->dir || (a->dir == b->dir && stricmp(a->name, b->name) <= 0)) break;
        dirent_t t = *a; *a = *b; *b = t;
    }
    *out = l.d; return l.n;
}
void vfs_free_space(u32 *f, u32 *t) { sfs_t *s = g_os.data; *t = s ? s->blocks * 4 : 0; *f = s ? (s->blocks - s->used) * 4 : 0; }
