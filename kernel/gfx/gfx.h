/* Software 2D graphics: anti-aliased paths, gradients, bitmaps, TrueType text.
 * Shared by the system UI, .sapp apps and the Android Canvas. Colours are 0xAARRGGBB, not premultiplied. */
#pragma once
#include "../core/k.h"

typedef struct bitmap { int w, h, stride; u32 *px; bool opaque; } bitmap_t;             /* premultiplied ARGB */
bitmap_t *bmp_new(int w, int h);                                                        /* cleared to transparent */
void      bmp_free(bitmap_t *b);
void      bmp_fill(bitmap_t *b, u32 color);

typedef struct { int x, y, w, h; } rect_t;
#define R(x, y, w, h) ((rect_t){ (int)(x), (int)(y), (int)(w), (int)(h) })
static inline bool in_rect(rect_t r, int x, int y) { return x >= r.x && y >= r.y && x < r.x + r.w && y < r.y + r.h; }
static inline rect_t inset(rect_t r, int d) { return R(r.x + d, r.y + d, r.w - 2 * d, r.h - 2 * d); }

/* drawing target with clip and offset */
typedef struct { bitmap_t *bm; int cx0, cy0, cx1, cy1; int ox, oy; int alpha; } gc_t;   /* alpha 0..256 scales everything */
gc_t gc_for(bitmap_t *b);
void gc_clip(gc_t *g, rect_t r);                                                        /* intersect */

/* ---- paths ---- */
typedef struct { float x, y; } pt_t;
typedef struct { pt_t *p; int n, cap; int *sub; int ns, capsub; bool closed_last; u8 *closed; } path_t;  /* flattened polylines */
extern float path_quality;
void path_init(path_t *p);
void path_free(path_t *p);
void path_reset(path_t *p);
void path_move(path_t *p, float x, float y);
void path_line(path_t *p, float x, float y);
void path_quad(path_t *p, float cx, float cy, float x, float y);
void path_cubic(path_t *p, float ax, float ay, float bx, float by, float x, float y);
void path_arc(path_t *p, float cx, float cy, float rx, float ry, float a0, float sweep, bool connect);   /* radians */
void path_close(path_t *p);
void path_rect(path_t *p, float x, float y, float w, float h);
void path_rrect(path_t *p, float x, float y, float w, float h, float rx, float ry);
void path_circle(path_t *p, float cx, float cy, float r);
void path_transform(path_t *p, const float m[6]);                                       /* x' = m0 x + m1 y + m2 */
bool path_svg(path_t *p, const char *d);                                                /* SVG / Android pathData */
enum { CAP_BUTT, CAP_ROUND, CAP_SQUARE }; enum { JOIN_MITER, JOIN_ROUND, JOIN_BEVEL };
void path_stroke(const path_t *in, path_t *out, float width, int cap, int join, float miter);

/* ---- paint ---- */
enum { PAINT_SOLID, PAINT_LINEAR, PAINT_RADIAL, PAINT_SWEEP, PAINT_BITMAP };
enum { BLEND_OVER, BLEND_SRC, BLEND_CLEAR, BLEND_ADD, BLEND_MULTIPLY, BLEND_SCREEN, BLEND_SRC_IN, BLEND_DST_IN, BLEND_DST_OUT, BLEND_SRC_ATOP, BLEND_DST_OVER, BLEND_XOR, BLEND_DST_ATOP, BLEND_SRC_OUT };
typedef struct {
    int kind; u32 color; int alpha;                                                     /* alpha 0..255 multiplies shaders */
    float x0, y0, x1, y1, r; int ns; const float *pos; const u32 *cols; int tile;       /* tile: 0 clamp 1 repeat 2 mirror */
    const bitmap_t *bm; int tile_y; float inv[6]; bool has_inv; bool filter;
    int blend;
} paint_t;
static inline paint_t solid(u32 c) { return (paint_t){ .kind = PAINT_SOLID, .color = c, .alpha = 255 }; }
paint_t grad_v(int y0, int y1, const u32 cols[2]);

void gfx_fill(gc_t *g, const path_t *p, const paint_t *pt, bool evenodd);
void gfx_fill_noaa(gc_t *g, rect_t r, const paint_t *pt);

