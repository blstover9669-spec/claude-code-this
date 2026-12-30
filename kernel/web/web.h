/* A small web engine: HTML and CSS laid out for a phone screen. Scripts are in js.c. */
#pragma once
#include "../ui/ui.h"
#include "../net/net.h"

/* everything that belongs to one page lives in its arenas and goes away with them */
typedef struct arena { struct ablk { struct ablk *next; u32 used, cap; } *b; u32 total; struct afld { struct afld *next; edit_t *e; } *f; } arena_t;      /* f: form fields, whose text lives outside */
void *aalloc(arena_t *a, u32 n); char *astrn(arena_t *a, const char *s, int n); void afree(arena_t *a);

typedef struct attr { struct attr *next; const char *name, *val; int cap; } attr_t;
typedef struct { bitmap_t *bm, *sc; char *url; volatile u8 state; int w, h; char *svg; int svgn; bool shape; } wimg_t;       /* state: 0 wanted, 1 loading, 2 here, 3 failed; sc: scaled copy; svg: its source, drawn anew for each size; shape: has proportions but no size of its own */
bitmap_t *web_svg(const char *s, int n, int *w, int *h, bool *shape, int pw, int ph);      /* page.c; pw, ph: size in screen pixels, 0 for its own */
typedef struct dom {
    struct dom *parent, *first, *last, *next, *prev; u8 tag; const char *name, *text; int len, cap; attr_t *attrs; const char *id, *cls; struct style *st;
    const struct rule **mr; u16 nmr, cmr; u32 mver; u8 inval; bool kinval; struct anim *an;       /* rules that match, for which version of the sheet; inval: style out of date, 1 with all below, 2 itself; kinval: something below is; animations */
    float bx, by, bw, bh, cw, ch, sx, sy; short grp;                                          /* where layout put its box, in page pixels (bw < 0: nowhere); size of its content; how far that is scrolled; dens: pixels of the picture for each pixel of the page, 0: one; what moves it (dlist_t.g) */
    wimg_t *img; float dens; edit_t *ed; bool checked, seen; u8 modal, state; int sel; u16 idx, kids;            /* idx: position among element siblings, from 1 */
    char *over; int ocap; struct dom *shadow, *host, *tpl, *src; u32 stamp; void *js, *cv;                                           /* declarations of running script animations; shadow tree and the way back; what a template holds, or the copy that stands for a <use>; what that was made from, and how it looked; script object; canvas */
} dom_t;
enum { ST_FOCUS = 1, ST_WITHIN = 2, ST_HOVER = 4, ST_ACTIVE = 8, ST_TARGET = 16 };                /* state */
enum { TG_COMMENT = 250, TG_FRAG, TG_DOC };                                                    /* nodes that are not elements, besides TG_TEXT */
#define TAGS X(A) X(ADDRESS) X(ARTICLE) X(ASIDE) X(AUDIO) X(B) X(BASE) X(BIG) X(BLOCKQUOTE) X(BODY) X(BR) X(BUTTON) X(CANVAS) X(CAPTION) X(CENTER) X(CITE) X(CODE) X(COL) X(COLGROUP) X(DD) X(DEL) X(DETAILS) X(DIALOG) X(DIV) X(DL) X(DT) X(EM) X(EMBED) X(FIELDSET) X(FIGCAPTION) X(FIGURE) X(FONT) X(FOOTER) X(FORM) X(H1) X(H2) X(H3) X(H4) X(H5) X(H6) X(HEAD) X(HEADER) X(HR) X(HTML) X(I) X(IFRAME) X(IMG) X(INPUT) X(INS) X(KBD) X(LABEL) X(LEGEND) X(LI) X(LINK) X(MAIN) X(MARK) X(MENU) X(META) X(METER) X(NAV) X(NOSCRIPT) X(OBJECT) X(OL) X(OPTGROUP) X(OPTION) X(P) X(PARAM) X(PICTURE) X(PRE) X(PROGRESS) X(S) X(SAMP) X(SCRIPT) X(SECTION) X(SELECT) X(SLOT) X(SMALL) X(SOURCE) X(SPAN) X(STRIKE) X(STRONG) X(STYLE) X(SUB) X(SUMMARY) X(SUP) X(SVG) X(TABLE) X(TBODY) X(TD) X(TEMPLATE) X(TEXTAREA) X(TFOOT) X(TH) X(THEAD) X(TITLE) X(TR) X(TRACK) X(TT) X(U) X(UL) X(VAR) X(VIDEO) X(WBR) X(PATH) X(RECT) X(CIRCLE)
enum { TG_TEXT, TG_OTHER,
#define X(n) TG_##n,
TAGS
#undef X
TG_COUNT };
const char *dom_attr(const dom_t *d, const char *name);                                   /* NULL when missing */
void dom_text(const dom_t *d, str_t *o);                                                  /* all text below d */

