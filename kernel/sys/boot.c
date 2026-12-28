/* Boot flow: find the OSDrive, verify every system file, update if the disc is newer, start the phone. */
#include "sys.h"

static float boot_p;
static void verify_prog(int d, int t) { static u32 last; boot_p = 0.25f + 0.55f * d / MAX(t, 1); if (now_ms() - last > 30) { last = now_ms(); scr_boot(boot_p, NULL); } }

/* one pass over the boot checks; ACT_BOOT when the phone may start */
static int boot_check(bool *first_run) {
    scr_boot(0.1f, NULL);
    if (key_down(KEY_F(2))) { int a = scr_system_menu(); if (a != ACT_CLOSE) return a; }
    if (!g_os.dev && !osd_find()) {
        bool foreign; blkdev_t *d = osd_pick_target(&foreign);
        if (d && !foreign && simg_count()) { kprintf("boot: empty drive, first-time setup\n"); return do_device_reset() ? ACT_NONE : ACT_BOOT + 1; }
        int a = scr_no_drive(); return a == ACT_CLOSE ? ACT_NONE : a;
    }
    scr_boot(0.2f, NULL);
    if (g_os.h.flags & OSF_BRICKED) scr_bricked();                                      /* never set on PC */
    char why[128]; if (!osd_verify(verify_prog, why, sizeof why)) { int a = scr_device_corrupt(why); return a == ACT_CLOSE ? ACT_NONE : a; }
    if (simg_count() && simg_build() > g_os.h.build) { kprintf("boot: disc has build %u, drive has %u\n", simg_build(), g_os.h.build); return ACT_UPDATE; }
    *first_run = g_os.h.flags & OSF_FRESH;
    return ACT_BOOT;
}
void boot_flow(void) {
    ui_init(480, 800); input_init(); u32 t0 = now_ms();
    scr_boot(0.05f, NULL);
    ata_init(); ahci_init(); iso_refresh();
    int act = ACT_NONE;
    for (;;) {
        int r = 0;
        switch (act) {
        case ACT_RESTART: power_reboot(); case ACT_POWEROFF: ui_begin(); gfx_rect(&U.g, R(0, 0, U.W, U.H), 0xFF000000); ui_end(); power_off();
        case ACT_FACTORY: r = g_os.dev ? do_factory_reset() : do_device_reset(); break;
        case ACT_DEVICE: r = do_device_reset(); break;
        case ACT_UPDATE: r = do_update(); if (r) { if (scr_device_corrupt(err_text(r)) == ACT_RESTART) act = ACT_RESTART; else act = ACT_DEVICE; continue; } break;
        }
        bool first = false; act = boot_check(&first);
        if (act != ACT_BOOT) { if (act > ACT_BOOT) act = ACT_NONE; continue; }
        if (now_ms() - t0 < 1600) for (int i = 0; i < 40 && now_ms() - t0 < 1600; i++) { boot_p = MIN(boot_p + 0.02f, 1.0f); scr_boot(boot_p, NULL); sleep_ms(30); }
        scr_boot(1, NULL);
        kprintf("boot: starting the phone (%s)\n", first ? "first run" : "normal");
        act = shell_run(); t0 = now_ms();
    }
}