/* ---- shapes ---- */
void gfx_rect(gc_t *g, rect_t r, u32 c);
void gfx_rrect(gc_t *g, rect_t r, float rad, u32 c);
void gfx_rrect_grad(gc_t *g, rect_t r, float rad, u32 top, u32 bottom);
void gfx_rrect_line(gc_t *g, rect_t r, float rad, float w, u32 c);
void gfx_circle(gc_t *g, float x, float y, float r, u32 c);
void gfx_ring(gc_t *g, float x, float y, float r, float w, u32 c);
void gfx_arc(gc_t *g, float x, float y, float r, float w, float a0, float sweep, u32 c);
void gfx_line(gc_t *g, float x0, float y0, float x1, float y1, float w, u32 c);
void gfx_poly(gc_t *g, const pt_t *p, int n, u32 c);
void gfx_shadow(gc_t *g, rect_t r, float rad, int spread, int alpha);
void gfx_blit(gc_t *g, const bitmap_t *b, int x, int y, int alpha);
void gfx_blit_scaled(gc_t *g, const bitmap_t *b, rect_t dst, int alpha, float radius);
static inline u32 mix(u32 a, u32 b, int t) {                                            /* t 0..256 */
    u32 r = 0; for (int i = 0; i < 32; i += 8) { int x = a >> i & 255, y = b >> i & 255; r |= (u32)(x + ((y - x) * t >> 8)) << i; } return r;
}
static inline u32 with_a(u32 c, int a) { return (c & 0xFFFFFF) | (u32)a << 24; }

/* ---- fonts ---- */
typedef struct font font_t;
font_t *font_load(const u8 *ttf, u32 len);                                              /* data must stay alive */
font_t *font_open(const u8 *d, u32 n); void font_close(font_t *f); bool font_varies(const font_t *f); font_t *font_weight(const font_t *f, int w);                       /* a file from the web: TTF, OTF, WOFF or WOFF2; varies: one file for all weights; weight: such a file at one of them, needs f to stay */
font_t *font_family(font_t *fall, int parts, bool ital); void font_part(font_t *f, int i, font_t *p, const u32 *range, int nr); bool font_wanted(const font_t *f, int i); bool font_pairs(const font_t *f); bool font_own(const font_t *f); void font_hide(font_t *f, bool on);      /* a family of several files, each for some characters (pairs of first and last; none: all); p NULL: not here yet; fall: for what they lack; pairs: letters may stand closer than usual; own: a file of the page says how high lines are */
extern font_t *F_REG, *F_BOLD, *F_MONO;                                                 /* interface fonts */
enum { FAM_SANS, FAM_SERIF, FAM_MONO };
font_t *font_face(int fam, int weight, bool italic);                                    /* Roboto and friends, for web pages and apps; read when first needed */
bool  font_italic(const font_t *f);                                                     /* false: slant it yourself */
void  fonts_unload(void);
bool  fonts_load(void);                                                                 /* from /system/fonts on the OSDrive */
float text_w(font_t *f, float size, const char *s, int len);                            /* len -1 = whole string */
void  text_at(gc_t *g, font_t *f, float size, float x, float baseline, const char *s, int len, u32 c);
void font_sizes(const font_t *f, float *avg, float *widest, float *xheight);      /* as parts of the font size: a usual letter, the widest one, height of an x */
void text_dots(gc_t *g, font_t *f, float size, float x, float baseline, int n, u32 col);      /* a password: one dot for each letter, as wide as '*' */
void  text_path(font_t *f, float size, float x, float y, const char *s, int len, path_t *out);
void  font_metrics(font_t *f, float size, float *ascent, float *descent, float *gap);
int   text_fit(font_t *f, float size, const char *s, int len, float maxw);              /* bytes that fit */
enum { TA_LEFT, TA_CENTER, TA_RIGHT };
void  text_box(gc_t *g, font_t *f, float size, rect_t r, const char *s, int align, u32 c);   /* one line, centred vertically, ellipsis */
typedef struct { int start, len; } tline_t;
int   text_wrap(font_t *f, float size, const char *s, int maxw, tline_t *lines, int max);
int   text_para(gc_t *g, font_t *f, float size, rect_t r, const char *s, int align, u32 c, float leading);  /* returns height; g NULL = measure */

/* ---- images ---- */
bitmap_t *img_decode(const u8 *data, u32 len);                                          /* PNG, JPEG, BMP, GIF and WebP (first frame) */
bitmap_t *webp_decode(const u8 *d, u32 n);
bitmap_t *img_scale(const bitmap_t *b, int w, int h);
bool      img_png(const bitmap_t *b, str_t *out);                                         /* appends a PNG file */
