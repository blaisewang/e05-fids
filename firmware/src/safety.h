#ifndef FIDS_SAFETY_H
#define FIDS_SAFETY_H
#include <stdint.h>

/* Decides once a second whether the badge must restart, switch off or may start.
 * Pure C so the host tests can run years of it. */
enum { SAFE_OK, SAFE_RESTART, SAFE_OFF, SAFE_START, SAFE_FULL };
enum {
    SAFE_START_MV = 3600,   /* a flat badge on USB starts here */
    SAFE_FLOOR_MV = 3400,   /* below the 3500 mV shutdown of the SDK, in case that one is missed */
    SAFE_BOOT_S = 40, SAFE_STALL_S = 20, SAFE_CLOSING_S = 15, SAFE_FLOOR_S = 30, SAFE_START_S = 5,
    SAFE_OFF_GRACE_S = 10,
    SAFE_CHARGE_S = 6 * 3600 /* the driver has no time limit of its own */
};
typedef struct {
    uint32_t ui, timer, app;    /* counters that move while the three tasks run, 0 = not started */
    uint16_t mv;                /* battery, 0 = not measured yet */
    uint8_t powered;            /* USB feeds the badge */
    uint8_t holding;            /* booted flat on USB, Bluetooth is not started */
    uint8_t closing;            /* a shutdown is in progress */
    uint8_t charging;
} SafetyInput;
typedef struct {
    uint32_t seen[3];
    uint16_t idle[3], closing, low, ready, off, charging;
} Safety;

int safety_step(Safety *s, const SafetyInput *in);
#endif
