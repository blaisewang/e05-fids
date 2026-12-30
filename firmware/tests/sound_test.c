/* The flap sound: bounds, loudness steps, silence, and a WAV of a page turn to listen to.
 * usage: sound_test [OUT.wav [VOLUME]] */
#include "../src/ui.c"
#undef INK
#include "../src/sound.c"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
static double level(int leaves, int volume)
{
    Sound s = {.seed = 5}; int16_t b[SOUND_BLOCK]; double e = 0; int i, k, n = 0;
    for (k = 0; k < 330; k++) {
        if (k % 3 == 0) sound_leaves(&s, (unsigned)leaves);
        sound_mix(&s, b, SOUND_BLOCK, volume);
        for (i = 0; i < SOUND_BLOCK; i++, n++) { assert(abs(b[i]) <= 32000); e += (double)b[i] * b[i]; }
    }
    return 20 * log10(sqrt(e / n) / 32768 + 1e-9);
}
static void le(FILE *f, uint32_t v, int n) { while (n--) { fputc((int)(v & 255), f); v >>= 8; } }
/* What the speaker plays: a page, then a flight, then back, one after the other. */
static void wav(const char *path, int volume)
{
    static Board b; static int16_t pcm[SOUND_RATE * 8]; UiRect d[UI_DIRTY_MAX]; Sound s = {.seed = 3};
    uint32_t now = 0; int k, at = 0, next = 0, n;
    b.count = 20; b.page_seconds = 600; b.stale_seconds = 900; b.screen_seconds = 60;
    for (k = 0; k < 20; k++) { Flight *f = &b.flights[k]; f->sched = 7200 + (uint32_t)k * 600; snprintf(f->number, 9, "CX%d", 100 + k * 37); strcpy(f->dest, k % 2 ? "NRT" : "SFO"); snprintf(f->gate, 6, "%d", k * 9 + 3); strcpy(f->city, k % 2 ? "Tokyo Narita" : "San Francisco"); }
    ui_init("FIDS-0000", 3); ui_power(64, 0, 0); ui_board(&b, 0);
    for (; at < SOUND_RATE * 8; at += SOUND_BLOCK) {
        if (at * 1000LL / SOUND_RATE >= next) {
            now += 33; next += 33;
            if (next == 33 * 61) turn_page(1, 60000);
            if (next == 33 * 121) open_flight(9);
            if (next == 33 * 181) close_flight();
            ui_tick(now, d);
            if ((n = ui_leaves()) > 0) sound_leaves(&s, (unsigned)n);
        }
        sound_mix(&s, pcm + at, SOUND_BLOCK, volume);
    }
    FILE *f = fopen(path, "wb"); assert(f);
    fputs("RIFF", f); le(f, 36 + sizeof(pcm), 4); fputs("WAVEfmt ", f); le(f, 16, 4); le(f, 1, 2); le(f, 1, 2);
    le(f, SOUND_RATE, 4); le(f, SOUND_RATE * 2, 4); le(f, 2, 2); le(f, 16, 2); fputs("data", f); le(f, sizeof(pcm), 4);
    fwrite(pcm, 1, sizeof(pcm), f); fclose(f);
}
int main(int argc, char **argv)
{
    Sound s = {.seed = 1}; int16_t b[SOUND_BLOCK]; int i, k; double last = -200, v;
    assert(!sound_mix(&s, b, SOUND_BLOCK, 100)); for (i = 0; i < SOUND_BLOCK; i++) assert(!b[i]);   /* nothing fed, nothing heard */
    sound_leaves(&s, 1); for (k = 0; sound_mix(&s, b, SOUND_BLOCK, 100); k++) assert(k < 10);        /* one leaf: over within 60 ms */
    for (k = 0; k < SOUND_VOICES; k++) assert(!s.voice[k].level);
    for (k = 0; k < 200; k++) sound_leaves(&s, 1000);                                               /* more than there are voices */
    for (k = 0; sound_mix(&s, b, SOUND_BLOCK, 100); k++) assert(k < 10);
    assert(level(20, 0) < -170);
    for (k = 10; k <= 100; k += 10) { v = level(20, k); assert(v > last + 1.4 && v < last + (k < 30 ? 200 : 5)); last = v; }  /* every step is audible */
    assert(fabs(level(20, 100) - level(20, 30) - 15.4) < 0.5);
    assert(level(20, 100) > level(2, 100) + 2 && level(20, 100) > -20);
    if (argc > 1) wav(argv[1], argc > 2 ? atoi(argv[2]) : 100);
    printf("PASS: flap sound within bounds, silence, ten volume steps, a busy page at 100 %% is %.0f dB, at 30 %% %.0f dB\n", level(12, 100), level(12, 30));
    return 0;
}
