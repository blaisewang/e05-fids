/* Every way the badge may restart, switch off or start, second by second. */
#include "../src/safety.c"
#include <assert.h>
#include <stdio.h>
#include <string.h>
static Safety s;
static SafetyInput in;
static void begin(uint16_t mv, int powered) { memset(&s, 0, sizeof(s)); memset(&in, 0, sizeof(in)); in.mv = mv; in.powered = (uint8_t)powered; }
static int step(int beats) { if (beats & 1) in.ui++; if (beats & 2) in.timer++; if (beats & 4) in.app++; return safety_step(&s, &in); }
static int until(int beats, int limit, int *action) { for (int i = 1; i <= limit; i++) if ((*action = step(beats)) != SAFE_OK) return i; return 0; }
int main(void)
{
    int a, i, mv;
    begin(3900, 0); assert(!until(7, 400000, &a));                                   /* days of normal use */
    for (i = 0; i < 3; i++) { begin(3900, 0); step(7); assert(until(7 & ~(1 << i), 100, &a) == SAFE_STALL_S && a == SAFE_RESTART); }
    begin(3900, 0); assert(until(6, 100, &a) == SAFE_BOOT_S && a == SAFE_RESTART);   /* the screen never came up */
    begin(3900, 0); for (i = 0; i < SAFE_BOOT_S - 1; i++) assert(step(0) == SAFE_OK); assert(!until(7, 1000, &a));
    begin(3900, 0); for (i = 0; i < 10000; i++) assert(step(i % (SAFE_STALL_S - 1) ? 0 : 7) == SAFE_OK || i < 1);   /* slow but alive */
    in.closing = 1; assert(until(7, 100, &a) == SAFE_CLOSING_S && a == SAFE_RESTART);
    for (mv = 2500; mv < 4300; mv += 7) {
        begin((uint16_t)mv, 0); i = until(7, 2000, &a);
        if (mv < SAFE_FLOOR_MV) assert(i == SAFE_FLOOR_S && a == SAFE_OFF); else assert(!i);
        begin((uint16_t)mv, 1); assert(!until(7, 2000, &a));                         /* USB never switches off */
        begin((uint16_t)mv, 1); in.holding = 1; i = until(7, 2000, &a);              /* flat on USB */
        if (mv >= SAFE_START_MV) assert(i == SAFE_START_S && a == SAFE_START); else assert(!i);
        begin((uint16_t)mv, 0); in.holding = 1; i = until(7, 2000, &a);              /* a cable that delivers nothing */
        if (mv >= SAFE_START_MV) assert(a == SAFE_START); else assert(i == SAFE_FLOOR_S && a == SAFE_OFF);
    }
    begin(3300, 0); for (i = 0; i < SAFE_FLOOR_S; i++) a = step(7);                  /* switching off fails: restart */
    assert(a == SAFE_OFF); for (i = 0; i < SAFE_OFF_GRACE_S; i++) a = step(7); assert(a == SAFE_RESTART);
    begin(3300, 0); for (i = 0; i < 5000; i++) { in.powered = i % 20 == 19; assert(step(7) == SAFE_OK); }            /* plugged in time */
    begin(0, 0); assert(!until(7, 5000, &a));                                        /* no measurement is not a flat cell */
    begin(3300, 1); in.holding = 1; for (i = 0; i < 3600; i++) { in.mv = (uint16_t)(3300 + i / 6); a = step(7); if (a) break; }
    assert(a == SAFE_START && in.mv >= SAFE_START_MV);
    begin(4200, 1); in.charging = 1; assert(until(7, 60000, &a) == SAFE_CHARGE_S && a == SAFE_FULL);  /* full never detected */
    begin(4100, 1); for (i = 0; i < 100000; i++) { in.charging = i % 20000 != 0; assert(step(7) == SAFE_OK); }
    puts("PASS: stalls, charge time limit, failed start, failed shutdown, low battery, dead cable, charge first, no false alarm in 400000 s");
    return 0;
}