/* ---- styles ---- */
enum { FAM_ICON = 3, FAM_WEB = 8 };                                                        /* besides FAM_SANS, _SERIF, _MONO: a font of little pictures, which we do not have; from WEB on: fonts of the page */
enum { D_NONE, D_BLOCK, D_INLINE, D_IBLOCK, D_FLEX, D_IFLEX, D_GRID, D_IGRID, D_TABLE, D_ITABLE, D_ROW, D_ROWS, D_CELL, D_CAPTION, D_COL, D_ITEM, D_CONTENTS, D_FLOWROOT };
enum { AL_LEFT, AL_CENTER, AL_RIGHT, AL_JUSTIFY }; enum { WS_NORMAL, WS_NOWRAP, WS_PRE, WS_PREWRAP, WS_PRELINE };
enum { P_STATIC, P_ABS, P_FIXED, P_REL, P_STICKY }; enum { OV_VISIBLE, OV_HIDDEN, OV_SCROLL, OV_CLIP };
enum { A_NORMAL, A_START, A_CENTER, A_END, A_STRETCH, A_BASE, A_BETWEEN, A_AROUND, A_EVENLY };          /* how things are lined up in flex and grid boxes */
enum { V_BASE, V_MIDDLE, V_TOP, V_BOTTOM, V_SUPER, V_SUB, V_TTOP, V_TBOTTOM, V_LEN };
enum { L_AUTO, L_LEN, L_MIN, L_MAX, L_FIT, L_EM }; typedef struct { float px, pc; u8 k; const struct lx *x; } len_t; typedef struct lx { u8 op; float k; len_t a[2]; } lx_t_; float len_val(len_t l, float ref);                                                      /* px + pc percent of the surrounding size; EM: only while a style is made; x: min(), max() and the like, which can be worked out only when that size is known (px, pc are a guess then) */
enum { LS_NONE, LS_DISC, LS_DECIMAL, LS_ALPHA, LS_CIRCLE, LS_SQUARE, LS_ROMAN, LS_UALPHA, LS_UROMAN, LS_ZERO }; enum { BS_NONE, BS_SOLID, BS_DASHED, BS_DOTTED, BS_DOUBLE, BS_GROOVE, BS_RIDGE, BS_INSET, BS_OUTSET };
typedef struct cvar { struct cvar *next; const char *name, *val; u32 h; } cvar_t;
typedef struct bg { struct bg *next; u8 kind, sizek, rx, ry, shape; u8 space; bool rep, clip_text, content, gsized; wimg_t *img; const char *url; float ang; len_t pos[2], size[2], gpos[2], gsize[2]; int n; float *at; u8 *unit; u32 *col; } bg_t;      /* kind: 1 picture, 2 linear, 3 radial, 4 conic; sizek: 0 own, 1 cover, 2 contain, 3 as given; unit of at: 0 none, 1 percent, 2 pixels; gpos, gsize: centre and size of round gradients; shape: 1 circle, 2 4 6 how far; linear: to a corner */
typedef struct shadow { struct shadow *next; float x, y, blur, spread; u32 col; bool in; } shadow_t;
enum { X_MOVE, X_SCALE, X_TURN, X_SKEW, X_MATRIX }; typedef struct { int n; struct { u8 op; float v[6], pc[2]; } f[8]; } xform_t;      /* steps of a transform; pc: move by percent of the box */
typedef struct motion { struct motion *next; const char *name, *ease; float dur, delay, count; u8 dir, fill; bool paused; } motion_t;      /* one transition (prop) or animation (name) */
typedef struct { short line; u8 span; const char *name; } gline_t;
typedef struct filt { float m[12], blur, op; bool tint; shadow_t *drop; } filt_t;       /* m: what happens to red, green and blue; the fourth column is added */
typedef struct style {
    /* handed down to children, up to inh_end */
    float fs, lh, ls, wsp, indent; u32 color, fill, stroke, tdcol, accent; float swidth; u16 weight; u8 fam, align, ws, list, tcase, wbreak, tdeco, tdst, lcap, ljoin; bool ital, hidden, collapse, inside, no_events, centers, evenodd, rtl, alset, mono1, absz;      /* alset: text-align was given; mono1: just "monospace"; absz: the size of letters goes back to one in pixels */
    float spx, spy; cvar_t *vars; shadow_t *tsh; const char *quotes, *sdash; float sdoff, fop, sop, smiter; const struct dom *fillr, *stroker, *mk[3]; u8 anchor, dbase; bool clipeo, fake; u8 fam2; font_t *wf; const char *fams;      /* fam2: what stands in for a font of the page (wf); fake: bold by drawing twice; fams: as written; the others of drawings: opacity of fill and stroke; gradients or patterns to fill and stroke with; markers at the start, in the middle, at the end; text-anchor; dominant-baseline */
    u8 inh_end;
    u8 display, pos, fl, clear, ox, oy, just, items, self, acont, jitems, jself, valign, deco, fit, wrap, flow, clamp, bs[4], os, tact, qm, nat; bool column, reverse, border_box, ell, zset, tdown, iso, noapp, boxy, nope, insvg, moves, soft, tfix; u8 blend;
    short z, order; float op, grow, shrink, ratio, gapx, gapy, bw[4], ow, oo; u32 bg, bc[4], ocol; len_t w, h, minw, minh, maxw, maxh, m[4], p[4], off[4], basis, rad[4], torg[2], va, opos[2];
    const char *cols, *rows, *areas, *acols, *arows, *content, *creset, *cinc, *clip; gline_t gc[2], gr[2]; bg_t *bgs, *mask; shadow_t *sh; xform_t *tf; motion_t *trans, *anims; struct style *before, *after; const struct filt *filter, *back; struct style *part[2]; u32 phcol, stopc; float stopo; const struct dom *clipr, *maskr; bool fixline, tbox;
} style_t;                                                                                 /* boxy: -webkit-box; nope: clipped away; moves: opacity or place are animated; soft: ratio only until the picture is there; part: looks of the pieces of a slider, a progress bar; qm: the margins above (1) and below (2) are only the usual ones; nat: a field or a button that still looks as the system draws it */
#define CUR 0x00FEFEFEu                                                                    /* "the text colour", put in at the end */
typedef struct rule rule_t; typedef struct sel sel_t; typedef struct keyframes keyframes_t;
typedef struct { rule_t *b[512], *hosts, *slots; int n; bool js, sib; float vw, vh; u32 ver, dyn; const char *layer[24]; int nlayer; u32 text, link; bool quirks; const struct cmp *dc[256]; int ndc; const struct cmp *hc[64]; int nhc; keyframes_t *kf; struct anim *an; u32 attrs[8]; cvar_t *props; struct run *rfree; arena_t *mem; const dom_t *scope; } sheet_t;      /* js: scripts run on this page; sib: rules look at neighbours; dyn, dc: rules about touch and focus; hc: rules with :has; attrs: attributes they ask for; props: @property; mem: where lists of rules live; scope: the shadow tree in work */
void css_add(arena_t *a, sheet_t *s, const char *t, int len);                              /* t must stay alive */
int css_style(arena_t *a, arena_t *keep, sheet_t *s, dom_t *root, bool all, bool dirty, u32 now, bool *moving);      /* brings d->st up to date where it is not (all: everywhere); 0 nothing changed, 1 only transforms and opacity, 2 more; moving: call again soon, something is animated */
void css_dirty(const sheet_t *s, dom_t *d, const char *attr); void css_dirty_kids(const sheet_t *s, dom_t *p); void css_state(const sheet_t *s, dom_t *d, u8 bits, bool on);      /* an attribute, the children, the state of d changed */
const sel_t *css_compile(arena_t *a, const char *s);                                       /* a list of selectors; NULL: not valid */
bool css_fits(const dom_t *d, const sel_t *q, const dom_t *scope); bool css_media(const char *s, float vw, float vh); bool css_known(const char *prop, const char *val, bool quirks); bool css_supports(const char *cond);
u32 css_mix(u32 a, u32 b, float t, int space); bool css_color(const char *v, u32 cur, u32 *o); bool css_old_color(const char *v, u32 *o); void css_color_text(u32 c, str_t *o);
bool css_size(const char **p, const style_t *s, float vw, float vh, float root, len_t *o, bool *fr);      /* a length at *p; fr: a share of what is left */
font_t *css_font(const char *families, int weight, bool ital, bool *fake); int web_family(const char *s, int n); font_t *web_font(int fam, int fall, int weight, bool ital, bool *fake); void web_face_rule(const char *s, const char *e);      /* wfont.c: fonts that the page brings along */
wimg_t *css_picture(const char *url);                                                      /* page.c: the picture behind an address in a style; NULL outside of a page */
void css_ended(dom_t *d, int kind, const char *name, float secs);                          /* page.c: a transition (0, 3 = begun) or an animation (1, 2 = one more round, 4 = begun) is over */

