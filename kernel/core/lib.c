/* CRC-32, SHA-1, SHA-256, DEFLATE decompression and random numbers. */
#include "k.h"

u32 crc32(u32 crc, const void *data, size_t n) {
    static u32 tab[256];
    if (!tab[1]) for (u32 i = 0; i < 256; i++) { u32 c = i; for (int k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320u ^ c >> 1 : c >> 1; tab[i] = c; }
    const u8 *p = data; crc = ~crc;
    while (n--) crc = tab[(crc ^ *p++) & 255] ^ crc >> 8;
    return ~crc;
}
#define ROR(x, n) ((x) >> (n) | (x) << (32 - (n)))
static const u32 K256[64] = {
    0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
    0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
    0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
    0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2 };
static void sha_block(u32 *h, const u8 *p) {
    u32 w[64], a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], i = h[7];
    for (int t = 0; t < 16; t++) w[t] = __builtin_bswap32(((const u32 *)p)[t]);
    for (int t = 16; t < 64; t++) w[t] = w[t - 16] + (ROR(w[t - 15], 7) ^ ROR(w[t - 15], 18) ^ w[t - 15] >> 3) + w[t - 7] + (ROR(w[t - 2], 17) ^ ROR(w[t - 2], 19) ^ w[t - 2] >> 10);
    for (int t = 0; t < 64; t++) {
        u32 t1 = i + (ROR(e, 6) ^ ROR(e, 11) ^ ROR(e, 25)) + ((e & f) ^ (~e & g)) + K256[t] + w[t];
        u32 t2 = (ROR(a, 2) ^ ROR(a, 13) ^ ROR(a, 22)) + ((a & b) ^ (a & c) ^ (b & c));
        i = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
    }
    h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += i;
}
void sha256_init(sha256_t *s) {
    static const u32 iv[8] = { 0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19 };
    memcpy(s->h, iv, 32); s->len = 0; s->fill = 0;
}
void sha256_update(sha256_t *s, const void *data, size_t n) {
    const u8 *p = data; s->len += n;
    if (s->fill) { u32 k = MIN(64 - s->fill, n); memcpy(s->buf + s->fill, p, k); s->fill += k; p += k; n -= k; if (s->fill < 64) return; sha_block(s->h, s->buf); s->fill = 0; }
    for (; n >= 64; n -= 64, p += 64) sha_block(s->h, p);
    memcpy(s->buf, p, n); s->fill = n;
}
void sha256_final(sha256_t *s, u8 out[32]) {
    u64 bits = s->len * 8; u8 z = 0x80; sha256_update(s, &z, 1); z = 0;
    while (s->fill != 56) sha256_update(s, &z, 1);
    u8 l[8]; for (int i = 0; i < 8; i++) l[i] = (u8)(bits >> (56 - 8 * i));
    sha256_update(s, l, 8);
    for (int i = 0; i < 8; i++) ((u32 *)out)[i] = __builtin_bswap32(s->h[i]);
}
void sha256(const void *d, size_t n, u8 out[32]) { sha256_t s; sha256_init(&s); sha256_update(&s, d, n); sha256_final(&s, out); }

