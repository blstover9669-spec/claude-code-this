#pragma once
double sin(double), cos(double), exp(double), log(double), pow(double, double), floor(double), fabs(double), sqrt(double);
static inline double ldexp(double v, int e) { union { double d; unsigned long long u; } k; if (e < -1022 || e > 1023) { k.u = (unsigned long long)(e < 0 ? 1 : 2046) << 52; v *= k.d; e -= e < 0 ? -1022 : 1023; if (e < -1022 || e > 1023) return e < 0 ? 0 : v; } k.u = (unsigned long long)(e + 1023) << 52; return v * k.d; }
