/* A small web engine: HTML and a useful part of CSS, laid out for a phone screen.  It does not run JavaScript. */
#pragma once
#include "../ui/ui.h"
#include "../net/net.h"

/* everything that belongs to one page lives in its arena and goes away with it */
typedef struct arena { struct ablk { struct ablk *next; u32 used, cap; } *b; u32 total; } arena_t;
void *aalloc(arena_t *a, u32 n); char *astrn(arena_t *a, const char *s, int n); void afree(arena_t *a);

typedef struct attr { struct attr *next; const char *name, *val; } attr_t;
typedef struct { bitmap_t *bm, *sc; char *url; volatile u8 state; int w, h; } wimg_t;       /* state: 0 wanted, 1 loading, 2 here, 3 failed; sc: scaled copy */
typedef struct dom {
    struct dom *parent, *first, *last, *next; u8 tag; const char *name, *text; int len; attr_t *attrs; struct style *st; const char *id; const char *cls; float mn, mx;
    wimg_t *img; edit_t *ed; bool checked; int sel; u16 idx, kids;                             /* idx: position among element siblings, from 1 */
} dom_t;
#define TAGS X(A) X(ADDRESS) X(ARTICLE) X(ASIDE) X(AUDIO) X(B) X(BASE) X(BIG) X(BLOCKQUOTE) X(BODY) X(BR) X(BUTTON) X(CANVAS) X(CAPTION) X(CENTER) X(CITE) X(CODE) X(COL) X(COLGROUP) X(DD) X(DEL) X(DETAILS) X(DIALOG) X(DIV) X(DL) X(DT) X(EM) X(EMBED) X(FIELDSET) X(FIGCAPTION) X(FIGURE) X(FONT) X(FOOTER) X(FORM) X(H1) X(H2) X(H3) X(H4) X(H5) X(H6) X(HEAD) X(HEADER) X(HR) X(HTML) X(I) X(IFRAME) X(IMG) X(INPUT) X(INS) X(KBD) X(LABEL) X(LEGEND) X(LI) X(LINK) X(MAIN) X(MARK) X(MENU) X(META) X(NAV) X(NOSCRIPT) X(OBJECT) X(OL) X(OPTGROUP) X(OPTION) X(P) X(PARAM) X(PICTURE) X(PRE) X(S) X(SAMP) X(SCRIPT) X(SECTION) X(SELECT) X(SMALL) X(SOURCE) X(SPAN) X(STRIKE) X(STRONG) X(STYLE) X(SUB) X(SUMMARY) X(SUP) X(SVG) X(TABLE) X(TBODY) X(TD) X(TEMPLATE) X(TEXTAREA) X(TFOOT) X(TH) X(THEAD) X(TITLE) X(TR) X(TRACK) X(TT) X(U) X(UL) X(VAR) X(VIDEO) X(WBR) X(PATH) X(RECT) X(CIRCLE)
enum { TG_TEXT, TG_OTHER,
#define X(n) TG_##n,
TAGS
#undef X
TG_COUNT };
const char *dom_attr(const dom_t *d, const char *name);                                   /* NULL when missing */
void dom_text(const dom_t *d, str_t *o);                                                  /* all text below d */

/* ---- styles ---- */
enum { D_NONE, D_BLOCK, D_INLINE, D_IBLOCK, D_FLEX, D_IFLEX, D_GRID, D_TABLE, D_ROW, D_ROWS, D_CELL, D_ITEM, D_CONTENTS };
enum { AL_LEFT, AL_CENTER, AL_RIGHT }; enum { WS_NORMAL, WS_NOWRAP, WS_PRE, WS_PREWRAP };
typedef struct { float px, pc; bool set; } len_t;                                         /* px + pc percent of the surrounding width */
typedef struct cvar { struct cvar *next; const char *name, *val; } cvar_t;
typedef struct style {
    u8 display, align, valign, ws, list, pos, fl, clear, just, items, self, mset; bool bold, mono, under, strike, upper, hidden, border_box, column, wrap, clip, mauto, centers, collapse, ital, masked; i8 z;      /* mauto: has an automatic side margin; centers: old <center> style */
    float fs, lh, grow, gap, rad, op; u32 color, bg, bg2, bc[4]; u8 gdir; float bw[4]; len_t w, maxw, minw, h, minh, maxh, m[4], p[4], off[4], basis; const char *cols; cvar_t *vars;
} style_t;
typedef struct rule rule_t;
typedef struct { rule_t *b[512]; int n; } sheet_t;
void css_add(arena_t *a, sheet_t *s, const char *t, int len, float vw);                    /* t must stay alive */
void css_style(arena_t *a, const sheet_t *s, dom_t *root, float vw, float vh);             /* computes d->st for the whole tree */

dom_t *html_parse(arena_t *a, const char *s, int len);
void web_forms(dom_t *d);                                                                 /* starting values of all form fields */
void web_drop(dom_t *d);                                                                  /* frees what form fields hold outside the arena */

/* ---- laid out page: a list of things to draw ---- */
enum { I_RECT, I_TEXT, I_IMG, I_FIELD, I_CHECK, I_SELECT, I_LINE, I_SVG, I_DOT };
typedef struct { u8 kind, font, fl; short clip; float x, y, w, h, sz; u32 col; const char *s; int n; dom_t *d; } item_t;   /* text: y is the baseline; fl: 1 underline 2 strike 4 capitals/round 8 italic */
typedef struct { item_t *it; int n, cap; rect_t clips[256]; int nclip; float height; u32 bg; } dlist_t;
void web_layout(arena_t *a, dom_t *root, float width, dlist_t *o);
void web_item(gc_t *g, const item_t *t, float ox, float oy); void web_paint(gc_t *g, const dlist_t *o, int x, int y, rect_t visible);
const char *web_option(const dom_t *sel, int n, str_t *o); bool css_color(const char *v, u32 cur, u32 *o);
extern float web_zoom;                                                                    /* screen pixels per CSS pixel */