/* ---- DEFLATE (RFC 1951) ---- */
typedef struct { const u8 *p, *end; u32 bits; int nb, over; } br_t;   /* over = bytes read past the end */
typedef struct { u16 count[16], sym[288]; u16 fast[512]; } huff_t;     /* fast: len<<9 | sym for codes <= 9 bits */
static inline void need(br_t *b, int n) { while (b->nb < n) { if (b->p < b->end) b->bits |= (u32)*b->p++ << b->nb; else b->over++; b->nb += 8; } }
static inline u32 getbits(br_t *b, int n) { if (!n) return 0; need(b, n); u32 v = b->bits & ((1u << n) - 1); b->bits >>= n; b->nb -= n; return v; }
static int build(huff_t *h, const u8 *len, int n) {
    u16 off[16], next[16]; memset(h->count, 0, sizeof h->count); memset(h->fast, 0, sizeof h->fast);
    for (int i = 0; i < n; i++) h->count[len[i]]++;
    h->count[0] = 0; off[1] = 0; int left = 1, code = 0; next[0] = 0;
    for (int i = 1; i < 16; i++) { left = left * 2 - h->count[i]; if (left < 0) return -1; if (i < 15) off[i + 1] = off[i] + h->count[i]; code = (code + (i > 1 ? h->count[i - 1] : 0)) << 1; next[i] = (u16)code; }
    for (int i = 0; i < n; i++) if (len[i]) {
        h->sym[off[len[i]]++] = (u16)i;
        u32 c = next[len[i]]++;
        if (len[i] <= 9) { u32 r = 0; for (int k = 0; k < len[i]; k++) r |= (c >> k & 1) << (len[i] - 1 - k); for (; r < 512; r += 1u << len[i]) h->fast[r] = (u16)(len[i] << 9 | i); }
    }
    return 0;
}
static inline int decode(br_t *b, const huff_t *h) {
    need(b, 15);
    u16 f = h->fast[b->bits & 511];
    if (f) { b->bits >>= f >> 9; b->nb -= f >> 9; return f & 511; }
    int code = 0, first = 0, idx = 0;
    for (int l = 1; l <= 15; l++) {
        code |= b->bits >> (l - 1) & 1; int c = h->count[l];
        if (code - c < first) { b->bits >>= l; b->nb -= l; return h->sym[idx + code - first]; }
        idx += c; first = (first + c) << 1; code <<= 1;
    }
    return -1;
}
typedef struct { u8 *out; u32 pos, cap, max; bool grow; } sink_t;
static bool room(sink_t *s, u32 n) {
    if (s->pos + n <= s->cap) return true;
    if (!s->grow || s->pos + n > s->max) return false;
    u32 c = MIN(MAX(s->cap * 2, s->pos + n), s->max); u8 *p = krealloc(s->out, c);
    if (!p) return false;
    s->out = p; s->cap = c; return true;
}
static int inflate_to(const u8 *in, u32 in_len, sink_t *s, u32 *consumed) {
    static const u16 lb[] = { 3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258 }, db[] = { 1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577 };
    static const u8 le[] = { 0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0 }, de[] = { 0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13 };
    static const u8 ord[] = { 16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15 };
    br_t b = { in, in + in_len, 0, 0, 0 }; int rc = -1, last;
    huff_t *hl = kmalloc(sizeof *hl * 2), *hd = hl + 1; if (!hl) return -1;
    do {
        last = (int)getbits(&b, 1); u32 type = getbits(&b, 2);
        if (type == 0) {
            int drop = b.nb & 7; b.bits >>= drop; b.nb -= drop; u32 l = getbits(&b, 16), nl = getbits(&b, 16);
            if ((l ^ nl) != 0xFFFF || !room(s, l)) goto out;
            while (l && b.nb >= 8) { s->out[s->pos++] = (u8)getbits(&b, 8); l--; }
            if ((u32)(b.end - b.p) < l) goto out;
            memcpy(s->out + s->pos, b.p, l); s->pos += l; b.p += l;
        } else if (type < 3) {
            u8 len[320];
            if (type == 1) {
                int i = 0; for (; i < 144; i++) len[i] = 8; for (; i < 256; i++) len[i] = 9; for (; i < 280; i++) len[i] = 7; for (; i < 288; i++) len[i] = 8;
                build(hl, len, 288); memset(len, 5, 30); build(hd, len, 30);
            } else {
                int nl = (int)getbits(&b, 5) + 257, nd = (int)getbits(&b, 5) + 1, nc = (int)getbits(&b, 4) + 4, i;
                memset(len, 0, 19); for (i = 0; i < nc; i++) len[ord[i]] = (u8)getbits(&b, 3);
                if (nl > 286 || build(hl, len, 19)) goto out;
                for (i = 0; i < nl + nd;) {
                    int sy = decode(&b, hl), rep, v = 0; if (sy < 0) goto out;
                    if (sy < 16) { len[i++] = (u8)sy; continue; }
                    if (sy == 16) { if (!i) goto out; v = len[i - 1]; rep = 3 + (int)getbits(&b, 2); } else rep = sy == 17 ? 3 + (int)getbits(&b, 3) : 11 + (int)getbits(&b, 7);
                    if (i + rep > nl + nd) goto out;
                    while (rep--) len[i++] = (u8)v;
                }
                u8 dl[32]; memcpy(dl, len + nl, nd);
                if (build(hl, len, nl) || build(hd, dl, nd)) goto out;
            }
            for (;;) {
                int sy = decode(&b, hl); if (sy < 0 || b.over > 4) goto out;
                if (sy < 256) { if (s->pos >= s->cap && !room(s, 1)) goto out; s->out[s->pos++] = (u8)sy; continue; }
                if (sy == 256) break;
                sy -= 257; if (sy > 28) goto out;
                u32 l = lb[sy] + getbits(&b, le[sy]); int ds = decode(&b, hd); if (ds < 0 || ds > 29) goto out;
                u32 d = db[ds] + getbits(&b, de[ds]);
                if (d > s->pos || !room(s, l)) goto out;
                u8 *o = s->out + s->pos, *f = o - d; s->pos += l;
                while (l--) *o++ = *f++;
            }
        } else goto out;
        if (b.over > 4) goto out;
    } while (!last);
    rc = (int)s->pos;
    if (consumed) *consumed = b.over ? in_len : (u32)(b.p - in) - (u32)b.nb / 8;
out:
    kfree(hl);
    return rc;
}
int inflate_raw(const u8 *in, u32 in_len, u8 *out, u32 out_len, u32 *consumed) { sink_t s = { out, 0, out_len, out_len, false }; return inflate_to(in, in_len, &s, consumed); }
int inflate_grow(const u8 *in, u32 in_len, u8 **out, u32 max) {
    sink_t s = { kmalloc(MAX(in_len * 3, 4096u)), 0, MAX(in_len * 3, 4096u), max, true };
    if (!s.out) return -1;
    int n = inflate_to(in, in_len, &s, NULL);
    if (n < 0) { kfree(s.out); return n; }
    *out = s.out; return n;
}

