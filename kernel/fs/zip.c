#include "zip.h"
static u32 r16(const u8 *p) { return p[0] | p[1] << 8; }
static u32 r32(const u8 *p) { return p[0] | p[1] << 8 | p[2] << 16 | (u32)p[3] << 24; }
bool zip_open(zip_t *z, const u8 *d, u32 len) {
    memset(z, 0, sizeof *z); z->d = d; z->len = len; if (len < 22) return false;
    u32 e = len - 22, stop = e > 66000 ? e - 66000 : 0;
    while (r32(d + e) != 0x06054b50) { if (e == stop) return false; e--; }
    u32 n = r16(d + e + 10), o = r32(d + e + 16); if (o >= len || !(z->e = kzalloc((n + 1) * sizeof *z->e))) return false;
    for (u32 i = 0; i < n; i++) {
        const u8 *p = d + o; if (o + 46 > len || r32(p) != 0x02014b50) break;
        u32 nl = r16(p + 28), xl = r16(p + 30), cl = r16(p + 32), lo = r32(p + 42); zent_t *t = &z->e[z->n]; if (o + 46 + nl > len) break;
        o += 46 + nl + xl + cl;
        if (lo + 30 > len || r32(d + lo) != 0x04034b50) continue;
        t->method = (u16)r16(p + 10); t->crc = r32(p + 16); t->csize = r32(p + 20); t->usize = r32(p + 24); t->off = lo + 30 + r16(d + lo + 26) + r16(d + lo + 28);
        if (t->off > len || t->csize > len - t->off || !(t->name = kstrndup((const char *)p + 46, nl))) continue;
        z->n++;
    }
    return z->n > 0;
}
int zip_find(const zip_t *z, const char *nm) { for (int i = 0; i < z->n; i++) if (!strcmp(z->e[i].name, nm)) return i; return -1; }
int zip_read(const zip_t *z, int i, u8 **out, u32 *len) {
    if (i < 0 || i >= z->n) return E_NOENT;
    zent_t *t = &z->e[i]; if (t->usize > 256u << 20) return E_NOMEM;
    u8 *b = kmalloc(t->usize + 4); if (!b) return E_NOMEM;
    int n = -1; if (t->method == 0 && t->csize == t->usize) { memcpy(b, z->d + t->off, t->usize); n = (int)t->usize; } else if (t->method == 8) n = inflate_raw(z->d + t->off, t->csize, b, t->usize, NULL);
    if (n != (int)t->usize || crc32(0, b, t->usize) != t->crc) { kfree(b); return E_INVAL; }
    b[n] = 0; *out = b; if (len) *len = t->usize; return 0;
}
int zip_get(const zip_t *z, const char *nm, u8 **out, u32 *len) { return zip_read(z, zip_find(z, nm), out, len); }
void zip_close(zip_t *z) { for (int i = 0; i < z->n; i++) kfree(z->e[i].name); kfree(z->e); memset(z, 0, sizeof *z); }
