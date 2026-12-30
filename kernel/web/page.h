/* One open web page: loading, its own thread, scripts and layout. The app (google.c) draws it and passes on what the user does. */
#pragma once
#include "web.h"
#define SEARCH "sansas:search?q="                                          /* our own results page, made by search.c */

/* what the user did; handled one after the other by the page's thread */
enum { PE_DOWN = 1, PE_MOVE, PE_UP, PE_HOVER, PE_KEY, PE_INPUT, PE_ENTER, PE_FOCUS, PE_CHOSEN, PE_SCROLL, PE_BOXSCROLL, PE_SIZE, PE_POP, PE_VISIBLE, PE_CHECK };
typedef struct pev { struct pev *next; u8 kind; dom_t *d; float x, y; int a, b, c; char *s; } pev_t;

/* one request that runs on its own thread */
enum { JOB_NET, JOB_SCRIPT, JOB_CSS, JOB_SOUND, JOB_CACHE, JOB_FONT };               /* CACHE: only to have it at hand */
typedef struct job { struct job *next; struct page *p; int kind, id; dom_t *d; http_t h; char *headers, *method, *key; u8 *body; bool module, given, held; volatile bool done, started; int rc; font_t *font; } job_t;      /* held: its script takes it when its turn comes */
typedef struct scr { struct scr *next; dom_t *d; job_t *job; u8 kind; bool module; } scr_t;                                    /* a script waiting for its turn: 0 in order, 1 deferred, 2 whenever it is there, 3 in order, added later */

/* a style sheet: a <style> element, or the file behind a <link> */
typedef struct css { struct css *next; dom_t *d; char *url, *text; int len; u8 state; char **rule; int nrule, cap; bool own, off; } css_t;      /* state 0 new, 1 loading, 2 here, 3 failed; own: scripts have taken it over, its rules are in rule; off: disabled */

typedef struct js js_t; typedef struct canvas canvas_t;
typedef struct page {
    char url[URL_MAX], base[URL_MAX], ref[URL_MAX], title[160], err[200], saved[260], stage[60];
    arena_t a, ca, sa, la[2]; u32 sa_lim;                                  /* tree and texts; style rules; computed styles; layout, last two passes */
    str_t src; dom_t *doc, *root; sheet_t *sh; dlist_t dl[2]; int cur; volatile int ready;      /* ready: 0 loading, 1 page, 2 file saved, -1 failed */
    wimg_t **im; int nim, capim; struct { dom_t *d; wimg_t *m; } *iw; int niw, capiw; volatile int next, busy; volatile bool cancel, relay; http_t *h[4]; volatile u32 got;
    int refs, id; mutex_t lock; scroll_t sc; float want_y; char frag[80]; char *post, *hop; u32 hop_at, born, pix; bool search, quiet, based; u32 ver; int vw, vh; css_t *css; dom_t *lasts; struct { dom_t *root, *el; } *adopt; int nadopt, capadopt;
    struct wface *faces; struct wset *sets; char *fams[200]; int nfam;      /* wfont.c */
    /* scripts */
    js_t *js; pev_t *q; char ev; bool dirty, stale, sheet_dirty, painted, was_seen; /* dirty: needs a new layout; stale: some styles may have changed */ u32 laid_at, lay_ms, nlay, dcl, ticked; volatile bool grab, live; volatile u32 seen; job_t *jobs; volatile int running; int nmods, nscripts, phase; scr_t *scr, **wat; canvas_t *cvs; dom_t *hot, *foc; bool moving; struct { dom_t *d; u8 kind; char name[40]; float secs; } ends[64]; int nends;      /* moving: something is animated; ends: transitions that are over */
    /* requests to the app, which does them in its next frame */
    volatile int nav; char to[URL_MAX]; char *nav_post; int nav_n;         /* see NAV_ */
    dom_t *volatile want_focus, *volatile want_choose; volatile bool set_focus; volatile float scroll_to;
    struct { volatile int st; int kind; char *text, *def, *ans; bool ok; } ask;                 /* alert, confirm, prompt; st: 1 asked, 2 on screen, 3 answered */
} page_t;
enum { NAV_GO = 1, NAV_REPLACE, NAV_RELOAD, NAV_BACK, NAV_PUSH, NAV_NAME };
extern str_t web_jar; extern bool web_no_pics;

/* page.c */
page_t *page_open(const char *url, const char *post, const char *from, bool quiet, int w, int h);
void page_drop(page_t *p);
void page_post(page_t *p, pev_t e);                                       /* from any thread; e.s must be kmalloc'd */
void page_wake(page_t *p);
bool page_layout(page_t *p);                                              /* styles and layout now */
void page_picture(page_t *p, dom_t *d, const char *url); bool page_source(page_t *p, dom_t *d, char *out, int cap); void page_focus(page_t *p, dom_t *d); float page_scroll(const page_t *p);                  /* load a picture for an element */
job_t *page_job(page_t *p, int kind, const char *url); void page_start(job_t *j); void job_free(job_t *j);
int page_file(page_t *p, http_t *h);                                      /* like http_get, but looks at what we have first */
css_t *page_css(page_t *p, dom_t *d); void page_rule(page_t *p, dom_t *d, int op, int at, const char *s); void page_adopt(page_t *p, dom_t *root, dom_t *el);      /* scripts change a style sheet: 0 take over, 1 insert, 2 delete, 3 switch off, 4 back to its text; sheets without an element in the page, el NULL: none */
void page_scripts(page_t *p, dom_t *d); void page_ordered(page_t *p, dom_t *d, const char *url, bool module);      /* scripts that document.write made; scripts added with async = false */
dom_t *page_at(page_t *p, float x, float y);                              /* the element at a place of the view */
void page_go(page_t *p, int nav, const char *to, int n);
void page_forget(void);                                                   /* empties the cache */

/* wfont.c */
int web_fonts_work(page_t *p); bool web_fonts_busy(const page_t *p); void web_font_here(page_t *p, job_t *j); void web_fonts_free(page_t *p);

/* js.c */
bool js_open(page_t *p); void js_close(page_t *p);
void js_run(page_t *p, dom_t *script, const char *src, int len, const char *name, bool module);
void js_event(page_t *p, pev_t *e); void js_stage(page_t *p, int n); int js_tick(page_t *p); void js_loaded(page_t *p, dom_t *d, bool ok); void js_picture(page_t *p, dom_t *d, bool ok); void js_job(page_t *p, job_t *j); void js_upgrade(page_t *p); void js_ends(page_t *p);
void js_imports(page_t *p, const char *s, int n); bool js_ran(page_t *p, dom_t *d, bool set); void js_after(page_t *p, dom_t *d); u8 *js_blob(page_t *p, const char *url, u32 *n);

/* canvas.c */
canvas_t *canvas_get(page_t *p, dom_t *d); void canvas_size(page_t *p, dom_t *d, int w, int h); void canvas_show(page_t *p); void canvas_free(page_t *p);
