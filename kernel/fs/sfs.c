/* SFS: a small copy-on-write filesystem.
 * File data and the file table are always written to free blocks; one of two superblocks is then
 * rewritten to point at the new table. Losing power at any moment leaves the previous state intact. */
#include "fs.h"

typedef struct { char magic[8]; u32 ver, blocks; u64 seq; u32 meta_start, meta_count, meta_len, high; u8 meta_sha[32], self_sha[32]; } PACKED super_t;
static const char SMAGIC[8] = "SFSv1\0\0";

const char *err_text(int e) {
    switch (e) {
    case 0: return "ok"; case E_NOENT: return "not found"; case E_IO: return "drive error"; case E_NOMEM: return "not enough memory";
    case E_EXIST: return "already exists"; case E_NOSPC: return "storage is full"; case E_RO: return "read-only"; case E_INVAL: return "invalid";
    default: return "failed";
    }
}
static int rblk(sfs_t *s, u32 b, u32 n, void *p) { return blk_read(s->dev, s->lba + (u64)b * 8, n * 8, p) ? E_IO : 0; }
static int wblk(sfs_t *s, u32 b, u32 n, const void *p) { return blk_write(s->dev, s->lba + (u64)b * 8, n * 8, p) ? E_IO : 0; }
static inline bool used(sfs_t *s, u32 b) { return s->map[b >> 5] >> (b & 31) & 1; }
static void mark(sfs_t *s, u32 b, u32 n, bool on) { if (on) s->high = MAX(s->high, b + n); for (; n--; b++) { if (on) s->map[b >> 5] |= 1u << (b & 31); else s->map[b >> 5] &= ~(1u << (b & 31)); s->used += on ? 1 : -1; } }

