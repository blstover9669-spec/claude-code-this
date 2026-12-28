/* Boot flow, recovery screens and system-wide actions. */
#pragma once
#include "../ui/ui.h"

enum { ACT_NONE, ACT_FACTORY, ACT_DEVICE, ACT_RESTART, ACT_POWEROFF, ACT_UPDATE, ACT_CLOSE, ACT_BOOT, ACT_MENU };

/* The phone system (its files, fonts and graphics) is loaded only after the check, and thrown out again
 * when the kernel shows one of its own screens such as the System menu. */
bool system_load(char *why, int cap);
void system_unload(void);
extern bool g_app_stuck;                                                 /* an app thread refused to end: its memory must stay */

/* the ten screens */
void scr_boot(void);                                                     /* 6: SansasOS */
int  scr_device_corrupt(const char *why);                                /* 1: DeviceCorrupt */
void scr_bricked(void);                                                  /* 2: BrickedDeathScreen */
int  scr_system_menu(void);                                              /* 3: SystemMenu */
int  scr_no_drive(void);                                                 /* 10: Cannot find OSDrive */
int  do_factory_reset(void);                                             /* 4: FactoryResetScreen */
int  do_device_reset(void);                                              /* 5: the install log */
int  do_update(void);                                                    /* 9: updating operating system */
void image_test(void);                                                   /* shows every image/screen */
bool confirm_erase(const char *title, const char *msg, const char *yes);
void logo_draw(gc_t *g, float cx, float cy, float s);

/* phone shell; returns the ACT_* that ended it */
int  shell_run(void);

/* settings */
void conf_reload(void);
int  conf_str(const char *key, char *out, int cap, const char *def);
int  conf_int(const char *key, int def);
void conf_set(const char *key, const char *val);
void conf_set_int(const char *key, int v);
