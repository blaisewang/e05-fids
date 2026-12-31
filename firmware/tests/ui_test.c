/* Interaction and rendering invariants, compiled with the firmware sources. */
#include "../src/han.c"
#include "../src/ui.c"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
static uint16_t full[SIDE * SIDE], inc[SIDE * SIDE];
static uint32_t now;
static void frame_step(int compare)
{
    UiRect d[UI_DIRTY_MAX]; int n, i, y;
    now += 33; n = ui_tick(now, d); assert(n <= UI_DIRTY_MAX);
    for (i = 0; i < n; i++) {
        assert(d[i].x >= 0 && d[i].y >= 0 && d[i].x + d[i].w <= SIDE && d[i].y + d[i].h <= SIDE);
        for (y = 0; y < d[i].h; y += 30) { int h = d[i].h - y < 30 ? d[i].h - y : 30; ui_paint(inc + (d[i].y + y) * SIDE + d[i].x, SIDE, d[i].x, d[i].y + y, d[i].w, h); }
    }
    if (compare) { ui_paint(full, SIDE, 0, 0, SIDE, SIDE); assert(!memcmp(full, inc, sizeof(full))); }
}
static void tick_only(void) { UiRect d[UI_DIRTY_MAX]; ui_tick(now, d); }
static void run(unsigned ms, int compare) { for (unsigned i = 0; i < ms; i += 33) frame_step(compare); }
static void tap_at(int x, int y) { ui_touch(now, 1, x, y); run(66, 0); ui_touch(now, 0, 0, 0); run(33, 0); }
static void swipe(int x0, int y0, int x1, int y1) { ui_touch(now, 1, x0, y0); run(33, 0); ui_touch(now, 1, x1, y1); run(33, 0); ui_touch(now, 0, 0, 0); run(33, 0); }
static void make(Board *b, int count)
{
    memset(b, 0, sizeof(*b)); b->local = 23 * 3600 + 50 * 60; b->fetched = b->local; b->page_seconds = 12; b->stale_seconds = 900; b->screen_seconds = BOARD_SCREEN_S; b->count = (uint8_t)count;
    for (int i = 0; i < count; i++) { Flight *f = &b->flights[i]; f->sched = b->local + 300 + (uint32_t)i * 420; f->status = (uint8_t)(i % ST_COUNT); if (i % 3 == 1) f->est = f->sched + 1500;
        snprintf(f->number, 9, "CX%d", 100 + i * 37); strcpy(f->dest, "NRT"); snprintf(f->gate, 6, "%d", i * 9); strcpy(f->city, i % 2 ? "Kuala Lumpur" : "Seoul"); if (i % 4 == 2) strcpy(f->stop, i % 8 == 2 ? "Bangkok" : "A Name of 24 Characters."); }
}
static void press(int button) { ui_button(now, button, 0); }
static void click(void) { press(BUTTON_SCREEN); run(DOUBLE_MS + 66, 0); }                     /* one press, long enough to count as one */
static void twice(void) { press(BUTTON_SCREEN); run(200, 0); press(BUTTON_SCREEN); }
static void screen(Board *b)
{
    int i;
    make(b, 20); ui_board(b, now); if (ui.stay) twice(); else run(100, 0); assert(ui_lit() && !ui.stay);
    run(59000, 0); assert(ui_lit()); run(1200, 0); assert(!ui_lit());                      /* a minute by default */
    run(5000, 0); assert(!ui_lit()); ui_take_refresh(); press(BUTTON_SCREEN); assert(ui_lit() && ui_take_refresh()); press(BUTTON_NEXT); assert(!ui_take_refresh()); run(3000, 1); assert(ui_lit());  /* lights at once and stays */
    run(50000, 0); tap_at(180, ROW_TOP + ROWS * ROW_PITCH + 6); run(50000, 0); assert(ui_lit()); run(11000, 0); assert(!ui_lit());  /* input starts over */
    twice(); assert(ui_lit() && ui.stay && ui.notice); run(NOTICE_MS + 100, 1); assert(!ui.notice);         /* dark, twice: stays on */
    run(600000, 0); assert(ui_lit()); run(66, 0);
    twice(); assert(ui_lit() && !ui.stay); run(NOTICE_MS + 100, 1); run(60000, 0); assert(!ui_lit());       /* twice again: by itself */
    press(BUTTON_SCREEN); run(3000, 0); twice(); assert(ui.stay && ui_lit()); run(5000, 1); assert(ui_lit());  /* lit, twice */
    press(BUTTON_SCREEN); run(DOUBLE_MS - 100, 1); assert(ui_lit()); run(200, 0); assert(!ui_lit() && !ui.stay);  /* once: off, and by itself next time */
    press(BUTTON_SCREEN); run(70000, 0); assert(!ui_lit());
    twice(); ui_power(9, 0, 0); run(61000, 0); assert(!ui_lit()); twice(); run(61000, 0); assert(!ui_lit());  /* nearly empty: never stays */
    ui_power(9, 1, 0); run(SPLASH_MS + 100, 0); press(BUTTON_SCREEN); run(200, 0); if (!ui.stay) press(BUTTON_SCREEN); run(200000, 0); assert(ui_lit()); click(); assert(!ui_lit());
    press(BUTTON_NEXT); run(100, 0); for (i = 1; i <= BRIGHTEST; i++) ui_button(now, BUTTON_SCREEN, i);      /* back to full */
    assert(ui_brightness() == 100); for (i = 1; i <= 11; i++) {                                            /* lower one held: down to 5 % */
        ui_button(now, BUTTON_NEXT, i); assert(ui_brightness() == brightness[i < BRIGHTEST ? BRIGHTEST - i : 0] && ui_lit() && ui.notice == NOTICE_BRIGHTNESS); run(250, 1);
    }
    for (i = 1; i < BUTTON_HELD_OFF; i++) { ui_button(now, BUTTON_SCREEN, i); assert(ui_brightness() == brightness[i < BRIGHTEST ? i : BRIGHTEST]); run(250, 1); assert(ui_lit()); }  /* upper: up to 100 % */
    i = ui.page; ui_button(now, BUTTON_NEXT, 1); assert(ui.page == i && ui_mode() == MODE_LIST); ui_settings(100, 30); assert(ui_brightness() == 80);  /* the same default leaves it alone */
    for (i = 1; i <= 2; i++) { click(); assert(!ui_lit()); ui_button(now, i, 1); assert(ui_lit()); ui_button(now, i, 2); ui_button(now, i, 3); assert(ui_brightness() == 80); run(600, 0); assert(ui_lit()); }  /* from dark a hold only lights */
    for (i = 0; i <= BRIGHTEST; i++) { ui_settings(brightness[i], 30); assert(ui_brightness() == brightness[i]); }
    ui_settings(1, 30); assert(ui_brightness() == 5); ui_settings(57, 30); assert(ui_brightness() == 60); ui_settings(100, 30); assert(ui_brightness() == 100);
    b->screen_seconds = 10; ui_board(b, now); press(BUTTON_NEXT); run(9000, 0); assert(ui_lit()); run(1200, 0); assert(!ui_lit());
    b->screen_seconds = BOARD_STAY; ui_board(b, now); press(BUTTON_NEXT); run(300000, 0); assert(ui_lit());
    ui_power(64, 0, 0); for (i = 0; i < 2; i++) { ui_power(64, 1, 0); assert(charge_screen()); twice(); assert(!charge_screen() && ui_lit()); ui_power(64, 0, 0); run(1000, 1); }  /* over the charging ring */
    click(); ui_power(64, 1, 0); assert(charge_screen()); press(BUTTON_SCREEN); run(DOUBLE_MS + 66, 0); assert(!ui_lit()); ui_power(64, 0, 0);
    ui_power(1, 1, 1); assert(ui_lit()); run(9000, 1); assert(ui_lit()); run(1200, 0); assert(!ui_lit());   /* flat on USB: the ring only briefly */
    press(BUTTON_SCREEN); assert(ui_lit()); run(5000, 1); i = ui_brightness(); ui_button(now, BUTTON_NEXT, 2); ui_button(now, BUTTON_SCREEN, 2); assert(ui_lit() && ui_brightness() == i); press(BUTTON_SCREEN); assert(!ui_lit()); press(BUTTON_NEXT); run(11000, 0); assert(!ui_lit());
    ui_power(17, 1, 0); assert(ui_lit()); run(3000, 1);                                                      /* charged enough: starts visibly */
    ui_power(64, 1, 0); b->screen_seconds = BOARD_SCREEN_S; ui_board(b, now); run(66, 0); if (!ui.stay) twice(); run(3000, 1);
}
/* Leaves heard while time passes. *silent: whether the speaker may sleep at the end. */
static int hear(unsigned ms, int *silent)
{
    int n = 0, k = -1;
    for (unsigned i = 0; i < ms; i += 33) { frame_step(0); k = ui_leaves(); if (k > 0) n += k; }
    *silent = k < 0;
    return n;
}
static void sounds(Board *b)
{
    int s, n, i;
    make(b, 20); ui_board(b, now); if (!ui.stay) twice(); ui_leaves(); run(3000, 0);
    ui_leaves(); assert(!hear(3000, &s) && s);                                       /* a board at rest */
    b->flights[ui.page * ROWS].gate[0] = 'Z'; ui_board(b, now); assert(!hear(3000, &s) && s);   /* new data and the clock are silent */
    ui_button(now, BUTTON_NEXT, 0); assert(ui_leaves() == 0); n = 0; for (int r = 0; r < ROWS; r++) for (i = 0; i < COLS; i++) n += ui.list[r][i].start == 0 ? 0 : (int32_t)(ui.list[r][i].start - now) >= 0 ? ui.list[r][i].steps : 0;
    assert(n > 50 && hear(4000, &s) == n && s);                                      /* every leaf of a new page, once */
    tap_at(100, ROW_TOP + 5); assert(ui_mode() == MODE_DETAIL && hear(4000, &s) > 40 && s);
    ui_button(now, BUTTON_NEXT, 0); assert(hear(4000, &s) > 10 && s);
    tap_at(180, 180); assert(ui_mode() == MODE_LIST && hear(4000, &s) > 100 && s);
    turn_page(1, 60000); hear(200, &s); assert(!s); click(); assert(!ui_lit() && ui_leaves() < 0 && !ui.rattle);   /* dark is quiet at once */
    press(BUTTON_NEXT); assert(hear(4000, &s) > 100 && s);                           /* lighting it rolls the board in */
    ui.page_ms = now + 500; i = ui.page; for (n = 0; n < 60; n++) { frame_step(0); assert(ui_leaves() < 0); } assert(ui.page != i);   /* pages that turn by themselves are silent */
    ui_button(now, BUTTON_NEXT, 0); assert(hear(4000, &s) > 50 && s);                /* and the next one by hand is heard again */
    tap_at(100, ROW_TOP + 5); assert(ui_mode() == MODE_DETAIL && hear(4000, &s) > 40); assert(!hear(DETAIL_IDLE_MS, &s) && s && ui_mode() == MODE_LIST);   /* going back by itself is silent */
    tap_at(100, ROW_TOP + 5); hear(4000, &s); b->count = 0; ui_board(b, now); assert(ui_mode() == MODE_LIST && !hear(3000, &s)); b->count = 20; ui_board(b, now); hear(3000, &s);   /* so is a flight that leaves the data */
    ui_power(64, 0, 0); turn_page(1, 60000); hear(100, &s); ui_power(64, 1, 0); assert(!hear(1000, &s) && s); ui_power(64, 0, 0); run(100, 0);
}
static void rest(int x, int y, unsigned ms) { for (unsigned i = 0; i < ms; i += 33) { ui_touch(now, 1, x, y); frame_step(1); } }
static void lift(void) { ui_touch(now, 0, 0, 0); run(33, 1); }
static void volume(Board *b)
{
    int i, s, page, light = ui_brightness();
    make(b, 20); ui_board(b, now); if (!ui.stay) twice(); run(3000, 0); page = ui.page;
    assert(ui_volume() == 30);
    rest(180, 200, 500); assert(!ui.tuning); rest(180, 200, 200); assert(ui.tuning && ui_volume() == 30);   /* a resting finger opens it */
    for (i = 200; i >= 200 - 3 * VOLUME_PX; i -= 6) rest(180, i, 33);
    assert(ui_volume() == 60); for (; i <= 200; i += 6) rest(180, i, 33);
    assert(ui_volume() == 30); lift(); assert(ui.tuning); run(VOLUME_MS - 200, 1); assert(ui.tuning); run(400, 1); assert(!ui.tuning);   /* closes by itself */
    assert(ui.page == page && ui_mode() == MODE_LIST);
    rest(180, 200, 700); lift(); for (i = 1; i <= 9; i++) { ui_button(now, BUTTON_SCREEN, i % 3); run(100, 1); assert(ui_volume() == (30 + 10 * i > 100 ? 100 : 30 + 10 * i)); }
    assert(ui_lit() && ui_brightness() == light && ui.page == page);                /* the buttons belong to it */
    ui_leaves(); ui_button(now, BUTTON_NEXT, 0); assert(ui_volume() == 90 && hear(2000, &s) > 20 && s);     /* a sample at the new volume */
    tap_at(180, 180); assert(!ui.tuning && ui_mode() == MODE_LIST && ui.page == page);                     /* a tap only closes it */
    ui_button(now, BUTTON_NEXT, 1); assert(ui_volume() == 90 && ui_brightness() < light); ui_button(now, BUTTON_SCREEN, 1);
    rest(100, 60, 700); for (i = 60; i <= 330; i += 5) rest(100, i, 33);
    assert(ui_volume() == 0); rest(100, 330 - VOLUME_PX, 33); assert(ui_volume() == 10); rest(100, 330, 33); assert(!ui_volume()); lift(); run(500, 1);   /* turns at the end at once */
    ui_settings(100, 30); assert(!ui_volume()); ui_settings(100, 45); assert(ui_volume() == 45); run(66, 1);
    ui_button(now, BUTTON_SCREEN, 0); assert(ui_volume() == 50); ui_settings(100, 45); assert(ui_volume() == 50); ui_settings(100, 5); ui_button(now, BUTTON_NEXT, 0); assert(!ui_volume()); ui_button(now, BUTTON_NEXT, 0); assert(!ui_volume());
    ui_settings(100, 30); ui_power(64, 0, 0); ui_power(64, 1, 0); assert(!ui.tuning && charge_screen()); run(1500, 1); rest(180, 180, 900); lift(); assert(!ui.tuning); ui_power(64, 0, 0); run(66, 1);
    tap_at(100, ROW_TOP + 5); assert(ui_mode() == MODE_DETAIL); rest(180, 180, 700); assert(ui.tuning); lift(); run(VOLUME_MS + 100, 1); assert(!ui.tuning && ui_mode() == MODE_DETAIL); run(200, 1);
    swipe(250, 180, 100, 180); assert(!ui.tuning); tap_at(180, 180);
    ui_touch(now, 1, 180, 300); run(400, 0); ui_touch(now, 1, 180, 240); run(600, 0); assert(!ui.tuning); lift(); assert(!ui.tuning);      /* a slow swipe stays a swipe */
    click(); ui_touch(now, 1, 180, 180); run(900, 0); assert(!ui.tuning && !ui_lit()); ui_touch(now, 0, 0, 0); assert(ui_volume() == 30); press(BUTTON_NEXT);
    rest(180, 180, 700); assert(ui.tuning); lift(); run(4000, 1); if (!ui.stay) twice(); run(100, 0); assert(ui_brightness() == light);
    ui_power(64, 1, 0); run(SPLASH_MS + 100, 0);
}
static void hold(int button, int last) { for (int i = 1; i <= last; i++) { ui_button(now, button, i); run(i < 3 ? 500 : 250, 1); } }
static void power(Board *b)
{
    int i, s, light, page;
    make(b, 20); ui_board(b, now); ui_power(64, 0, 0); ui_power(64, 1, 0); run(SPLASH_MS + 100, 0); ui_power(64, 0, 0); ui_link(1); if (!ui.stay) twice(); run(3000, 0);
    ui_touch(now, 0, 0, 0); run(VOLUME_MS + 200, 0); if (ui_mode() == MODE_DETAIL) tap_at(180, 180); run(3000, 1); assert(ui_mode() == MODE_LIST && !ui.tuning);   /* wherever the random steps ended */
    for (i = 0; i < 4; i++) ui_button(now, BUTTON_NEXT, 1); light = ui_brightness(); page = ui.page; assert(light < 100);
    hold(BUTTON_SCREEN, 10); assert(!ui.menu && ui_brightness() == 100); ui_button(now, BUTTON_SCREEN, BUTTON_HELD_OFF);
    assert(ui.menu == MENU_ASKS && ui_brightness() == light && ui_leaves() >= 0); hold(BUTTON_SCREEN, 13); assert(ui.menu == MENU_ASKS && ui_brightness() == light);   /* the rest of that hold */
    run(MENU_MS - 5000, 1); assert(ui.menu); run(6000, 1); assert(!ui.menu && ui_lit() && ui.page == page && !ui_off());       /* no answer: stays on */
    hold(BUTTON_NEXT, 13); assert(!ui.menu); ui_settings(99, 30); ui_settings(100, 30);                                        /* only the upper one */
    hold(BUTTON_SCREEN, 11); assert(ui.menu == MENU_ASKS); page = ui.page; press(BUTTON_NEXT); assert(!ui.menu && ui.page == page); run(500, 1);    /* no */
    hold(BUTTON_SCREEN, 11); tap_at(180, PILL_BACK + 20); assert(!ui.menu && ui_mode() == MODE_LIST); run(200, 1);
    hold(BUTTON_SCREEN, 11); ui_take_refresh(); tap_at(180, 60); assert(!ui.menu && !ui_take_refresh()); run(200, 1);                             /* beside it: no */
    hold(BUTTON_SCREEN, 11); swipe(180, PILL_OFF + 10, 180, 330); assert(ui.menu == MENU_ASKS); rest(180, PILL_OFF + 10, 9000); assert(ui.menu == MENU_ASKS && !ui.tuning); press(BUTTON_NEXT); lift(); assert(!ui.menu); run(200, 1);
    ui_touch(now, 1, 180, PILL_OFF + 10); run(200, 0); ui_button(now, BUTTON_SCREEN, 1); ui_button(now, BUTTON_SCREEN, BUTTON_HELD_OFF); assert(ui.menu == MENU_ASKS); ui_touch(now, 0, 0, 0); assert(ui.menu == MENU_ASKS); press(BUTTON_NEXT);   /* a finger that was there */
    tap_at(100, ROW_TOP + 5); assert(ui_mode() == MODE_DETAIL); hold(BUTTON_SCREEN, 11); press(BUTTON_NEXT); assert(ui_mode() == MODE_DETAIL && !ui.menu); run(300, 1); tap_at(180, 180);
    if (ui.stay) twice(); run(100, 0); click(); assert(!ui_lit()); hold(BUTTON_SCREEN, 11); assert(ui_lit() && ui.menu == MENU_ASKS); run(500, 1); press(BUTTON_NEXT);     /* from a dark screen */
    ui_power(64, 1, 0); run(SPLASH_MS + 100, 1); hold(BUTTON_SCREEN, 11); assert(ui.menu == MENU_ASKS); press(BUTTON_SCREEN); assert(ui.menu == MENU_ASKS); tap_at(180, PILL_OFF + 20); assert(ui.menu == MENU_ASKS); run(500, 1);   /* not on USB */
    ui_power(64, 0, 0); run(300, 1); press(BUTTON_SCREEN); assert(ui.menu == MENU_LEAVES); run(500, 1); ui_power(64, 1, 0); assert(!ui.menu && charge_screen()); run(5000, 1); assert(!ui_off() && ui_lit());   /* plugged in at the last moment */
    ui_power(64, 0, 0); run(300, 0); hold(BUTTON_SCREEN, 11); tap_at(180, PILL_OFF + 20); assert(ui.menu == MENU_LEAVES); ui_power(64, 1, 0); assert(!ui.menu); run(5000, 1);   /* a tap means yes as well */
    ui_power(64, 0, 0); ui_power(3, 1, 1); for (i = 1; i < 14; i++) { ui_button(now, BUTTON_SCREEN, i); run(250, 0); assert(!ui.menu); } ui_power(64, 1, 0); ui_power(64, 0, 0); run(300, 0); if (!ui_lit()) press(BUTTON_NEXT); run(300, 0);   /* too flat: nothing to switch off */
    hold(BUTTON_SCREEN, 11); ui_leaves(); press(BUTTON_SCREEN);
    assert(ui.menu == MENU_LEAVES && !ui_off() && hear(1500, &s) > 5 && s && ui_lit()); run(500, 0); assert(ui_off() && !ui_lit());      /* yes */
    press(BUTTON_SCREEN); press(BUTTON_NEXT); hold(BUTTON_SCREEN, 13); tap_at(180, 180); ui_power(64, 1, 0); b->count = 3; ui_board(b, now); run(5000, 0); assert(ui_off() && !ui_lit() && ui_leaves() < 0);   /* nothing brings the picture back */
}
/* The same board in Chinese, switching over at any moment, names of every length and unknown ones. */
static void translate(Board *b)
{
    static const char *const names[] = {"上海虹桥", "三亚", "伊斯坦布尔", "普维尔尼图克", "Kuala Lumpur", "库居阿尔阿皮克", "", "\xe9\xbe\x98\xe9\xbe\x98", "沈阳"};
    b->flags |= BOARD_CHINESE; strcpy(b->airport, "北京首都 PEK");
    for (int i = 0; i < b->count; i++) { strcpy(b->flights[i].city, names[i % 9]); strcpy(b->flights[i].airline, i % 4 ? "埃塞俄比亚航空" : "Nobody Air"); strcpy(b->flights[i].share, "经停 TPE"); strcpy(b->flights[i].stop, i % 5 == 1 ? names[i % 9] : i % 5 == 3 ? "上海虹桥上海虹桥" : ""); }
}
static void words(Board *b)
{
    static Board other; const char *s = "a上海"; int i, k;
    assert(letters(s) == 3 && letter(&s) == 'a' && letter(&s) == 0x4e0a && letter(&s) == 0x6d77 && !letter(&s) && !letter(&s));
    assert(!han_find(0x9f98) && !han_find('A') && !han_find(0xffff)); for (i = 1; i <= han_count(); i++) assert(han_find(han_codes[i - 1]) == i);
    make(b, BOARD_FLIGHTS); other = *b; translate(b);
    ui.mode = MODE_LIST; ui_board(&other, now); press(BUTTON_NEXT); ui.page = 0; run(4000, 1);
    ui_board(b, now); run(200, 1); assert(ui.layout[0] == ROW_CITY && ui.layout[2] == 5 && ui.layout[3] == 6 && ui.layout[4] == ROW_CITY && ui.layout[5] == ROW_CITY_MOST); run(3000, 1);
    for (i = 0; i < 4; i++) assert(ui.list[0][CITY_AT + i].to == position(HAN_S, (unsigned[]){0x4e0a, 0x6d77, 0x8679, 0x6865}[i]) && ui.list[0][CITY_AT + i].to >= DRUM_SIZE);
    assert(ui.list[5][LEAVES - 1].to == position(HAN_SEVEN, 0x514b) && ui.list[3][LEAVES - 2].to == position(HAN_SIX, 0x514b) && !ui.list[3][LEAVES - 1].to);  /* the last character of long names */
    assert(ui.list[4][CITY_AT].to == position(SIZE_S, 'N') && ui.list[4][CITY_AT + 3].to == 0);             /* no Chinese name: the code */
    tap_at(180, ROW_TOP + ROWS * ROW_PITCH + 6); run(3000, 1); tap_at(180, ROW_TOP + ROWS * ROW_PITCH + 6); run(700, 1);
    for (k = 0; k < 9; k++) { open_flight(k); run(150, 1); assert(ui.city_size == (chinese(b->flights[k].city) ? b->flights[k].stop[0] || letters(b->flights[k].city) > 6 ? HAN_M : HAN_L : b->flights[k].stop[0] || strlen(b->flights[k].city) > D_CITY ? SIZE_M : SIZE_L)); run(1200, 1); }
    assert(!source()); strcpy(ui.board.flights[ui.order[0]].share, "DATA FROM AVINOR"); assert(source() && text_width("DATA FROM AVINOR 00:00", 0, 1) < 170); run(200, 1); strcpy(ui.board.flights[ui.order[0]].share, "DATA AERODATABOX"); assert(!source());
    ui_board(&other, now); run(300, 1); ui_board(b, now); run(300, 1); assert(ui_mode() == MODE_DETAIL && !source()); close_flight(); run(1000, 1);
    ui_button(now, BUTTON_NEXT, 1); run(300, 1); open_volume(); run(600, 1); close_volume(); open_menu(); run(700, 1);
    switch_off(); run(300, 1); ui_board(&other, now); assert(ui.menu == MENU_LEAVES); run(1000, 1); ui_board(b, now); run(FAREWELL_MS, 0); assert(ui_off());   /* it still switches off */
    ui.menu = MENU_CLOSED; ui.dark = 0; ui.full = 1; ui.input_ms = now; b->count = 0; ui_board(b, now); run(2000, 1); assert(ui.layout[2] == ROW_WORDS); ui_board(&other, now); run(2000, 1); assert(ui.layout[2] == ROW_LATIN);
    b->count = 1; ui_board(b, now); run(2000, 1); b->count = 0; ui_board(b, now); run(100, 1); b->count = 9; ui_board(b, now); run(2000, 1);
    srand(4);
    for (i = 0; i < 4000; i++) {
        if (ui_off()) { ui.menu = MENU_CLOSED; ui.dark = 0; ui.full = 1; }
        k = rand() % 60;
        if (k == 0) ui_button(now, rand() % 8 ? BUTTON_NEXT : BUTTON_SCREEN, rand() % 9 ? rand() % 4 : BUTTON_HELD_OFF);
        else if (k < 10) ui_touch(now, rand() % 3 > 0, rand() % 360, rand() % 360);
        else if (k == 10) { b->count = (uint8_t)(rand() % (BOARD_FLIGHTS + 1)); translate(b); ui_board(rand() % 3 ? b : &other, now); }
        frame_step(ui_lit() && i % 3 == 0);
    }
    ui.menu = MENU_CLOSED; ui.dark = 0; ui_board(&other, now); run(1000, 0);
}
int main(void)
{
    static Board b; int i;
    ui_init("FIDS-0000", 3); ui_power(2, 1, 1); run(6000, 1); assert(charge_screen() && ui.holding);  /* flat: stays */
    ui_power(17, 1, 1); run(2000, 1); tap_at(180, 180); assert(charge_screen());
    ui_power(17, 1, 0); assert(!charge_screen()); run(3000, 1); assert(ui_mode() == MODE_BOOT); tap_at(180, 180); assert(ui_mode() == MODE_BOOT);
    run(70000, 0); assert(!ui_lit());                                    /* waiting for data does not drain it */
    make(&b, 20); ui_board(&b, now); ui_link(1); assert(ui_lit() && ui_mode() == MODE_LIST && ui.pages == 4);
    twice(); assert(ui.stay);
    run(3000, 1);
    { char want[COLS + 1]; compose_row(want, &b.flights[0]); for (i = 0; i < COLS; i++) assert(drum[ui.list[0][i].to] == want[i]); }
    run(10000, 1); assert(ui.page == 1);                                  /* pages turn by themselves */
    swipe(180, 250, 180, 120); assert(ui.page == 2); swipe(180, 120, 180, 250); assert(ui.page == 1); run(2500, 0);
    tap_at(180, 40); assert(ui_take_refresh() && !ui_take_refresh());
    tap_at(100, ROW_TOP + 3 * ROW_PITCH + 5); assert(ui_mode() == MODE_DETAIL && ui.selected_index == 9); run(2500, 1);
    b.flights[9].status = ST_BOARDING; memmove(&b.flights[0], &b.flights[2], sizeof(Flight) * 18); b.count = 18; b.local = 23 * 3600 + 52 * 60;
    ui_board(&b, now); assert(ui_mode() == MODE_DETAIL && ui.selected_index == 7); run(2500, 1);  /* same flight, new slot */
    swipe(250, 180, 100, 180); assert(ui.selected_index == 8); swipe(100, 180, 250, 180); assert(ui.selected_index == 7);
    tap_at(180, 180); assert(ui_mode() == MODE_LIST); run(3000, 1);
    tap_at(100, ROW_TOP + 5); assert(ui_mode() == MODE_DETAIL); i = ui.selected_index; ui_button(now, BUTTON_NEXT, 1); assert(ui_mode() == MODE_DETAIL && ui.selected_index == i); run(31000, 0); assert(ui_mode() == MODE_LIST);  /* idle return */
    ui_button(now, BUTTON_NEXT, 0); run(100, 0);
    ui_touch(now, 1, 180, 180); run(1200, 0); ui_touch(now, 0, 0, 0); assert(ui_mode() == MODE_LIST && ui.tuning); run(VOLUME_MS + 100, 0); assert(!ui.tuning);       /* a resting finger */
    ui_power(100, 0, 0); assert(!charge_screen()); run(66, 1);
    ui_power(100, 1, 0); assert(charge_screen()); run(SPLASH_MS - 100, 1); assert(charge_screen()); run(200, 1); assert(!charge_screen());  /* plugged in */
    ui_power(100, 2, 0); ui_power(99, 1, 0); assert(!charge_screen());                                     /* full and recharge stay quiet */
    ui_power(64, 0, 0); ui_power(64, 1, 0); run(1500, 1); tap_at(100, ROW_TOP + 5); assert(!charge_screen() && ui_mode() == MODE_LIST);
    ui_power(64, 0, 0); ui_power(64, 1, 0); ui_button(now, BUTTON_NEXT, 1); assert(!charge_screen() && ui_mode() == MODE_LIST);
    ui_power(64, 0, 0); ui_power(64, 1, 0); run(300, 1); ui_power(64, 0, 0); assert(!charge_screen());      /* unplugged at once */
    for (i = 100; i >= 0; i -= 3) { ui_power(i, i / 10 % 3, 0); run(66, 1); }
    run(5000, 1);
    ui_power(64, 0, 0); run(66, 1); ui.page = 0; turn_page(1, 5000); run(3000, 1); assert(ui.page == 1 && ui.pages > 1);
    click(); assert(!ui_lit());                             /* screen off */
    for (i = 0; i < 900; i++) { UiRect d[UI_DIRTY_MAX]; now += 33; assert(!ui_tick(now, d)); } assert(ui.page == 1);
    tap_at(100, ROW_TOP + 5); swipe(250, 180, 100, 180); assert(!ui_lit() && ui_mode() == MODE_LIST);
    ui_board(&b, now); assert(!ui_lit());                                            /* updates do not light it */
    ui_power(64, 1, 0); assert(ui_lit() && charge_screen()); ui.full = 1; run(SPLASH_MS + 100, 0); assert(!ui_lit());  /* plugging in does, briefly */
    ui_button(now, BUTTON_NEXT, 0); assert(ui_lit() && ui.page == 0 && ui_mode() == MODE_LIST); run(3000, 1);
    click(); assert(!ui_lit()); click(); assert(ui_lit()); run(3000, 1);
    tap_at(100, ROW_TOP + 5); assert(ui_mode() == MODE_DETAIL); click(); assert(!ui_lit()); click();
    assert(ui_lit() && ui_mode() == MODE_DETAIL); run(3000, 1); tap_at(180, 180);
    ui_power(64, 0, 0); ui_power(64, 1, 0); click(); assert(!ui_lit()); twice(); assert(ui.stay); run(3000, 1);
    screen(&b); sounds(&b); volume(&b); make(&b, 20); memmove(&b.flights[0], &b.flights[2], sizeof(Flight) * 18); b.count = 18; ui_board(&b, now); run(3000, 1);
    ui_link(0); for (i = 0; i < 60 * 70; i++) { now += 1000; UiRect d[UI_DIRTY_MAX]; ui_tick(now, d); }      /* 70 minutes offline, past midnight */
    assert(ui.visible < 18 && ui.visible > 0); for (i = 0; i < ui.visible; i++) assert(due(&ui.board.flights[ui.order[i]]) + DEPART_GRACE >= local_now());
    run(3000, 0); memset(inc, 0, sizeof(inc)); ui.full = 1; run(3000, 1);
    for (i = 0; i < 60 * 60 * 9; i++) { now += 1000; tick_only(); }                 /* nine hours without data: the last page stays */
    assert(stale() && ui.visible == ROWS && ui.order[ROWS - 1] == 17 && ui_mode() == MODE_LIST);
    b.count = 2; ui_board(&b, now); assert(ui.visible == 2);                       /* fresh data is shown exactly as sent */
    for (i = 1; i <= BOARD_FLIGHTS; i++) { make(&b, i); ui_board(&b, now); assert(ui.pages == (i + 5) / 6); if (i % 5 == 1) run(500, 1); }   /* one to five pages */
    b.count = 0; ui_board(&b, now); run(3000, 1); assert(!ui.visible); tap_at(180, 180); ui_button(now, BUTTON_NEXT, 1); assert(ui_mode() == MODE_LIST);
    srand(9); make(&b, BOARD_FLIGHTS); ui_board(&b, now); now = 0xfffff000u; ui_board(&b, now); ui.page_ms = now + 5000;   /* timer rollover */
    for (i = 0; i < 6000; i++) { if (ui_off()) { ui.menu = MENU_CLOSED; ui.dark = 0; ui.full = 1; } int k = rand() % 40; if (k == 0) ui_button(now, rand() % 8 ? BUTTON_NEXT : BUTTON_SCREEN, rand() % 9 ? rand() % 4 : BUTTON_HELD_OFF); else if (k < 12) ui_touch(now, rand() % 3 != 0, rand() % 400 - 20, rand() % 400 - 20); else if (k == 12) { b.count = (uint8_t)(rand() % (BOARD_FLIGHTS + 1)); ui_board(&b, now); } if (k == 13) ui_settings(1 + rand() % 100, rand() % 101); frame_step(0); assert(ui_volume() <= 100 && ui_leaves() < 400); }
    ui.menu = MENU_CLOSED; power(&b); ui.menu = MENU_CLOSED; ui.dark = ui.holding = ui.splash = ui.tuning = 0; ui_power(80, 0, 0); words(&b);
    puts("PASS: partial repaint equals full repaint, paging, taps, swipes, refresh tracking, screen off by itself, once and twice, brightness, volume, what is heard, switching off, offline ageing, rollover, 6000 random steps, Chinese and 4000 more with changing languages");
    return 0;
}