static int super_write(blkdev_t *d, u64 lba, super_t *sb) {
    u8 *b = kzalloc(SFS_BLK); if (!b) return E_NOMEM;
    sha256(sb, sizeof *sb - 32, sb->self_sha); memcpy(b, sb, sizeof *sb);
    int r = blk_write(d, lba + (sb->seq & 1) * 8, 8, b); kfree(b);
    return r ? E_IO : 0;
}
int sfs_format(blkdev_t *d, u64 lba, u32 blocks) {
    u8 *z = kzalloc(SFS_BLK); if (!z) return E_NOMEM;
    int r = blk_write(d, lba, 8, z) || blk_write(d, lba + 8, 8, z) || blk_write(d, lba + 16, 8, z); kfree(z);
    if (r) return E_IO;
    super_t sb = { .ver = 1, .blocks = blocks, .seq = 2, .meta_start = 2, .meta_count = 1, .meta_len = 0 };
    memcpy(sb.magic, SMAGIC, 8); sha256("", 0, sb.meta_sha);
    r = super_write(d, lba, &sb);
    return r ? r : blk_flush(d) ? E_IO : 0;
}
static node_t *add_node(sfs_t *s, const char *path, int plen) {
    if (s->nn == s->cap) { int c = MAX(64, s->cap * 2); node_t *p = krealloc(s->n, c * sizeof *p); if (!p) return NULL; s->n = p; s->cap = c; }
    node_t *n = &s->n[s->nn]; memset(n, 0, sizeof *n);
    if (!(n->path = kstrndup(path, plen))) return NULL;
    s->nn++; return n;
}
static void drop_nodes(sfs_t *s) { for (int i = 0; i < s->nn; i++) { kfree(s->n[i].path); kfree(s->n[i].ext); } kfree(s->n); s->n = NULL; s->nn = s->cap = 0; }
static bool load(sfs_t *s, super_t *sb) {
    if (sb->meta_start < 2 || sb->meta_start + sb->meta_count > s->blocks || sb->meta_len > sb->meta_count * SFS_BLK) return false;
    u8 *m = kmalloc(sb->meta_count * SFS_BLK), h[32]; if (!m) return false;
    if (rblk(s, sb->meta_start, sb->meta_count, m)) { kfree(m); return false; }
    sha256(m, sb->meta_len, h); if (memcmp(h, sb->meta_sha, 32)) { kfree(m); return false; }
    memset(s->map, 0, ((s->blocks + 31) / 32) * 4); s->used = 0; s->high = sb->high <= s->blocks ? sb->high : s->blocks; mark(s, 0, 2, true); mark(s, sb->meta_start, sb->meta_count, true);
    const u8 *p = m, *e = m + sb->meta_len; bool ok = true;
    while (p < e && ok) {
        u8 dir = p[0]; int pl = p[1] | p[2] << 8; const char *path = (const char *)p + 3; p += 3 + pl;
        node_t *n = add_node(s, path, pl); if (!n) { ok = false; break; }
        n->dir = dir; memcpy(&n->mtime, p, 4); memcpy(&n->size, p + 4, 4); memcpy(n->sha, p + 8, 32); n->next = p[40] | p[41] << 8; p += 42;
        if (n->next) { n->ext = kmalloc(n->next * sizeof(ext_t)); if (!n->ext) { ok = false; break; } memcpy(n->ext, p, n->next * 8); p += n->next * 8; }
        for (int i = 0; i < n->next; i++) { if (n->ext[i].start + n->ext[i].count > s->blocks) { ok = false; break; } mark(s, n->ext[i].start, n->ext[i].count, true); }
    }
    kfree(m);
    if (!ok) { drop_nodes(s); return false; }
    s->seq = sb->seq; s->meta_start = sb->meta_start; s->meta_count = sb->meta_count;
    return true;
}
sfs_t *sfs_mount(blkdev_t *d, u64 lba, u32 blocks) {
    sfs_t *s = kzalloc(sizeof *s); u8 *b = kmalloc(SFS_BLK * 2); super_t sb[2]; bool ok[2];
    if (!s || !b) goto bad;
    s->dev = d; s->lba = lba; s->blocks = blocks;
    if (!(s->map = kzalloc(((blocks + 31) / 32) * 4))) goto bad;
    if (blk_read(d, lba, 16, b)) goto bad;
    for (int i = 0; i < 2; i++) {
        memcpy(&sb[i], b + i * SFS_BLK, sizeof sb[i]); u8 h[32]; sha256(&sb[i], sizeof sb[i] - 32, h);
        ok[i] = !memcmp(sb[i].magic, SMAGIC, 8) && !memcmp(h, sb[i].self_sha, 32) && sb[i].blocks == blocks;
    }
    int first = ok[0] && (!ok[1] || sb[0].seq > sb[1].seq) ? 0 : 1;
    if ((ok[first] && load(s, &sb[first])) || (ok[!first] && load(s, &sb[!first]))) { kfree(b); return s; }
bad:
    kfree(b); if (s) kfree(s->map); kfree(s);
    return NULL;
}
void sfs_unmount(sfs_t *s) { if (!s) return; drop_nodes(s); kfree(s->map); kfree(s->freed); kfree(s); }
node_t *sfs_find(sfs_t *s, const char *path) {
    while (*path == '/') path++;
    for (int i = 0; i < s->nn; i++) if (!strcmp(s->n[i].path, path)) return &s->n[i];
    return NULL;
}
/* Prefer one contiguous run; otherwise gather fragments. */
static int alloc(sfs_t *s, u32 need, ext_t **out, bool contig) {
    if (s->blocks - s->used < need + (contig ? 0 : s->meta_count * 2 + 8)) return E_NOSPC;
    u32 run = 0;
    for (u32 b = 2; b < s->blocks; b++) {
        if (!(b & 31) && s->map[b >> 5] == ~0u) { run = 0; b += 31; continue; }
        if (used(s, b)) run = 0;
        else if (++run == need) { *out = kmalloc(sizeof(ext_t)); if (!*out) return E_NOMEM; (*out)[0] = (ext_t){ b + 1 - need, need }; mark(s, b + 1 - need, need, true); return 1; }
    }
    if (contig) return E_NOSPC;
    int n = 0; ext_t *x = NULL;
    for (u32 b = 2; b < s->blocks && need; b++) {
        if (used(s, b)) continue;
        u32 l = 1; while (l < need && b + l < s->blocks && !used(s, b + l)) l++;
        ext_t *y = krealloc(x, (n + 1) * sizeof *y); if (!y || n > 60000) { kfree(x); return E_NOMEM; }
        x = y; x[n++] = (ext_t){ b, l }; mark(s, b, l, true); need -= l; b += l - 1;
    }
    *out = x; return n;
}
static void release_later(sfs_t *s, const ext_t *e, int n) {
    if (s->nfreed + n > s->capfreed) { int c = MAX(32, (s->nfreed + n) * 2); ext_t *p = krealloc(s->freed, c * sizeof *p); if (!p) return; s->freed = p; s->capfreed = c; }
    memcpy(s->freed + s->nfreed, e, n * sizeof *e); s->nfreed += n;
}
static int commit(sfs_t *s) {
    u32 len = 0; for (int i = 0; i < s->nn; i++) len += 45 + strlen(s->n[i].path) + s->n[i].next * 8;
    u32 blk = MAX(1u, (len + SFS_BLK - 1) / SFS_BLK); u8 *m = kzalloc(blk * SFS_BLK), *p = m; ext_t *x = NULL;
    if (!m) return E_NOMEM;
    for (int i = 0; i < s->nn; i++) {
        node_t *n = &s->n[i]; int pl = strlen(n->path);
        *p++ = n->dir; *p++ = (u8)pl; *p++ = (u8)(pl >> 8); memcpy(p, n->path, pl); p += pl;
        memcpy(p, &n->mtime, 4); memcpy(p + 4, &n->size, 4); memcpy(p + 8, n->sha, 32); p[40] = (u8)n->next; p[41] = (u8)(n->next >> 8); p += 42;
        memcpy(p, n->ext, n->next * 8); p += n->next * 8;
    }
    int r = alloc(s, blk, &x, true); if (r < 0) { kfree(m); return r; }
    super_t sb = { .ver = 1, .blocks = s->blocks, .seq = s->seq + 1, .meta_start = x[0].start, .meta_count = blk, .meta_len = len, .high = s->high };
    memcpy(sb.magic, SMAGIC, 8); sha256(m, len, sb.meta_sha);
    r = wblk(s, x[0].start, blk, m); kfree(m); kfree(x);
    if (!r) r = blk_flush(s->dev) ? E_IO : 0;
    if (!r) r = super_write(s->dev, s->lba, &sb);
    if (!r) r = blk_flush(s->dev) ? E_IO : 0;
    if (r) return r;
    mark(s, s->meta_start, s->meta_count, false); s->meta_start = sb.meta_start; s->meta_count = blk; s->seq++;
    for (int i = 0; i < s->nfreed; i++) mark(s, s->freed[i].start, s->freed[i].count, false);
    s->nfreed = 0; s->dirty = false;
    return 0;
}
void sfs_begin(sfs_t *s) { mutex_lock(&s->lock); s->batch++; mutex_unlock(&s->lock); }
int sfs_commit(sfs_t *s) { mutex_lock(&s->lock); if (s->batch) s->batch--; int r = s->batch || !s->dirty ? 0 : commit(s); mutex_unlock(&s->lock); return r; }
static int touch(sfs_t *s) { s->dirty = true; return s->batch ? 0 : commit(s); }

