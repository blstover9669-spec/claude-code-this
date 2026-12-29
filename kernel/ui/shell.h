/* The phone shell: apps, dialogs, notifications of all kinds. */
#pragma once
#include "../sys/sys.h"

typedef struct app app_t;
typedef struct {
    const char *id, *name; int tile;
    void (*open)(app_t *a, const char *arg);              /* also called again when re-opened with an argument */
    void (*frame)(app_t *a, rect_t r);
    bool (*back)(app_t *a);                               /* true = handled inside the app */
    void (*close)(app_t *a);
    bool multi;                                           /* one instance per argument (installed apps) */
} appdef_t;
struct app { const appdef_t *def; app_t *next, *opener; void *st; char title[64], key[128]; bitmap_t *shot; bitmap_t *icon; bool dark_bg, fullscreen; u32 bg; bool closing; u32 opened; rect_t from; };

extern const appdef_t APP_GOOGLE, APP_GAMES, APP_NOTES, APP_UNKNOWN, APP_SETTINGS, APP_FILES, APP_INSTALLER, APP_VIEWER, APP_RUN;
app_t *app_open(const appdef_t *d, const char *arg);
void   app_close(app_t *a);
app_t *app_top(void);                                     /* NULL on the home screen */
void   go_home(void);
void   shell_end(int act);                                /* leave the shell: ACT_RESTART, ACT_MENU, ... */
void   toast(const char *f, ...) PRINTF(1, 2);
typedef void (*dlg_fn)(void *arg, int button);            /* 0 = first button, 1 = second, -1 = dismissed */
void   dialog(const char *title, const char *msg, const char *b0, const char *b1, dlg_fn fn, void *arg);
void   dialog_input(const char *title, const char *initial, const char *ok, void (*fn)(void *arg, const char *text), void *arg);
bool   dialog_open(void);
typedef void (*menu_fn)(void *arg, int item);
void   sheet(const char *title, const char *const *items, int n, menu_fn fn, void *arg);     /* bottom menu */
void   busy(const char *title, u64 bytes, int (*work)(void *arg), void *arg, void (*done)(void *arg, int rc));    /* runs work() on its own thread; bytes = expected drive traffic */
bool   dev_mode(void);
void   set_dev_mode(bool on);

/* ---- installed apps ---- */
enum { PK_SAPP = 1, PK_APK = 2 };
typedef struct { char id[100], label[64], version[32], path[180]; u8 type; bool game, system; u32 size; bitmap_t *icon; } pkg_t;
extern pkg_t g_pkg[96]; extern int g_npkg;
void   pkg_scan(void);
pkg_t *pkg_find(const char *id);
void   pkg_launch(pkg_t *p);
int    pkg_uninstall(const char *id);
typedef struct { pkg_t p; char err[160]; str_t perms, notes; void *data; u32 len; } pkginfo_t;
int    pkg_inspect(const char *path, pkginfo_t *out);     /* 0 = can be installed */
int    pkg_install(pkginfo_t *in);
void   pkginfo_free(pkginfo_t *i);
void   open_package(const char *path);                    /* developer-mode check, then the Warning, then the installer */
bool   is_package(const char *name);
void   open_path(const char *path);                       /* open any file with the right app */

/* ---- network status, filled in by the network stack ---- */
int         net_status(void);                             /* 0 no adapter, 1 not connected, 2 connected */
const char *net_text(void);

/* ---- app runtimes: they draw into a surface on their own thread ---- */
typedef struct surf {
    bitmap_t *front, *back; mutex_t lock; volatile bool fresh, quit, dead, started; volatile int w, h; volatile u32 seen;       /* seen: last time it was on screen */
   
    event_t q[64]; volatile u32 qh, qt; thread_t *th; char crash[400]; void *rt; bool light_bars, want_kb;
    void (*stop)(struct surf *s);
} surf_t;
void surf_post(surf_t *s, event_t e);
bool surf_poll(surf_t *s, event_t *e, u32 wait_ms);
void surf_show(surf_t *s);                                /* back buffer finished: hand it to the screen */
surf_t *sapp_start(pkg_t *p, int w, int h);
surf_t *apk_start(pkg_t *p, int w, int h);
char *fmt_size(u32 bytes, char *b, int cap);
