#include "safety.h"

static uint16_t count(uint16_t n, int on) { return on ? n < 0xffff ? n + 1 : n : 0; }

int safety_step(Safety *s, const SafetyInput *in)
{
    const uint32_t beat[3] = {in->ui, in->timer, in->app};
    int i, low;
    for (i = 0; i < 3; i++) {
        s->idle[i] = count(s->idle[i], beat[i] == s->seen[i]);
        s->seen[i] = beat[i];
        if (s->idle[i] >= (beat[i] ? SAFE_STALL_S : SAFE_BOOT_S)) return SAFE_RESTART;
    }
    s->closing = count(s->closing, in->closing);
    if (s->closing >= SAFE_CLOSING_S) return SAFE_RESTART;

    /* A flat badge whose cable delivers nothing must not keep the screen lit either. */
    low = !in->powered && in->mv && (in->mv < SAFE_FLOOR_MV || (in->holding && in->mv < SAFE_START_MV));
    s->low = count(s->low, low);
    if (s->low >= SAFE_FLOOR_S) {
        s->off = count(s->off, 1);
        return s->off > SAFE_OFF_GRACE_S ? SAFE_RESTART : SAFE_OFF;
    }
    s->off = 0;

    s->ready = count(s->ready, in->holding && !in->closing && in->mv >= SAFE_START_MV);
    if (s->ready >= SAFE_START_S) { s->ready = 0; return SAFE_START; }

    s->charging = count(s->charging, in->charging);
    if (s->charging >= SAFE_CHARGE_S) { s->charging = 0; return SAFE_FULL; }
    return SAFE_OK;
}
