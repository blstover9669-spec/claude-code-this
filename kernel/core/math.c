/* Freestanding math on the x87 FPU (80-bit intermediates) and SSE2. */
#include "k.h"
typedef long double ld;

double sqrt(double x) { __asm__("sqrtsd %0,%0" : "+x"(x)); return x; }
double fabs(double x) { return __builtin_fabs(x); }
double fmod(double x, double y) {
    ld a = x, b = y; u16 sw;
    if (y == 0 || x != x || y != y || fabs(x) == __builtin_inf()) return __builtin_nan("");
    if (fabs(y) == __builtin_inf()) return x;
    do { __asm__ volatile("fprem; fnstsw %1" : "+t"(a), "=a"(sw) : "u"(b) : "cc"); } while (sw & 0x400);
    return (double)a;
}
static ld reduce(double x) { return fabs(x) > 1e15 ? (ld)fmod(x, 2 * M_PI) : (ld)x; }
double sin(double x) { ld r = reduce(x); __asm__("fsin" : "+t"(r)); return (double)r; }
double cos(double x) { ld r = reduce(x); __asm__("fcos" : "+t"(r)); return (double)r; }
double tan(double x) { ld r = reduce(x), one; __asm__("fptan" : "=t"(one), "=u"(r) : "0"(r)); return (double)r; }
static ld atan2l_(ld y, ld x) { ld r; __asm__("fpatan" : "=t"(r) : "0"(x), "u"(y) : "st(1)"); return r; }
double atan2(double y, double x) { return (double)atan2l_(y, x); }
double atan(double x) { return (double)atan2l_(x, 1); }
static ld sqrtl_(ld x) { __asm__("fsqrt" : "+t"(x)); return x; }
double asin(double x) { return fabs(x) > 1 ? __builtin_nan("") : (double)atan2l_(x, sqrtl_((1 - (ld)x) * (1 + (ld)x))); }
double acos(double x) { return fabs(x) > 1 ? __builtin_nan("") : (double)atan2l_(sqrtl_((1 - (ld)x) * (1 + (ld)x)), x); }
static ld log2l_(ld x) { ld r; __asm__("fyl2x" : "=t"(r) : "0"(x), "u"((ld)1) : "st(1)"); return r; }
static ld exp2l_(ld x) {                                       /* 2^x */
    if (x > 16000) return __builtin_infl();
    if (x < -16000) return 0;
    ld i = x, f; __asm__("frndint" : "+t"(i)); f = x - i;
    __asm__("f2xm1" : "+t"(f)); f += 1;
    __asm__("fscale" : "+t"(f) : "u"(i));
    return f;
}
#define LN2L  0.693147180559945309417232121458176568L
#define L2EL  1.44269504088896340735992468100189214L
double log(double x) { return x < 0 || x != x ? __builtin_nan("") : x == 0 ? -__builtin_inf() : (double)(log2l_(x) * LN2L); }
double log10(double x) { return x < 0 || x != x ? __builtin_nan("") : x == 0 ? -__builtin_inf() : (double)(log2l_(x) * 0.301029995663981195213738894724493027L); }
double exp(double x) { return x != x ? x : (double)exp2l_((ld)x * L2EL); }
double pow(double x, double y) {
    if (y == 0 || x == 1) return 1;
    if (x != x || y != y) return __builtin_nan("");
    bool yint = fabs(y) >= 9007199254740992.0 || y == floor(y);
    if (yint && fabs(y) <= 1024) {                             /* exact for exact cases */
        int n = (int)fabs(y); ld r = 1, b = x;
        for (; n; n >>= 1) { if (n & 1) r *= b; b *= b; }
        return (double)(y < 0 ? 1 / r : r);
    }
    bool odd = yint && fabs(y) < 9007199254740992.0 && fmod(y, 2) != 0;
    if (x == 0) return y < 0 ? (odd && __builtin_signbit(x) ? -__builtin_inf() : __builtin_inf()) : (odd ? x : 0);
    if (fabs(y) == __builtin_inf()) { double a = fabs(x); return a == 1 ? 1 : (a > 1) == (y > 0) ? __builtin_inf() : 0; }
    if (x < 0 && !yint) return __builtin_nan("");
    if (fabs(x) == __builtin_inf()) { double r = y > 0 ? __builtin_inf() : 0; return x < 0 && odd ? -r : r; }
    double r = (double)exp2l_((ld)y * log2l_(fabs(x)));
    return x < 0 && odd ? -r : r;
}
double trunc(double x) {
    if (!(fabs(x) < 4503599627370496.0) || x == 0) return x;
    double t = fabs(x) < 2147483000.0 ? (double)(i32)x : (double)(i64)x;
    return t == 0 ? __builtin_copysign(0.0, x) : t;
}
double floor(double x) { double t = trunc(x); return t > x ? t - 1 : t; }
double ceil(double x) { double t = trunc(x); return t < x ? t + 1 : t; }
double round(double x) { double t = trunc(x), d = fabs(x - t); return d >= 0.5 ? t + __builtin_copysign(1.0, x) : t; }
double rint(double x) {
    double t = trunc(x), d = fabs(x - t);
    if (d < 0.5) return t;
    if (d > 0.5) return t + __builtin_copysign(1.0, x);
    return fmod(t, 2) == 0 ? t : t + __builtin_copysign(1.0, x);
}
double cbrt(double x) { return x == 0 ? x : __builtin_copysign((double)exp2l_(log2l_(fabs(x)) / 3), x); }
double hypot(double a, double b) { return (double)sqrtl_((ld)a * a + (ld)b * b); }
double sinh(double x) { return (exp(x) - exp(-x)) / 2; }
double cosh(double x) { return (exp(x) + exp(-x)) / 2; }
double tanh(double x) { if (fabs(x) > 20) return x > 0 ? 1 : -1; double a = exp(2 * x); return (a - 1) / (a + 1); }
float floorf(float x) { if (!(fabsf(x) < 8388608.0f)) return x; float t = (float)(i32)x; return t > x ? t - 1 : t; }
float ceilf(float x) { if (!(fabsf(x) < 8388608.0f)) return x; float t = (float)(i32)x; return t < x ? t + 1 : t; }
float roundf(float x) { return (float)round(x); }
float sinf(float x) { return (float)sin(x); }
float cosf(float x) { return (float)cos(x); }
float atan2f(float y, float x) { return (float)atan2(y, x); }
float fmodf(float x, float y) { return (float)fmod(x, y); }
float powf(float x, float y) { return (float)pow(x, y); }
/* the rest of C's list, used by the JavaScript engine */
double log2(double x) { return x < 0 || x != x ? __builtin_nan("") : x == 0 ? -__builtin_inf() : x == __builtin_inf() ? x : (double)log2l_(x); }
static ld log1pl_(ld x) { ld r; if (x > -0.29L && x < 0.29L) { __asm__("fyl2xp1" : "=t"(r) : "0"(x), "u"((ld)1) : "st(1)"); return r * LN2L; } return log2l_(1 + x) * LN2L; }
double log1p(double x) { return x < -1 || x != x ? __builtin_nan("") : x == -1 ? -__builtin_inf() : x == 0 || x == __builtin_inf() ? x : (double)log1pl_(x); }
double expm1(double x) { if (x != x || x == 0) return x; ld v = (ld)x * L2EL; if (v > -1 && v < 1) { __asm__("f2xm1" : "+t"(v)); return (double)v; } return (double)(exp2l_(v) - 1); }
double asinh(double x) { ld a = fabs(x), r; if (x != x || x == 0 || a == __builtin_inf()) return x; r = a > 1e9L ? (log2l_(a) + 1) * LN2L : log1pl_(a + a * a / (1 + sqrtl_(1 + a * a))); return x < 0 ? (double)-r : (double)r; }
double acosh(double x) { if (!(x >= 1)) return __builtin_nan(""); if (x == __builtin_inf()) return x; if (x > 1e9) return (double)((log2l_(x) + 1) * LN2L); ld t = (ld)x - 1; return (double)log1pl_(t + sqrtl_(2 * t + t * t)); }
double atanh(double x) { double a = fabs(x); if (!(a <= 1)) return __builtin_nan(""); if (a == 1) return x < 0 ? -__builtin_inf() : __builtin_inf(); if (x == 0) return x; ld r = log1pl_(2 * (ld)a / (1 - (ld)a)) / 2; return x < 0 ? (double)-r : (double)r; }
double modf(double x, double *i) { double t = trunc(x); *i = t; return fabs(x) == __builtin_inf() ? __builtin_copysign(0.0, x) : __builtin_copysign(x - t, x); }
