/* Immediate-mode toolkit used by every system screen and app. One UI thread, one global state. */
#pragma once
#include "../gfx/gfx.h"
#include "../drv/drv.h"
#include "../fs/fs.h"

/* ---- frame state ---- */
typedef struct {
    gc_t g; bitmap_t *scr; int W, H;
    int mx, my, px, py, dx, dy, wheel;                    /* pointer, press origin, motion this frame */
    bool down, pressed, released, moved, longp;           /* edges are true for exactly one frame */
    int clicks; u32 press_t;                              /* clicks: 1 or 2 when released without moving */
    u32 active, focus, last_focus;                        /* captured widget, focused text field */
    event_t keys[24], ups[16]; int nkeys, nups;           /* keys pressed and let go this frame */
    rect_t clip; bool enabled;                            /* hit-testing limits for the layer being drawn */
    u32 now; float dt; bool anim, dirty;                  /* anim: keep drawing frames */
    bool touch_kb;                                        /* last text input came from the pointer */
} ui_t;
extern ui_t U;
void ui_init(int w, int h);
void ui_resize(int w, int h);
void ui_begin(void);                                      /* start a frame: consumes input */
void ui_end(void);                                        /* cursor + present */
bool ui_wait(u32 idle_ms);                                /* wait for input/animation; true if a frame is due */
void ui_flush_input(void);
bool ui_key(int key);                                     /* key pressed this frame (consumes it) */
#define ABS_(v) ((v) < 0 ? -(v) : (v))
#define ID(i) ((u32)__LINE__ * 65599u + (u32)(i) * 2654435761u + (u32)(uintptr_t)__FILE__)

typedef struct { bool dark; u32 bg, card, card2, text, sub, line, accent, on_accent, danger, ok, warn, field; } theme_t;
extern theme_t T;
void theme_set(bool dark); theme_t theme_of(bool dark);

/* ---- widgets ---- */
typedef struct { gc_t g; rect_t clip; } clipsave_t;
clipsave_t ui_clip(rect_t r);
void ui_unclip(clipsave_t s);
bool ui_hit(u32 id, rect_t r);                            /* clicked */
bool ui_held(u32 id);
enum { BTN_FILL, BTN_SOFT, BTN_TEXT, BTN_DANGER, BTN_GHOST };
bool ui_button(u32 id, rect_t r, const char *label, int style);
bool ui_icon_btn(u32 id, rect_t r, int icon, u32 color);
bool ui_toggle(u32 id, rect_t r, bool *on);
bool ui_slider(u32 id, rect_t r, float *v);
void ui_progress(rect_t r, float v, u32 track, u32 fill);
void ui_spinner(float x, float y, float r, u32 c);
typedef struct { float y, v; int content; bool drag; } scroll_t;
clipsave_t ui_scroll_begin(u32 id, scroll_t *s, rect_t r);
void ui_scroll_end(scroll_t *s, rect_t r, clipsave_t c, int content_h);
/* list row: returns clicked; draws icon, title, subtitle and chevron */
bool ui_row(u32 id, rect_t r, int icon, u32 tint, const char *title, const char *sub, bool chevron);
void ui_card(rect_t r);
int  ui_header(rect_t r, const char *title, bool *back);  /* app title bar; returns its height */

typedef struct { char *s; int len, cap, cur, sel; float sx; scroll_t sc; bool changed; } edit_t;
void edit_set(edit_t *e, const char *s);
void edit_free(edit_t *e);
void edit_insert(edit_t *e, const char *s, int n);
enum { TF_PASSWORD = 1, TF_MONO = 2, TF_MULTI = 4, TF_PLAIN = 8 };
typedef struct { font_t *f; float fs; int lh; rect_t in; u32 text, hint, sel; u8 align; } look_t; extern const look_t *ui_look;      /* how the next field looks when it is part of a web page: just its text, in this font and place; align: 1 middle, 2 right */
bool ui_field(u32 id, rect_t r, edit_t *e, const char *hint, int flags);    /* true on Enter (single line) */

/* ---- icons ---- */
enum { IC_NONE, IC_SEARCH, IC_SETTINGS, IC_FOLDER, IC_HOME, IC_BACK, IC_DELETE, IC_ADD, IC_CLOSE, IC_CHECK, IC_DOWNLOAD, IC_WARNING, IC_WIFI, IC_REFRESH,
       IC_POWER, IC_EDIT, IC_FILE, IC_INFO, IC_LOCK, IC_GAME, IC_ANDROID, IC_CHEVRON, IC_MENU, IC_PHONE, IC_CODE, IC_DISC, IC_MOON, IC_SOUND, IC_IMAGE,
       IC_STORAGE, IC_APPS, IC_SHARE, IC_PLAY, IC_GLOBE, IC_STAR, IC_MORE, IC_COPY, IC_SUN, IC_LINK, IC_UP, IC_WIFI_OFF, IC_BATTERY, IC_NOTE, IC_UPDATE, IC_CHIP, IC_MUTE, IC_COUNT };
void icon_at(gc_t *g, int ic, float x, float y, float size, u32 c);
void icon_rot(gc_t *g, int ic, float cx, float cy, float size, float angle, u32 c);
enum { TILE_GOOGLE, TILE_GAMES, TILE_NOTES, TILE_UNKNOWN, TILE_SETTINGS, TILE_FILES, TILE_APK, TILE_SAPP, TILE_COUNT };
void tile_draw(gc_t *g, int tile, rect_t r);              /* launcher icon */
void warn_icon(gc_t *g, float cx, float cy, float s);     /* the <!> sign */
