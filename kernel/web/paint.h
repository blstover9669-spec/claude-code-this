/* Shared by paint.c (pages) and svg.c (drawings): matrices x' = m0 x + m1 y + m2, y' = m3 x + m4 y + m5, and gradients. */
#pragma once
#include "web.h"
static inline void m_mul(float *o, const float *a, const float *b) { float t[6] = { a[0] * b[0] + a[1] * b[3], a[0] * b[1] + a[1] * b[4], a[0] * b[2] + a[1] * b[5] + a[2], a[3] * b[0] + a[4] * b[3], a[3] * b[1] + a[4] * b[4], a[3] * b[2] + a[4] * b[5] + a[5] }; memcpy(o, t, sizeof t); }
static inline bool m_inv(float *o, const float *m) { float d = m[0] * m[4] - m[1] * m[3]; if (fabsf(d) < 1e-7f) return false; float t[6] = { m[4] / d, -m[1] / d, (m[1] * m[5] - m[4] * m[2]) / d, -m[3] / d, m[0] / d, (m[3] * m[2] - m[0] * m[5]) / d }; memcpy(o, t, sizeof t); return true; }
static inline void m_move(float *m, float x, float y) { m[2] += m[0] * x + m[1] * y; m[5] += m[3] * x + m[4] * y; }
static inline void bounds(const float *m, float x, float y, float w, float h, float o[4]) { float px[4] = { x, x + w, x, x + w }, py[4] = { y, y, y + h, y + h }; o[0] = o[1] = 1e9f; o[2] = o[3] = -1e9f; for (int i = 0; i < 4; i++) { float a = m[0] * px[i] + m[1] * py[i] + m[2], b = m[3] * px[i] + m[4] * py[i] + m[5]; o[0] = MIN(o[0], a); o[1] = MIN(o[1], b); o[2] = MAX(o[2], a); o[3] = MAX(o[3], b); } }
typedef struct { paint_t p; float at[90]; u32 col[90]; } grd_t;
bool web_gradient(const bg_t *b, float x, float y, float w, float h, grd_t *o);           /* the paint for an area */
void path_dash(const path_t *in, path_t *o, const float *d, int nd, float at);
void svg_draw(gc_t *g, dom_t *d, const float m[6], float w, float h);                      /* an <svg> into the box 0 0 w h (screen pixels before m) */
dom_t *svg_under(dom_t *d, float x, float y);                                             /* the shape at this place of the box of an <svg>, in CSS pixels; NULL: only background */
