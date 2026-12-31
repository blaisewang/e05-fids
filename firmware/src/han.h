#ifndef FIDS_HAN_H
#define FIDS_HAN_H
#include <stdint.h>

/* Chinese characters, drawn from outlines at the size that is asked for. */
enum { HAN_MAX = 40 };                      /* px */

/* Number of a character in the font, from 1. 0 when the font lacks it. */
int han_find(unsigned code);
int han_count(void);
/* px * px pixels of 4 bits, the first one in the high half. Another call may push the picture
 * out of the cache, so ask again before using it. That costs next to nothing when it is there. */
const uint8_t *han_glyph(int number, int px);
#endif
