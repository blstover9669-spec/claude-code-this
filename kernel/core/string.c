/* Strings, UTF-8, number formatting and printf. */
#include "k.h"

void *memcpy(void *d, const void *s, size_t n) {
    void *r = d;
    if (n >= 256 && (((u32)d ^ (u32)s) & 15) == 0) {          /* aligned bulk copy (frame buffers) */
        size_t head = (16 - ((u32)d & 15)) & 15;
        n -= head;
        __asm__ volatile("rep movsb" : "+D"(d), "+S"(s), "+c"(head) :: "memory");
        size_t blocks = n / 64;
        n &= 63;
        __asm__ volatile(
            "1: movdqa (%1),%%xmm0; movdqa 16(%1),%%xmm1; movdqa 32(%1),%%xmm2; movdqa 48(%1),%%xmm3\n"
            "movdqa %%xmm0,(%0); movdqa %%xmm1,16(%0); movdqa %%xmm2,32(%0); movdqa %%xmm3,48(%0)\n"
            "add $64,%0; add $64,%1; dec %2; jnz 1b"
            : "+r"(d), "+r"(s), "+r"(blocks) :: "memory", "xmm0", "xmm1", "xmm2", "xmm3", "cc");
    }
    size_t dw = n >> 2; n &= 3;
    __asm__ volatile("rep movsl; mov %3,%%ecx; rep movsb" : "+D"(d), "+S"(s), "+c"(dw) : "r"(n) : "memory");
    return r;
}
void *memmove(void *d, const void *s, size_t n) {
    if ((u32)d - (u32)s >= n) return memcpy(d, s, n);
    u8 *dd = (u8 *)d + n; const u8 *ss = (const u8 *)s + n;
    while (n && ((u32)dd & 3)) { *--dd = *--ss; n--; }
    while (n >= 4) { dd -= 4; ss -= 4; *(u32 *)dd = *(const u32 *)ss; n -= 4; }
    while (n--) *--dd = *--ss;
    return d;
}
void *memset(void *d, int c, size_t n) {
    void *r = d; u32 v = (u8)c * 0x01010101u; size_t dw = n >> 2; n &= 3;
    __asm__ volatile("rep stosl; mov %3,%%ecx; rep stosb" : "+D"(d), "+c"(dw) : "a"(v), "r"(n) : "memory");
    return r;
}
void memset32(u32 *d, u32 v, size_t n) { __asm__ volatile("rep stosl" : "+D"(d), "+c"(n) : "a"(v) : "memory"); }
int memcmp(const void *a, const void *b, size_t n) {
    const u8 *x = a, *y = b;
    for (; n; n--, x++, y++) if (*x != *y) return *x - *y;
    return 0;
}
size_t strlen(const char *s) { const char *p = s; while (*p) p++; return p - s; }
int strcmp(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return (u8)*a - (u8)*b; }
int strncmp(const char *a, const char *b, size_t n) {
    for (; n; n--, a++, b++) { if (*a != *b) return (u8)*a - (u8)*b; if (!*a) return 0; }
    return 0;
}
static int lower(int c) { return c >= 'A' && c <= 'Z' ? c + 32 : c; }
int stricmp(const char *a, const char *b) { while (*a && lower(*a) == lower(*b)) a++, b++; return lower((u8)*a) - lower((u8)*b); }
int strnicmp(const char *a, const char *b, size_t n) {
    for (; n; n--, a++, b++) { if (lower(*a) != lower(*b)) return lower((u8)*a) - lower((u8)*b); if (!*a) return 0; }
    return 0;
}
char *strchr(const char *s, int c) { for (;; s++) { if (*s == (char)c) return (char *)s; if (!*s) return NULL; } }
char *strrchr(const char *s, int c) { const char *r = NULL; for (;; s++) { if (*s == (char)c) r = s; if (!*s) return (char *)r; } }
char *strstr(const char *h, const char *n) {
    size_t l = strlen(n);
    for (; *h; h++) if (*h == *n && !strncmp(h, n, l)) return (char *)h;
    return l ? NULL : (char *)h;
}
size_t strcspn(const char *s, const char *set) { size_t n = 0; while (s[n] && !strchr(set, s[n])) n++; return n; }
static void swap_n(u8 *a, u8 *b, size_t n) { while (n--) { u8 t = *a; *a++ = *b; *b++ = t; } }
void qsort(void *base, size_t n, size_t sz, int (*cmp)(const void *, const void *)) {
    u8 *b = base; if (n < 2) return;
    for (size_t start = n / 2, end = n; end > 1;) {
        if (start) start--; else { end--; swap_n(b, b + end * sz, sz); if (end < 2) return; }
        for (size_t i = start, k; (k = 2 * i + 1) < end; i = k) { if (k + 1 < end && cmp(b + k * sz, b + (k + 1) * sz) < 0) k++; if (cmp(b + i * sz, b + k * sz) >= 0) break; swap_n(b + i * sz, b + k * sz, sz); }
    }
}
char *stristr(const char *h, const char *n) {
    size_t l = strlen(n);
    for (; *h; h++) if (!strnicmp(h, n, l)) return (char *)h;
    return l ? NULL : (char *)h;
}
size_t strlcpy(char *d, const char *s, size_t n) {
    size_t l = strlen(s);
    if (n) { size_t c = MIN(l, n - 1); memcpy(d, s, c); d[c] = 0; }
    return l;
}
size_t strlcat(char *d, const char *s, size_t n) { size_t l = strlen(d); return l >= n ? l : l + strlcpy(d + l, s, n - l); }
bool str_ends(const char *s, const char *suffix) {
    size_t a = strlen(s), b = strlen(suffix);
    return a >= b && !stricmp(s + a - b, suffix);
}
bool str_starts(const char *s, const char *p) { return !strncmp(s, p, strlen(p)); }
int atoi(const char *s) {
    while (*s == ' ') s++;
    int neg = *s == '-', v = 0;
    if (*s == '-' || *s == '+') s++;
    while (*s >= '0' && *s <= '9') v = v * 10 + *s++ - '0';
    return neg ? -v : v;
}

