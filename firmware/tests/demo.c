/* Plays a short visit to the board and writes every second frame as RGB565 to stdout, for
 * tools/make_preview.py. With "zh" in Chinese. */
#include "../src/ui.c"
#include "sample.h"
#include <stdio.h>
static uint16_t screen[SIDE * SIDE];
static uint32_t now;
static void play(uint32_t ms)
{
    UiRect d[UI_DIRTY_MAX];
    for (uint32_t end = now + ms; now < end; ) {
        now += 25; ui_tick(now, d); now += 25; ui_tick(now, d);
        ui_paint(screen, SIDE, 0, 0, SIDE, SIDE);
        fwrite(screen, 1, sizeof(screen), stdout);
    }
}
static void touch(int x0, int y0, int x1, int y1)
{
    ui_touch(now, 1, x0, y0); now += 25; ui_touch(now, 1, x1, y1); now += 25; ui_touch(now, 0, 0, 0);
}
int main(int argc, char **argv)
{
    static Board b;
    (argc > 1 && !strcmp(argv[1], "zh") ? sample_chinese : sample_board)(&b, 24);
    ui_init("FIDS-7A3C", 7); ui_link(1); ui_power(82, 0, 0);
    ui_board(&b, now); play(4300);                                              /* the board arrives */
    touch(260, 180, 100, 180); play(3300);                                      /* next page */
    touch(100, 180, 260, 180); play(2900);                                      /* and back */
    touch(150, ROW_TOP + 2 * ROW_PITCH + 10, 150, ROW_TOP + 2 * ROW_PITCH + 10); play(3600);   /* one flight */
    return ui_mode() == MODE_DETAIL ? 0 : 1;
}
