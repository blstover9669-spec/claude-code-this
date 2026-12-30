/* The inside of fonts: shared by font.c (measuring and drawing) and webfont.c (files from the web, ligatures, kerning, CFF outlines). */
#pragma once
#include "gfx.h"
typedef struct { font_t *f; const u32 *range; int nr; bool want; } part_t;              /* one file of a family: f NULL: not here yet; for which characters (first and last of each range; nr 0: all); want: somebody needed it */
typedef struct { u32 at; int n, os; } idx_t;                                            /* a CFF table of pieces: place of the offsets, how many, bytes per offset */
struct font {
    const u8 *d; u32 len, glyf, loca, hmtx, cmap; int upem, nhm, nglyph, asc, desc, gap; bool longloca, fmt12, ital, sym; int id; float avg, wide, xh;
    struct { u32 at; u8 lookup, script; } sub[24], pos[40]; u32 kern; u8 nsub, npos;    /* ligature and pair tables: which lookup they belong to, for which scripts (1 Latin and the rest, 2 Cyrillic, 4 Greek) */
    const u8 *cff; u32 cfflen, fdsel; idx_t cs, gs, *ls; int nfd;                       /* outlines made of curves of the third order: letters, shared pieces, own pieces of each part */
    u32 fvar, gvar, hvar; int nax; float at[8]; bool moved;                             /* one file for all weights: where its axes stand (-1..1), moved: not at the usual place */
    part_t *part; int np; font_t *fall; bool hide, own;                                 /* a family: its files and what stands in for them; hide: draw nothing for now; own: d belongs to it */
};
enum { LIG = 0x40000000 };                                                              /* a "character" that is really one sign of a font: LIG | number of the part << 16 | sign */
static inline u32 u16be(const u8 *p) { return p[0] << 8 | p[1]; }
static inline int s16be(const u8 *p) { return (i16)(p[0] << 8 | p[1]); }
static inline u32 u32be(const u8 *p) { return (u32)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
int font_gid(const font_t *f, u32 cp); const u8 *font_table(const u8 *d, u32 len, const char *tag, u32 *n);
void font_extras(font_t *f); int font_ligature(const font_t *f, int g, const char **s, const char *e); int font_kern(const font_t *f, int a, int b, int script);
void vary_points(const font_t *f, int g, i16 *xy, int np, const u8 *ends, int nc, float *wider); float vary_width(const font_t *f, int g);
bool cff_open(font_t *f, const u8 *d, u32 n); void cff_outline(const font_t *f, int g, float k, float ox, float oy, path_t *o);