dom_t *html_parse(arena_t *a, const char *s, int len, bool noscript);                     /* the <html> element; its parent is the document: text its doctype, state 1 when that is missing or very old ("quirks"), 2 when only lines are made the old way; noscript: scripts are off */
dom_t *html_fragment(arena_t *a, const char *s, int len, const dom_t *ctx);               /* a piece of HTML that is going into ctx: its nodes are the children of the result */
void html_out(const dom_t *d, bool outer, str_t *o);                                      /* the other way round */
dom_t *dom_new(arena_t *a, const char *name); dom_t *dom_leaf(arena_t *a, int tag, const char *s, int n);      /* an element; a text or comment */
void dom_insert(dom_t *p, dom_t *n, dom_t *before); void dom_remove(dom_t *n); void dom_unstyle(dom_t *d);            /* a fragment is inserted as its children */
void dom_set(arena_t *a, dom_t *d, const char *name, const char *v, int n); bool dom_del(dom_t *d, const char *name); void dom_data(arena_t *a, dom_t *t, const char *s, int n); void dom_over(arena_t *a, dom_t *d, const char *s);
static inline bool is_elem(const dom_t *d) { return d->tag != TG_TEXT && d->tag < TG_COMMENT; }
void web_forms(arena_t *a, dom_t *d);                                                     /* starting values of all form fields */

