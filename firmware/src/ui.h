#ifndef FIDS_UI_H
#define FIDS_UI_H
#include "board.h"

typedef struct { int16_t x, y, w, h; } UiRect;
enum { UI_DIRTY_MAX = 12 };

void ui_init(const char *name, uint32_t seed);
void ui_board(const Board *board, uint32_t now);
void ui_link(int connected);
/* state: 0 on battery, 1 charging, 2 full. holding: too flat to start, charging first. */
void ui_power(int percent, int state, int holding);
/* Advances animation and returns the regions to repaint. */
int ui_tick(uint32_t now, UiRect dirty[UI_DIRTY_MAX]);
/* Raw touch stream: down is 1 while a finger is present. */
void ui_touch(uint32_t now, int down, int x, int y);
enum { BUTTON_NEXT = 1, BUTTON_SCREEN = 2 };   /* the lower and the upper button */
enum { BUTTON_HELD_OFF = 11 };                  /* this step of the upper one, after 3.5 s, asks about switching off */
/* held: 0 for a short press, else 1, 2, 3 ... while the button stays down. */
void ui_button(uint32_t now, int button, int held);
/* 1 once the user has confirmed and the farewell is over. The screen stays dark from then on. */
int ui_off(void);
/* 0 while the panel should sleep, by the button or by itself. ui_tick asks for no repaint then. */
int ui_lit(void);
/* Backlight and speaker volume in percent. The sender's defaults apply when they change,
 * otherwise what was chosen on the badge stays. */
int ui_brightness(void);
int ui_volume(void);
void ui_settings(int brightness, int volume);
/* Leaves that reached their stop since the last call, -1 while the board is silent. */
int ui_leaves(void);
/* One pending refresh request from the user, cleared when read. */
int ui_take_refresh(void);
int ui_mode(void);
void ui_paint(uint16_t *pixels, int stride, int left, int top, int width, int height);
#endif
