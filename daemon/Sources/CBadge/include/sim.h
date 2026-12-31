#ifndef SIM_H
#define SIM_H
#include <stdint.h>
/* The badge firmware's receiver and renderer behind a small API for the Mac checks. */
void sim_reset(void);
/* Feeds one Bluetooth write. Replies are copied to out; returns their size. */
unsigned sim_feed(const uint8_t *data, unsigned size, uint8_t *out, unsigned capacity);
int sim_boards(void);
int sim_flights(void);
int sim_settings(void);         /* brightness << 8 | volume, 0 before the first */
/* "number|dest|city|airline|gate|term|desk|share|status|sched|est" */
int sim_row(int index, char *out, unsigned size);
/* The Chinese characters in the font of the badge. */
int sim_has(unsigned code);
int sim_characters(void);
/* Settled frame as 360*360 RGB565. row < 0 is the list, otherwise that row's detail. */
int sim_render(int row, uint16_t *pixels);
#endif
