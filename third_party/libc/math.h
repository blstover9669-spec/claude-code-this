#pragma once
double sin(double), cos(double), tan(double), asin(double), acos(double), atan(double), atan2(double, double), exp(double), log(double), log10(double), pow(double, double), floor(double), ceil(double), fabs(double), sqrt(double), fmod(double, double), trunc(double), round(double), rint(double), cbrt(double), hypot(double, double), sinh(double), cosh(double), tanh(double), asinh(double), acosh(double), atanh(double), expm1(double), log1p(double), log2(double), modf(double, double *);
#define NAN __builtin_nanf("")
#define INFINITY __builtin_inff()
#define HUGE_VAL __builtin_huge_val()
#define isnan(x) __builtin_isnan(x)
#define isinf(x) __builtin_isinf(x)
#define isfinite(x) __builtin_isfinite(x)
#define signbit(x) __builtin_signbit(x)
#define copysign __builtin_copysign
#define M_PI 3.14159265358979323846
static inline double fmin(double a, double b) { return a != a ? b : b != b ? a : a < b ? a : b; } static inline double fmax(double a, double b) { return a != a ? b : b != b ? a : a > b ? a : b; } static inline long lrint(double v) { return (long)rint(v); }
static inline double ldexp(double v, int e) { union { double d; unsigned long long u; } k; if (e < -1022 || e > 1023) { k.u = (unsigned long long)(e < 0 ? 1 : 2046) << 52; v *= k.d; e -= e < 0 ? -1022 : 1023; if (e < -1022 || e > 1023) return e < 0 ? 0 : v; } k.u = (unsigned long long)(e + 1023) << 52; return v * k.d; }
#define scalbn ldexp
