#include "sound.h"
#include "clicks.inc"

static unsigned pick(Sound *s, unsigned n)
{
    s->seed = s->seed * 1664525u + 1013904223u;
    return (s->seed >> 16) % n;
}

/* A page moves up to 96 leaves at once, far more than an ear tells apart: a handful of
 * hits per frame, louder and denser when more leaves move, already sounds like all of them. */
void sound_leaves(Sound *s, unsigned leaves)
{
    unsigned hits = leaves < 3 ? leaves : 2 + leaves / 5, span = SOUND_RATE * 33 / 1000, i, v;
    if (hits > SOUND_HITS) hits = SOUND_HITS;
    for (i = 0; i < hits; i++) {
        for (v = 0; v < SOUND_VOICES && s->voice[v].level; v++) {}
        if (v == SOUND_VOICES) return;
        s->voice[v].wait = (uint16_t)(span * i / hits + pick(s, span / hits));
        s->voice[v].at = 0;
        s->voice[v].kind = (uint8_t)pick(s, CLICK_KINDS);
        s->voice[v].level = (uint8_t)(110 + pick(s, 146));
    }
}

int sound_mix(Sound *s, int16_t *out, int samples, int volume)
{
    /* Steps that sound about even: 30 % is 15 dB below full, 10 % is 27 dB. */
    int32_t gain = volume * (volume + 60) * 4096 / 1000;
    int i, v, busy = 0;
    for (v = 0; v < SOUND_VOICES; v++) busy |= s->voice[v].level;
    for (i = 0; i < samples; i++) {
        int32_t sum = 0;
        for (v = 0; busy && v < SOUND_VOICES; v++) {
            if (!s->voice[v].level) continue;
            if (s->voice[v].wait) { s->voice[v].wait--; continue; }
            sum += clicks[s->voice[v].kind][s->voice[v].at] * s->voice[v].level;
            if (++s->voice[v].at == CLICK_LENGTH) s->voice[v].level = 0;
        }
        /* One leaf alone reaches 3/4 of the range, several are rounded off instead of wrapping. */
        sum = sum * 3 / 4;
        if (sum > 20000) sum = 20000 + (sum - 20000) / 4;
        if (sum < -20000) sum = -20000 + (sum + 20000) / 4;
        if (sum > 32000) sum = 32000;
        if (sum < -32000) sum = -32000;
        out[i] = (int16_t)((int64_t)sum * gain >> 16);
    }
    return !!busy;
}