/* ---- UTF-8 ---- */
int utf8_next(const char **ps, const char *end) {
    const u8 *s = (const u8 *)*ps, *e = (const u8 *)end;
    if (s >= e) return 0;
    u32 c = *s++; int n = 0;
    if (c >= 0xF0 && c < 0xF8) { c &= 7; n = 3; } else if (c >= 0xE0) { c &= 15; n = 2; }
    else if (c >= 0xC0) { c &= 31; n = 1; } else if (c >= 0x80) { *ps = (const char *)s; return 0xFFFD; }
    while (n-- > 0) {
        if (s >= e || (*s & 0xC0) != 0x80) { *ps = (const char *)s; return 0xFFFD; }
        c = c << 6 | (*s++ & 63);
    }
    *ps = (const char *)s;
    return (int)c;
}
int utf8_put(char *b, u32 c) {
    if (c < 0x80) { b[0] = (char)c; return 1; }
    if (c < 0x800) { b[0] = (char)(0xC0 | c >> 6); b[1] = (char)(0x80 | (c & 63)); return 2; }
    if (c < 0x10000) { b[0] = (char)(0xE0 | c >> 12); b[1] = (char)(0x80 | (c >> 6 & 63)); b[2] = (char)(0x80 | (c & 63)); return 3; }
    b[0] = (char)(0xF0 | c >> 18); b[1] = (char)(0x80 | (c >> 12 & 63)); b[2] = (char)(0x80 | (c >> 6 & 63)); b[3] = (char)(0x80 | (c & 63));
    return 4;
}
int utf8_prev(const char *s, int pos) {
    if (pos <= 0) return 0;
    do pos--; while (pos > 0 && ((u8)s[pos] & 0xC0) == 0x80);
    return pos;
}