/* ---- random numbers ---- */
static u32 rs[4] = { 0x9E3779B9, 0x243F6A88, 0xB7E15162, 0xDEADBEEF };
u32 rand32(void) {                                                    /* xoshiro128** */
    u32 r = rs[1] * 5; r = (r << 7 | r >> 25) * 9; u32 t = rs[1] << 9;
    rs[2] ^= rs[0]; rs[3] ^= rs[1]; rs[1] ^= rs[2]; rs[0] ^= rs[3]; rs[2] ^= t; rs[3] = rs[3] << 11 | rs[3] >> 21;
    return r;
}
static sha256_t pool; static bool pool_ok;
void rand_seed_mix(u32 v) {                                           /* called with event timings */
    u64 t = rdtsc(); if (!pool_ok) { sha256_init(&pool); pool_ok = true; }
    u32 f = irq_save(); sha256_update(&pool, &v, 4); sha256_update(&pool, &t, 8); rs[0] ^= v + (u32)t; irq_restore(f); rand32();
}
void rand_bytes(void *out, size_t n) {
    static u32 ctr; static int hw = -1; u8 *o = out;
    if (hw < 0) { u32 a, b, c, d; cpuid(1, &a, &b, &c, &d); hw = c >> 30 & 1; }
    while (n) {
        rand_seed_mix(++ctr);
        for (int i = 0; hw && i < 8; i++) { u32 v; u8 ok; __asm__ volatile("rdrand %0; setc %1" : "=r"(v), "=q"(ok) :: "cc"); if (ok) rand_seed_mix(v); }
        u32 f = irq_save(); sha256_t s = pool; irq_restore(f);
        u8 h[32]; sha256_final(&s, h); size_t k = MIN(n, 32u); memcpy(o, h, k); o += k; n -= k;
    }
}

