#ifndef FIDS_RUNTIME_H
#define FIDS_RUNTIME_H
#include "board.h"
enum { INPUT_TOUCH, INPUT_BUTTON };     /* a button event has the button in x, down = 0 for a
                                           short press, else 1, 2, 3 ... while it is held */
typedef struct { uint32_t at; int16_t x, y; uint8_t kind, down; } InputEvent;

int fids_take_board(Board *out);        /* UI task: 1 when a new board was copied */
int fids_take_input(InputEvent *out);   /* UI task: 1 when an event was dequeued */
int fids_connected(void);
void fids_request_refresh(void);
int fids_take_settings(uint8_t *brightness, uint8_t *volume);   /* UI task: 1 when the sender sent some */
void fids_note_ui(int mode, int lit, int brightness, int volume);
const char *fids_name(void);

void touch_start(void);
/* Timer task. Returns 1 for a report: *down, raw panel x and y. */
int touch_poll(int *down, int *x, int *y);
void touch_diag(uint8_t out[8]);
#endif