/* ---- floating point text ---- */
static long double pow10l_(int e) {
    static const long double t[] = { 1e1L, 1e2L, 1e4L, 1e8L, 1e16L, 1e32L, 1e64L, 1e128L, 1e256L };
    long double r = 1; int n = e < 0 ? -e : e;
    for (int i = 0; n && i < 9; i++, n >>= 1) if (n & 1) r *= t[i];
    return e < 0 ? 1 / r : r;
}
double strtod(const char *s, char **end) {
    const char *p = s, *start = s;
    while (*p == ' ' || *p == '\t' || *p == '\n') p++;
    bool neg = false; if (*p == '-' || *p == '+') neg = *p++ == '-';
    u64 m = 0; int e = 0, nd = 0; bool any = false;
    for (; *p >= '0' && *p <= '9'; p++, any = true) { if (nd < 19) { m = m * 10 + (*p - '0'); if (m) nd++; } else e++; }
    if (*p == '.') { p++; for (; *p >= '0' && *p <= '9'; p++, any = true) if (nd < 19) { m = m * 10 + (*p - '0'); e--; if (m) nd++; } }
    if (!any) { if (end) *end = (char *)start; return 0; }
    if (*p == 'e' || *p == 'E') {
        const char *q = p + 1; int es = 1, ev = 0;
        if (*q == '-' || *q == '+') es = *q++ == '-' ? -1 : 1;
        if (*q >= '0' && *q <= '9') { while (*q >= '0' && *q <= '9') { if (ev < 10000) ev = ev * 10 + *q - '0'; q++; } e += es * ev; p = q; }
    }
    if (end) *end = (char *)p;
    long double v = m;
    if (m) {
        if (e > 330) v = __builtin_infl(); else if (e < -360) v = 0;
        else if (e < -300) { v = v * pow10l_(-300); v = v * pow10l_(e + 300); }
        else if (e < 0) v = v / pow10l_(-e); else v = v * pow10l_(e);
    }
    double r = (double)v;
    return neg ? -r : r;
}
/* n significant digits of v (v > 0); v = 0.DDDD * 10^exp */
static void digits_n(double v, int n, char *out, int *exp) {
    union { double d; u64 u; } u = { v };
    int e2 = (int)(u.u >> 52 & 0x7FF) - 1023, e = (int)((double)e2 * 0.30102999566398) ;
    long double x = v;
    if (e2 == -1023) { x *= 1e40L; e = -40; while (x >= 10) { x /= 10; e++; } while (x < 1) { x *= 10; e--; } }
    else { x = e >= 0 ? x / pow10l_(e) : x * pow10l_(-e); while (x >= 10) { x /= 10; e++; } while (x < 1) { x *= 10; e--; } }
    u64 lim = 1; for (int i = 1; i < n; i++) lim *= 10;
    u64 iv = (u64)(x * lim + 0.5L);
    if (iv >= lim * 10) { iv /= 10; e++; }
    for (int i = n - 1; i >= 0; i--) { out[i] = (char)('0' + iv % 10); iv /= 10; }
    out[n] = 0; *exp = e + 1;
}
int dbl_digits(double v, char *out, int *exp, bool is_float) {
    char t[32];
    int max = is_float ? 9 : 17;
    for (int n = 1; n <= max; n++) {
        digits_n(v, n, out, exp);
        snprintf(t, sizeof t, "0.%se%d", out, *exp);
        double b = strtod(t, NULL);
        if (is_float ? (float)b == (float)v : b == v) break;
    }
    int n = strlen(out);
    while (n > 1 && out[n - 1] == '0') out[--n] = 0;
    return n;
}
int fmt_double(char *b, size_t cap, double v) {
    if (v != v) return snprintf(b, cap, "nan");
    if (v == __builtin_inf()) return snprintf(b, cap, "inf");
    if (v == -__builtin_inf()) return snprintf(b, cap, "-inf");
    if (v == 0) return snprintf(b, cap, "0");
    const char *neg = ""; if (v < 0) { neg = "-"; v = -v; }
    if (v < 1e15 && v == (double)(i64)v) return snprintf(b, cap, "%s%lld", neg, (i64)v);
    char d[32]; int e, n = dbl_digits(v, d, &e, false);
    if (e > 21 || e < -6) return snprintf(b, cap, n > 1 ? "%s%c.%se%d" : "%s%c%se%d", neg, d[0], d + 1, e - 1);
    str_t s = {0}; str_puts(&s, neg);
    if (e <= 0) { str_puts(&s, "0."); for (int i = 0; i < -e; i++) str_putc(&s, '0'); str_puts(&s, d); }
    else for (int i = 0; i < MAX(n, e); i++) { if (i == e) str_putc(&s, '.'); str_putc(&s, i < n ? d[i] : '0'); }
    int r = (int)strlcpy(b, s.s, cap); str_free(&s);
    return r;
}
int fmt_fixed(char *b, size_t cap, double v, int dec) {
    if (v != v) return snprintf(b, cap, "NaN");
    bool neg = v < 0 || (v == 0 && __builtin_signbit(v)); if (neg) v = -v;
    if (v > 1e300) return snprintf(b, cap, neg ? "-Infinity" : "Infinity");
    dec = CLAMP(dec, 0, 17);
    char t[360]; int n = 0;
    if (v < 1e18) {
        long double x = v; u64 ip = (u64)x; long double fr = x - ip, p = pow10l_(dec);
        u64 f = (u64)(fr * p + 0.5L);
        if (f >= (u64)(p + 0.5L)) { f = 0; ip++; }
        char fs[24]; for (int i = dec - 1; i >= 0; i--) { fs[i] = (char)('0' + f % 10); f /= 10; } fs[dec] = 0;
        n = snprintf(t, sizeof t, dec ? "%llu.%s" : "%llu%s", ip, fs);
    } else {
        char d[32]; int e; digits_n(v, 17, d, &e);
        for (int i = 0; i < e && n < 320; i++) t[n++] = i < 17 ? d[i] : '0';
        if (dec) { t[n++] = '.'; for (int i = 0; i < dec; i++) t[n++] = '0'; }
        t[n] = 0;
    }
    if (neg) { bool nz = false; for (int i = 0; i < n; i++) if (t[i] >= '1' && t[i] <= '9') nz = true; neg = nz; }
    return snprintf(b, cap, "%s%s", neg ? "-" : "", t);
}