/* ---- laid out page: a list of things to draw, in painting order ---- */
enum { I_BOX, I_RECT, I_BORDER, I_BG, I_SHADOW, I_TEXT, I_IMG, I_FIELD, I_CHECK, I_SELECT, I_LINE, I_SVG, I_DOT, I_PUSH, I_POP, I_BAR, I_BACK };                  /* I_BOX: not drawn, says where an element is; I_PUSH .. I_POP: drawn together, then blended; I_BACK: what is behind it is changed */
typedef struct { u8 kind, fl; short g; float x, y, w, h, sz, ls, jw; u32 col; const char *s; int n; font_t *f; const style_t *st; void *p; dom_t *d; float rad[4]; } item_t;      /* text: y is the baseline; fl: 1 underline 2 over 4 through 8 slanted; ls, jw: extra space after letters, at spaces */
enum { G_PAGE, G_FIXED, G_CLIP, G_STICKY, G_FORM }; typedef struct { short up; u8 kind, pe; bool round, sx, sy; dom_t *d; float x, y, w, h, rad[4], m[6], lo, hi, top, bot, left; short sc; } grp_t;      /* CLIP: x y w h, content moved by d's scrolling; STICKY: stays between lo and hi */
typedef struct { item_t *it; int n, cap; grp_t *g; int ng, capg; float height, width; u32 bg; int vw, vh; } dlist_t;
void web_layout(arena_t *a, dom_t *root, float vw, float vh, dlist_t *o);
void web_item(gc_t *g, const item_t *t, float ox, float oy); void web_paint(gc_t *g, const dlist_t *o, int x, int y, float scroll, rect_t visible);      /* x, y: corner of the view on the screen */
bool web_box(const dlist_t *o, const dom_t *d, float scroll, float b[4]);                  /* x y w h in the view; false: not shown */
dom_t *web_hit(const dlist_t *o, float x, float y, float scroll); void web_map(const dlist_t *o, int g, float scroll, float m[6], float clip[4]); extern const dom_t *web_focus[2];      /* fields the app draws itself: the one being typed into, the one under the finger */
const dom_t *svg_ref(const dom_t *d, const char *ref); bool svg_apart(const dom_t *d); int web_shape(dom_t *d, int what, float at, float o[6]); dom_t *web_scroller(const dlist_t *o, dom_t *d, bool vertical); void css_value(const dom_t *d, int pe, const char *prop, str_t *o, const dlist_t *l, float vw);      /* what a finger on d moves; a computed value as text */
const char *web_option(const dom_t *sel, int n, str_t *o); bool web_look(const dlist_t *o, const item_t *t, float x, float y, float scroll, look_t *l, rect_t *box, rect_t *clip);      /* how the app draws a field; x, y: corner of the view */
void xf_matrix(const style_t *s, float w, float h, float m[6]);                            /* the whole transformation of a box of this size, around its origin: x' = m0 x + m1 y + m2, y' = m3 x + m4 y + m5 */
extern float web_zoom;                                                                    /* screen pixels per CSS pixel */
