/* LVGL glue: one screen object whose pixels come from ui.c. Runs in the UI task. */
#include "system/includes.h"
#include "lvgl.h"
#include "fids_runtime.h"
#include "ui.h"
#include "power.h"
#include "sound.h"

#if LV_COLOR_DEPTH != 16 || LV_COLOR_16_SWAP || LV_USE_GPU_LIST_DRAW
#error The board needs native RGB565 and the immediate drawing backend
#endif

extern int e05_lcd_backlight(u8 on);
extern void e05_lcd_brightness(u8 percent);
extern void e05_lcd_enter_sleep(void), e05_lcd_exit_sleep(void), lcd_wait_busy(void);

static Board incoming;
static enum { PANEL_LIT, PANEL_ASLEEP, PANEL_WAKING } panel;
static uint8_t painted, leaving, brightness = 100;
static uint32_t woken;

/* Only the panel sleeps: Bluetooth, charging and this task go on. Waking replays the
 * complete start sequence, and the light comes on once the first picture is there. */
static void switch_panel(uint32_t now)
{
    if (brightness != ui_brightness()) {
        brightness = (uint8_t)ui_brightness();
        e05_lcd_brightness(brightness);
        if (panel == PANEL_LIT) e05_lcd_backlight(1);
    }
    if (panel != PANEL_ASLEEP && !ui_lit()) {
        e05_lcd_backlight(0);
        lcd_wait_busy();
        e05_lcd_enter_sleep();
        panel = PANEL_ASLEEP;
    } else if (panel == PANEL_ASLEEP && ui_lit()) {
        e05_lcd_exit_sleep();
        painted = 0;
        woken = now;
        panel = PANEL_WAKING;
    } else if (panel == PANEL_WAKING && (painted || now - woken > 1000)) {
        lcd_wait_busy();
        e05_lcd_backlight(1);
        panel = PANEL_LIT;
    }
}

static void redraw(lv_event_t *event)
{
    lv_draw_ctx_t *context = lv_event_get_draw_ctx(event);
    const lv_area_t *buffer, *clip;
    int stride;
    if (!context || !context->buf || !context->clip_area || !context->buf_area) return;
    buffer = context->buf_area;
    clip = context->clip_area;
    stride = buffer->x2 - buffer->x1 + 1;
    if (clip->x1 < buffer->x1 || clip->y1 < buffer->y1 || clip->x2 > buffer->x2 || clip->y2 > buffer->y2) return;
    if (context->wait_for_finish) context->wait_for_finish(context);
    ui_paint((uint16_t *)context->buf + (clip->y1 - buffer->y1) * stride + (clip->x1 - buffer->x1),
             stride, clip->x1, clip->y1, clip->x2 - clip->x1 + 1, clip->y2 - clip->y1 + 1);
    if (clip->y2 >= 359) painted = 1;
}

static void frame(lv_timer_t *timer)
{
    UiRect dirty[UI_DIRTY_MAX];
    InputEvent e;
    uint32_t now = sys_timer_get_ms();
    int i, n, level, state, holding;
    uint8_t light, volume;
    power_ui_beat();
    power_view(&level, &state, &holding);
    if (level <= 100) ui_power(level, state, holding);      /* unknown for the first second */
    if (fids_take_settings(&light, &volume)) ui_settings(light, volume);
    if (fids_take_board(&incoming)) ui_board(&incoming, now);
    ui_link(fids_connected());
    while (fids_take_input(&e)) {
        if (e.kind == INPUT_BUTTON) ui_button(e.at, e.x, e.down);
        else ui_touch(e.at, e.down, e.x, e.y);
    }
    n = ui_tick(now, dirty);
    speaker_feed(ui_leaves(), ui_volume());
    switch_panel(now);
    if (ui_off() && !leaving && panel == PANEL_ASLEEP) { leaving = 1; power_switch_off(); }
    for (i = 0; i < n; i++) {
        lv_area_t a = {dirty[i].x, dirty[i].y, dirty[i].x + dirty[i].w - 1, dirty[i].y + dirty[i].h - 1};
        lv_obj_invalidate_area(lv_scr_act(), &a);
    }
    if (ui_take_refresh()) fids_request_refresh();
    fids_note_ui(ui_mode(), ui_lit(), ui_brightness(), ui_volume());
}

void jl_gui_init(void)
{
    lv_obj_t *screen = lv_scr_act();
    lv_obj_set_style_bg_color(screen, lv_color_black(), 0);
    lv_obj_clear_flag(screen, LV_OBJ_FLAG_SCROLLABLE);
    ui_init(fids_name(), sys_timer_get_ms() ^ rand32());
    lv_obj_add_event_cb(screen, redraw, LV_EVENT_DRAW_MAIN_END, NULL);
    touch_start();
    speaker_start();
    lv_timer_create(frame, 33, NULL);
}
