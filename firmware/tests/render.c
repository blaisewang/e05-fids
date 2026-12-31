/* Renders UI states to PPM using the firmware sources. usage: render OUTDIR */
#include "../src/ui.c"
#include "sample.h"
#include <stdio.h>
#include <assert.h>
static uint16_t screen[SIDE * SIDE];
static const char *prefix = "";
static void save(const char *dir, const char *name)
{
    char path[512]; int i;
    memset(screen, 0, sizeof(screen));
    for (i = 0; i < SIDE; i += 30) ui_paint(screen + i * SIDE, SIDE, 0, i, SIDE, 30);
    snprintf(path, sizeof(path), "%s/%s%s.ppm", dir, prefix, name);
    FILE *f = fopen(path, "wb"); assert(f);
    fprintf(f, "P6 %d %d 255\n", SIDE, SIDE);
    for (i = 0; i < SIDE * SIDE; i++) {
        int x = 2 * (i % SIDE) - 359, y = 2 * (i / SIDE) - 359; uint16_t c = screen[i];
        if (x * x + y * y > 360 * 360) c = 0x4208;
        fputc((c >> 11) * 255 / 31, f); fputc((c >> 5 & 63) * 255 / 63, f); fputc((c & 31) * 255 / 31, f);
    }
    fclose(f);
}
static void run(uint32_t *now, uint32_t ms) { UiRect d[UI_DIRTY_MAX]; for (uint32_t e = *now + ms; *now < e; *now += 33) ui_tick(*now, d); }
static void pictures(const char *dir, void (*sample_of)(Board *, int))
{
    static Board b; uint32_t now = 0;
    ui_init("FIDS-7A3C", 7); run(&now, 2600); save(dir, "0-boot"); ui_power(6, 1, 1); run(&now, 2600); save(dir, "0-charging"); ui_power(64, 0, 0); run(&now, 2600); save(dir, "0-boot-battery");
    sample_of(&b, BOARD_FLIGHTS);
    ui_link(1); ui_board(&b, now); run(&now, 420); save(dir, "1-flipping");
    run(&now, 3000); save(dir, "2-list"); ui_power(8, 0, 0); save(dir, "2-list-low"); ui_power(64, 0, 0); ui_power(64, 1, 0); run(&now, 330); save(dir, "2-plug"); run(&now, 1600); save(dir, "2-charge"); run(&now, 4000); save(dir, "2-list-charging"); ui_power(100, 2, 0); save(dir, "2-list-full");
    ui_touch(now, 1, 180, ROW_TOP + 2*ROW_PITCH + 10); ui_touch(now + 60, 0, 0, 0); now += 60; assert(ui_mode() == MODE_DETAIL);
    run(&now, 330); save(dir, "3-detail-flip"); run(&now, 3000); save(dir, "4-detail-delayed");
    ui_touch(now, 1, 250, 180); ui_touch(now + 50, 1, 120, 180); ui_touch(now + 90, 0, 0, 0); now += 90; run(&now, 3000);
    neighbour(1); run(&now, 1000); open_flight(6); run(&now, 3000); save(dir, "5-detail-long");
    ui.selected_index = 0; open_flight(0); run(&now, 3000); save(dir, "6-detail-final");
    b.flights[0].status = ST_BOARDING; b.local = b.flights[0].sched - 5 * 60;
    ui_board(&b, now); open_flight(0); run(&now, 3000); save(dir, "7-detail-minutes"); ui_button(now, BUTTON_SCREEN, 0); ui_button(now, BUTTON_SCREEN, 0); run(&now, 300); save(dir, "9-stays-detail"); close_flight(); run(&now, 3000);
    b.count = 20; b.screen_seconds = 60; ui_board(&b, now); ui_button(now, BUTTON_SCREEN, 0); ui_button(now, BUTTON_SCREEN, 0); run(&now, 2000); save(dir, "9-auto"); ui_button(now, BUTTON_SCREEN, 0); ui_button(now, BUTTON_SCREEN, 0); run(&now, 300); save(dir, "9-stays"); run(&now, 3000); ui_button(now, BUTTON_NEXT, 1); run(&now, 300); save(dir, "9-brightness"); run(&now, 3000);
    open_volume(); run(&now, 1200); save(dir, "9-volume"); turn_volume(1); turn_volume(1); turn_volume(1); turn_volume(1); run(&now, 1200); save(dir, "9-volume-70"); while (ui_volume()) turn_volume(-1); run(&now, 1200); save(dir, "9-volume-muted"); ui_settings(100, 100); run(&now, 1200); save(dir, "9-volume-100"); close_volume(); run(&now, 3000);
    open_menu(); run(&now, 1500); save(dir, "9-power-usb"); ui_power(64, 0, 0); run(&now, 200); save(dir, "9-power"); switch_off(); run(&now, 1300); save(dir, "9-goodbye"); close_menu(); ui_power(64, 1, 0); run(&now, 5000);
    b.count = 1; ui_board(&b, now); run(&now, 3000); save(dir, "8-one-flight"); b.count = 0; ui_board(&b, now); run(&now, 3000); save(dir, "8-no-flight");
    ui_power(6, 1, 1); run(&now, 2600); save(dir, "8-flat");
}
int main(int argc, char **argv)
{
    assert(argc == 2);
    pictures(argv[1], sample_board);
    prefix = "zh-";
    pictures(argv[1], sample_chinese);
    return 0;
}
