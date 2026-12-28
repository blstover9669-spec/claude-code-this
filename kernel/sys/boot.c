/* Boot flow: find the OSDrive and check every system file. Only when that passes are fonts and graphics
 * loaded and the phone started; otherwise the device stays on the plain, unloaded screen. */
#include "sys.h"

/* one pass over the boot checks; ACT_BOOT when the phone may start. Draws nothing unless something is wrong. */
static int boot_check(bool *first_run) {
    if (key_down(KEY_F(2)) || (key_down(KEY_VOLUP) && key_down(KEY_VOLDOWN))) { int a = scr_system_menu(); if (a != ACT_CLOSE) return a; raw_clear(); }
    if (!g_os.dev && !osd_find()) {
        bool foreign; blkdev_t *d = osd_pick_target(&foreign);
        if (d && !foreign && simg_count()) { kprintf("boot: empty drive, first-time setup\n"); do_device_reset(); return ACT_NONE; }
        int a = scr_no_drive(); return a == ACT_CLOSE ? ACT_NONE : a;
    }
    if (g_os.h.flags & OSF_BRICKED) scr_bricked();                                      /* phones only, nothing sets this here */
    char why[128]; u32 t0 = now_ms();
    if (!osd_verify(NULL, why, sizeof why)) { int a = scr_device_corrupt(why); return a == ACT_CLOSE ? ACT_NONE : a; }
    kprintf("boot: %d system files checked in %u ms\n", g_os.sys->nn, now_ms() - t0);
    if (!gfx_start()) { int a = scr_device_corrupt("the system fonts are missing"); return a == ACT_CLOSE ? ACT_NONE : a; }
    if (simg_count() && simg_build() > g_os.h.build) { kprintf("boot: disc has build %u, drive has %u\n", simg_build(), g_os.h.build); return ACT_UPDATE; }
    *first_run = g_os.h.flags & OSF_FRESH;
    return ACT_BOOT;
}
void boot_flow(void) {
    input_init(); ata_init(); ahci_init();
    for (int act = ACT_NONE;;) {
        int r = 0;
        switch (act) {
        case ACT_RESTART: power_reboot(); case ACT_POWEROFF: raw_clear(); power_off();
        case ACT_FACTORY: r = g_os.sys && F_REG ? do_factory_reset() : do_device_reset(); break;
        case ACT_DEVICE: do_device_reset(); break;
        case ACT_UPDATE: r = do_update(); break;
        }
        if (r) { act = scr_device_corrupt(err_text(r)); continue; }
        bool first = false; act = boot_check(&first);
        if (act != ACT_BOOT) continue;
        iso_refresh(); for (int i = 0; i <= 24; i++) { scr_boot(i / 24.0f, NULL); sleep_ms(30); }      /* boot logo */
        kprintf("boot: starting the phone (%s)\n", first ? "first run" : "normal");
        act = shell_run();
    }
}