/* ---- deflate: LZ77 with fixed Huffman codes; small and quick rather than tight ---- */
typedef struct { u8 *o; u32 n, cap, bits; int nb; } bw_t;
static void bw_put(bw_t *w, u32 v, int n) { w->bits |= v << w->nb; w->nb += n; while (w->nb >= 8) { if (w->n == w->cap) { u32 c = w->cap * 2 + 64; u8 *p = krealloc(w->o, c); if (!p) { w->nb -= 8; w->bits >>= 8; continue; } w->o = p; w->cap = c; } w->o[w->n++] = (u8)w->bits; w->bits >>= 8; w->nb -= 8; } }
static void bw_code(bw_t *w, u32 c, int n) { u32 r = 0; for (int i = 0; i < n; i++) r |= (c >> i & 1) << (n - 1 - i); bw_put(w, r, n); }
static void bw_sym(bw_t *w, int s) { if (s < 144) bw_code(w, 0x30 + s, 8); else if (s < 256) bw_code(w, 0x190 + s - 144, 9); else if (s < 280) bw_code(w, s - 256, 7); else bw_code(w, 0xC0 + s - 280, 8); }
int deflate_raw(const u8 *d, u32 n, u8 **out) {                                           /* returns the length; caller frees */
    static const u16 LB[] = { 3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258 }, DB[] = { 1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577 }; static const u8 LX[] = { 0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0 }, DX[] = { 0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13 };
    bw_t w = {0}; u32 *hd = kmalloc(4 * 32768), *pv = kmalloc(4 * 32768); if (!hd || !pv) { kfree(hd); kfree(pv); return -1; } memset(hd, 255, 4 * 32768); bw_put(&w, 3, 3);
    for (u32 i = 0; i < n;) {
        u32 best = 0, dist = 0, lim = MIN(n - i, 258u); if (lim >= 3) { u32 h = (d[i] * 0x9E5Fu ^ d[i + 1] * 0x3D4Du ^ d[i + 2] * 0x1F35u) & 32767, p = hd[h]; for (int k = 0; k < 24 && p != 0xFFFFFFFFu && i - p <= 32000; k++, p = pv[p & 32767]) { u32 l = 0; while (l < lim && d[p + l] == d[i + l]) l++; if (l > best) { best = l; dist = i - p; if (l == lim) break; } if (pv[p & 32767] >= p) break; } }
        u32 step = 1; if (best >= 3) { int c = 28; while (LB[c] > best) c--; bw_sym(&w, 257 + c); bw_put(&w, best - LB[c], LX[c]); c = 29; while (DB[c] > dist) c--; bw_code(&w, (u32)c, 5); bw_put(&w, dist - DB[c], DX[c]); step = best; } else bw_sym(&w, d[i]);
        for (u32 k = 0; k < step; k++, i++) if (i + 2 < n) { u32 h = (d[i] * 0x9E5Fu ^ d[i + 1] * 0x3D4Du ^ d[i + 2] * 0x1F35u) & 32767; pv[i & 32767] = hd[h]; hd[h] = i; }
    }
    bw_sym(&w, 256); if (w.nb) bw_put(&w, 0, 8 - w.nb); kfree(hd); kfree(pv); *out = w.o; return (int)w.n;
}
void sha1(const void *data, size_t n, u8 out[20]) {
    u32 h[5] = { 0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0 }, w[80]; const u8 *p = data; u64 bits = (u64)n * 8; u8 b[64]; bool one = false, end = false;
    while (!end) {
        size_t k = MIN(n, 64u); memset(b, 0, 64); memcpy(b, p, k); p += k; n -= k; if (k < 64) { if (!one) { b[k] = 0x80; one = true; } if (k < 56) { for (int i = 0; i < 8; i++) b[56 + i] = (u8)(bits >> (56 - 8 * i)); end = true; } }
        for (int i = 0; i < 16; i++) w[i] = (u32)b[i * 4] << 24 | (u32)b[i * 4 + 1] << 16 | (u32)b[i * 4 + 2] << 8 | b[i * 4 + 3]; for (int i = 16; i < 80; i++) { u32 v = w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16]; w[i] = v << 1 | v >> 31; }
        u32 a = h[0], c = h[1], d = h[2], e = h[3], f = h[4]; for (int i = 0; i < 80; i++) { u32 g = i < 20 ? ((c & d) | (~c & e)) + 0x5A827999 : i < 40 ? (c ^ d ^ e) + 0x6ED9EBA1 : i < 60 ? ((c & d) | (c & e) | (d & e)) + 0x8F1BBCDC : (c ^ d ^ e) + 0xCA62C1D6, t = (a << 5 | a >> 27) + g + f + w[i]; f = e; e = d; d = c << 30 | c >> 2; c = a; a = t; } h[0] += a; h[1] += c; h[2] += d; h[3] += e; h[4] += f; }
    for (int i = 0; i < 20; i++) out[i] = (u8)(h[i / 4] >> (24 - 8 * (i % 4)));
}
