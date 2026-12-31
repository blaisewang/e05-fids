#include "sim.h"
#include "../../../firmware/src/proto.h"
#include "../../../firmware/src/ui.h"
#include "../../../firmware/src/han.h"
#include <stdio.h>
#include <string.h>
static Proto p;
static Board last;
static int boards;
static uint8_t reply[1024];
static unsigned replies;
static int sent(const uint8_t *d, unsigned n)
{
    if (replies + n > sizeof(reply)) return -1;
    memcpy(reply + replies, d, n); replies += n;
    return 0;
}
static int settings;
static void accept_board(const Board *b) { last = *b; boards++; }
static void accept_settings(uint8_t brightness, uint8_t volume) { settings = brightness << 8 | volume; }
void sim_reset(void)
{
    memset(&p, 0, sizeof(p));
    p.send = sent; p.board = accept_board; p.settings = accept_settings; p.characters = (uint16_t)han_count();
    proto_reset(&p);
    boards = 0; replies = 0; settings = 0;
}
unsigned sim_feed(const uint8_t *data, unsigned size, uint8_t *out, unsigned capacity)
{
    unsigned n;
    replies = 0;
    proto_feed(&p, data, size);
    n = replies < capacity ? replies : capacity;
    memcpy(out, reply, n);
    return n;
}
int sim_has(unsigned code) { return han_find(code) != 0; }
int sim_characters(void) { return han_count(); }
int sim_boards(void) { return boards; }
int sim_settings(void) { return settings; }
int sim_flights(void) { return last.count; }
int sim_row(int i, char *out, unsigned size)
{
    const Flight *f = &last.flights[i];
    return snprintf(out, size, "%s|%s|%s|%s|%s|%s|%s|%s|%d|%u|%u|%s", f->number, f->dest, f->city, f->airline,
                    f->gate, f->term, f->desk, f->share, f->status, (unsigned)f->sched, (unsigned)f->est, f->stop);
}
int sim_render(int row, uint16_t *pixels)
{
    UiRect d[UI_DIRTY_MAX];
    uint32_t t;
    ui_init("FIDS-TEST", 11);
    ui_link(1);
    ui_board(&last, 0);
    for (t = 33; t < 4000; t += 33) ui_tick(t, d);
    if (row >= 0) {
        ui_touch(t, 1, 180, 92 + 31 * row + 14);
        ui_touch(t + 50, 0, 0, 0);
        for (t += 50; t < 8000; t += 33) ui_tick(t, d);
    }
    ui_paint(pixels, 360, 0, 0, 360, 360);
    return ui_mode();
}