static int mkparents(sfs_t *s, const char *path) {
    for (const char *p = path; (p = strchr(p, '/')); p++) {
        char t[256]; int l = MIN((int)(p - path), 255); memcpy(t, path, l); t[l] = 0;
        node_t *n = sfs_find(s, t);
        if (n && !n->dir) return E_EXIST;
        if (!n) { n = add_node(s, t, l); if (!n) return E_NOMEM; n->dir = 1; n->mtime = time_unix(); s->dirty = true; }
    }
    return 0;
}
int sfs_write(sfs_t *s, const char *path, const void *buf, u32 len) {
    while (*path == '/') path++;
    if (!*path || strlen(path) > 240) return E_INVAL;
    if (s->ro) return E_RO;
    mutex_lock(&s->lock);
    int r = mkparents(s, path), nx = 0; ext_t *x = NULL; u32 need = (len + SFS_BLK - 1) / SFS_BLK;
    node_t *n = r ? NULL : sfs_find(s, path);
    if (!r && n && n->dir) r = E_EXIST;
    if (!r && need) { nx = alloc(s, need, &x, false); if (nx < 0) { r = nx; nx = 0; } }
    if (!r && len) {
        const u8 *p = buf; u32 left = len; u8 *tmp = kmalloc(65536);
        if (!tmp) r = E_NOMEM;
        for (int i = 0; i < nx && !r; i++) for (u32 k = 0; k < x[i].count && !r;) {
            u32 c = x[i].count - k, full = left / SFS_BLK;
            if (full && !((u32)p & 3)) { c = MIN(c, full); r = wblk(s, x[i].start + k, c, p); }
            else { c = MIN(c, 16u); u32 by = MIN(c * SFS_BLK, left); memcpy(tmp, p, by); memset(tmp + by, 0, c * SFS_BLK - by); r = wblk(s, x[i].start + k, c, tmp); }
            u32 by = MIN(c * SFS_BLK, left); p += by; left -= by; k += c;
        }
        kfree(tmp);
    }
    if (!r && !n) { n = add_node(s, path, strlen(path)); if (!n) r = E_NOMEM; }
    if (r) { for (int i = 0; i < nx; i++) mark(s, x[i].start, x[i].count, false); kfree(x); }
    else {
        release_later(s, n->ext, n->next); kfree(n->ext);
        n->ext = x; n->next = nx; n->size = len; n->mtime = time_unix(); sha256(buf, len, n->sha);
        r = touch(s);
    }
    mutex_unlock(&s->lock);
    return r;
}
static int read_node(sfs_t *s, node_t *n, void **buf, u32 *len) {
    u8 *b = kmalloc(ALIGN_UP(n->size, SFS_BLK) + 16); if (!b) return E_NOMEM;
    u8 *p = b; for (int i = 0; i < n->next; i++) { if (rblk(s, n->ext[i].start, n->ext[i].count, p)) { kfree(b); return E_IO; } p += n->ext[i].count * SFS_BLK; }
    b[n->size] = 0; *buf = b; if (len) *len = n->size;
    return 0;
}
int sfs_read(sfs_t *s, const char *path, void **buf, u32 *len) {
    mutex_lock(&s->lock); node_t *n = sfs_find(s, path);
    int r = !n || n->dir ? E_NOENT : read_node(s, n, buf, len);
    mutex_unlock(&s->lock); return r;
}
int sfs_verify_file(sfs_t *s, node_t *n) {
    if (n->dir) return 0;
    void *b; u32 l; u8 h[32]; int r = read_node(s, n, &b, &l); if (r) return r;
    sha256(b, l, h); kfree(b);
    return memcmp(h, n->sha, 32) ? E_INVAL : 0;
}
int sfs_mkdir(sfs_t *s, const char *path) {
    while (*path == '/') path++;
    if (s->ro) return E_RO;
    mutex_lock(&s->lock); int r = 0; node_t *n = sfs_find(s, path);
    if (n) r = n->dir ? 0 : E_EXIST;
    else if (!(r = mkparents(s, path))) { n = add_node(s, path, strlen(path)); if (!n) r = E_NOMEM; else { n->dir = 1; n->mtime = time_unix(); r = touch(s); } }
    mutex_unlock(&s->lock); return r;
}
int sfs_delete(sfs_t *s, const char *path) {
    while (*path == '/') path++;
    if (s->ro) return E_RO;
    mutex_lock(&s->lock); int l = strlen(path), hit = 0, r;
    for (int i = 0; i < s->nn;) {
        node_t *n = &s->n[i];
        if (!strncmp(n->path, path, l) && (!n->path[l] || n->path[l] == '/')) { release_later(s, n->ext, n->next); kfree(n->ext); kfree(n->path); s->n[i] = s->n[--s->nn]; hit++; }
        else i++;
    }
    r = hit ? touch(s) : E_NOENT;
    mutex_unlock(&s->lock); return r;
}
int sfs_rename(sfs_t *s, const char *from, const char *to) {
    while (*from == '/') from++;
    while (*to == '/') to++;
    if (s->ro) return E_RO;
    if (!strcmp(from, to)) return 0;
    mutex_lock(&s->lock); int l = strlen(from), r = 0, hit = 0;
    if (sfs_find(s, to)) r = E_EXIST; else r = mkparents(s, to);
    for (int i = 0; !r && i < s->nn; i++) {
        node_t *n = &s->n[i];
        if (strncmp(n->path, from, l) || (n->path[l] && n->path[l] != '/')) continue;
        str_t np = {0}; str_puts(&np, to); str_puts(&np, n->path + l); kfree(n->path); n->path = np.s; hit++;
    }
    if (!r) r = hit ? touch(s) : E_NOENT;
    mutex_unlock(&s->lock); return r;
}
