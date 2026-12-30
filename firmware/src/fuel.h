#ifndef FIDS_FUEL_H
#define FIDS_FUEL_H
#include <stdint.h>

/* Battery percentage from the cell voltage, one step a second. Pure C for the host tests.
 * The two curves are those of the original firmware: at the same charge a cell reads about
 * 0.1 V higher while 200 mA flow into it. The SDK ignores that and shows 100% far too early. */
enum { FUEL_SETTLE_S = 60,      /* the voltage needs this long after the charger switches */
       FUEL_FAST_S = 10, FUEL_SLOW_S = 60, FUEL_GAP = 10, FUEL_UNKNOWN = 0xff };
typedef struct {
    uint32_t level;             /* smoothed millivolts * 32 */
    uint16_t calm, wait;
    uint8_t percent, charging, known, sure;
} Fuel;

int fuel_curve(unsigned mv, int charging);
/* full = the charger has finished. Returns the percentage or FUEL_UNKNOWN. */
int fuel_step(Fuel *f, unsigned mv, int charging, int full);
#endif
