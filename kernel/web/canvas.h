/* Drawing functions behind <canvas>, called by js.c. */
#pragma once
#include "page.h"
enum { CVMAX = 64 };
typedef struct { float m[6]; int x0, y0, x1, y1; u8 *mask; bool own; } cstate_t;                       /* matrix and clip of one save level */
typedef struct { int kind; u32 color; paint_t p; void *free; wimg_t *img; bool rx, ry; } ink_t;      /* 0 colour, 1 gradient, 2 picture */
struct canvas {
    struct canvas *next; dom_t *d; bitmap_t *bm; bool dirty; cstate_t s[CVMAX]; int n; path_t path, kept; float cx, cy, sx, sy; ink_t ink[2];                        /* ink: fill, stroke */
    float width, miter, alpha, size, dash[16], dash_at, sh_x, sh_y, sh_blur; int ndash, cap, join, op; bool bold, mono, ital, smooth; u32 sh_col;
};
void cv_save(canvas_t *c); void cv_restore(canvas_t *c); void cv_matrix(canvas_t *c, bool set, const float *v);
void cv_path(canvas_t *c, int op, const float *v);                        /* 0 move 1 line 2 close 3 cubic 4 quadratic 5 ellipse 6 arcTo 7 rect 8 round rect */
void cv_svg(canvas_t *c, const char *d); void cv_push(canvas_t *c); void cv_pop(canvas_t *c);
void cv_fill(canvas_t *c, bool evenodd); void cv_stroke(canvas_t *c); void cv_clip(canvas_t *c, bool evenodd); bool cv_hit(canvas_t *c, float x, float y);
void cv_rect(canvas_t *c, int kind, float x, float y, float w, float h);  /* 0 fill 1 stroke 2 clear */
void cv_text(canvas_t *c, const char *s, int n, float x, float y, bool line, int align, int base, float maxw); float cv_width(canvas_t *c, const char *s, int n);
void cv_image(canvas_t *c, const bitmap_t *b, const float *v); void cv_get(canvas_t *c, u8 *o, int x, int y, int w, int h); void cv_put(canvas_t *c, const u8 *s, int x, int y, int w, int h);
void cv_grad(canvas_t *c, int ink, int kind, const float *a, const float *pos, const u32 *col, int n);
