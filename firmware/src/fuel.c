#include "fuel.h"

static const struct { uint16_t mv; uint8_t percent; } curves[2][12] = {
    {{4150, 100}, {4040, 90}, {3960, 80}, {3900, 70}, {3850, 60}, {3790, 50}, {3750, 40}, {3710, 30}, {3650, 20}, {3600, 10}, {3500, 1}, {3400, 0}},
    {{4175, 100}, {4148, 90}, {4059, 80}, {4000, 70}, {3962, 60}, {3918, 50}, {3860, 40}, {3765, 30}, {3687, 20}, {3602, 10}, {3506, 1}, {3400, 0}},
};

int fuel_curve(unsigned mv, int charging)
{
    int i, low, high;
    if (mv >= curves[!!charging][0].mv) return 100;
    for (i = 1; i < 12; i++) {
        low = curves[!!charging][i].mv;
        if ((int)mv < low) continue;
        high = curves[!!charging][i - 1].mv;
        return curves[!!charging][i].percent
             + ((int)mv - low) * (curves[!!charging][i - 1].percent - curves[!!charging][i].percent) / (high - low);
    }
    return 0;
}

int fuel_step(Fuel *f, unsigned mv, int charging, int full)
{
    int target, gap;
    if (!mv) return f->known ? f->percent : FUEL_UNKNOWN;
    charging = !!charging;
    if (!f->known || charging != f->charging) { f->charging = (uint8_t)charging; f->calm = f->wait = 0; }
    if (!f->calm || f->calm == FUEL_SETTLE_S / 2) f->level = mv * 32;   /* start over without the jump */
    else f->level += mv - f->level / 32;
    if (f->calm < 0xffff) f->calm++;
    target = fuel_curve(f->level / 32, charging);
    if (full) { f->percent = 100; f->known = f->sure = 1; return 100; }
    if (charging && target > 99) target = 99;                           /* 100 is for the charger to say */
    if (!f->known) { f->known = 1; f->percent = (uint8_t)target; }
    if (f->calm < FUEL_SETTLE_S) return f->percent;
    if (!f->sure) { f->sure = 1; f->percent = (uint8_t)target; }        /* the first reading was a guess */
    /* After that it only rises while charging and only falls otherwise. */
    gap = charging ? target - f->percent : f->percent - target;
    if (gap <= 0) f->wait = 0;
    else if (++f->wait >= (gap >= FUEL_GAP ? FUEL_FAST_S : FUEL_SLOW_S)) { f->wait = 0; f->percent += charging ? 1 : -1; }
    return f->percent;
}