/* ---- printf ---- */
int vsnprintf(char *b, size_t cap, const char *f, va_list ap) {
    size_t n = 0;
#define PUT(c) do { if (n + 1 < cap) b[n] = (c); n++; } while (0)
    for (; *f; f++) {
        if (*f != '%') { PUT(*f); continue; }
        f++;
        bool left = false, zero = false, plus = false; int width = 0, prec = -1, lng = 0;
        for (;; f++) { if (*f == '-') left = true; else if (*f == '0') zero = true; else if (*f == '+') plus = true; else break; }
        if (*f == '*') { width = va_arg(ap, int); if (width < 0) { left = true; width = -width; } f++; }
        else while (*f >= '0' && *f <= '9') width = width * 10 + *f++ - '0';
        if (*f == '.') { f++; prec = 0; if (*f == '*') { prec = va_arg(ap, int); f++; } else while (*f >= '0' && *f <= '9') prec = prec * 10 + *f++ - '0'; }
        while (*f == 'l' || *f == 'z' || *f == 'h') { if (*f == 'l') lng++; f++; }
        char t[400]; const char *s = t; int len = 0; char sign = 0;
        switch (*f) {
        case 'c': t[0] = (char)va_arg(ap, int); len = 1; break;
        case 's': s = va_arg(ap, const char *); if (!s) s = "(null)"; while (s[len] && (prec < 0 || len < prec)) len++; break;
        case 'd': case 'i': case 'u': case 'x': case 'X': case 'p': {
            u64 v; int base = 10; const char *dg = *f == 'X' ? "0123456789ABCDEF" : "0123456789abcdef";
            if (*f == 'd' || *f == 'i') { i64 sv = lng >= 2 ? va_arg(ap, i64) : va_arg(ap, i32); if (sv < 0) { sign = '-'; v = 0 - (u64)sv; } else { v = sv; if (plus) sign = '+'; } }
            else if (*f == 'p') { v = va_arg(ap, u32); base = 16; width = 8; zero = true; }
            else { v = lng >= 2 ? va_arg(ap, u64) : va_arg(ap, u32); if (*f != 'u') base = 16; }
            char *e = t + sizeof t; char *p = e;
            if (v >> 32) while (v) { *--p = dg[v % base]; v /= base; }
            else { u32 w = (u32)v; if (!w && prec != 0) *--p = '0'; while (w) { *--p = dg[w % base]; w /= base; } }
            while (e - p < prec) *--p = '0';
            s = p; len = e - p; if (prec >= 0) zero = false;
            break; }
        case 'f': len = fmt_fixed(t, sizeof t, va_arg(ap, double), prec < 0 ? 6 : prec); len = MIN(len, (int)sizeof t - 1); break;
        case 'g': len = fmt_double(t, sizeof t, va_arg(ap, double)); len = MIN(len, (int)sizeof t - 1); break;
        case '%': t[0] = '%'; len = 1; break;
        default: t[0] = '%'; t[1] = *f; len = 2; if (!*f) f--; break;
        }
        int pad = width - len - (sign ? 1 : 0);
        if (!left && !zero) for (; pad > 0; pad--) PUT(' ');
        if (sign) PUT(sign);
        if (!left && zero) for (; pad > 0; pad--) PUT('0');
        for (int i = 0; i < len; i++) PUT(s[i]);
        for (; pad > 0; pad--) PUT(' ');
    }
#undef PUT
    if (cap) b[MIN(n, cap - 1)] = 0;
    return (int)n;
}
int snprintf(char *b, size_t n, const char *f, ...) { va_list ap; va_start(ap, f); int r = vsnprintf(b, n, f, ap); va_end(ap); return r; }

/* ---- growable strings ---- */
void str_putn(str_t *b, const char *s, int n) {
    if (b->len + n + 1 > b->cap) {
        int c = MAX(b->cap * 2, b->len + n + 32); char *p = krealloc(b->s, c);
        if (!p) return;
        b->s = p; b->cap = c;
    }
    memcpy(b->s + b->len, s, n); b->len += n; b->s[b->len] = 0;
}
void str_puts(str_t *b, const char *s) { str_putn(b, s, strlen(s)); }
void str_putc(str_t *b, char c) { str_putn(b, &c, 1); }
void str_printf(str_t *b, const char *f, ...) {
    char t[512]; va_list ap; va_start(ap, f); int n = vsnprintf(t, sizeof t, f, ap); va_end(ap);
    if (n < (int)sizeof t) { str_putn(b, t, n); return; }
    char *big = kmalloc(n + 1); if (!big) return;
    va_start(ap, f); vsnprintf(big, n + 1, f, ap); va_end(ap);
    str_putn(b, big, n); kfree(big);
}
void str_free(str_t *b) { kfree(b->s); b->s = NULL; b->len = b->cap = 0; }
