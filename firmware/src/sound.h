#ifndef FIDS_SOUND_H
#define FIDS_SOUND_H
#include <stdint.h>

/* The rattle of split flaps, mixed from single leaves. Pure C, see tests/sound_test.c. */
enum { SOUND_RATE = 16000, SOUND_BLOCK = 160, SOUND_VOICES = 14, SOUND_HITS = 6 };
typedef struct {
    struct { uint16_t wait, at; uint8_t kind, level; } voice[SOUND_VOICES];    /* level 0 = free */
    uint32_t seed;
} Sound;

/* `leaves` hit their stop during the next frame of 33 ms. */
void sound_leaves(Sound *s, unsigned leaves);
/* Volume in percent. Returns 0 when the block is silent and nothing is waiting. */
int sound_mix(Sound *s, int16_t *out, int samples, int volume);

/* speaker.c. The UI task calls speaker_feed every frame: leaves < 0 means the speaker may sleep. */
void speaker_start(void);
int speaker_stop(void);                 /* for good, before switching off: 1 when the amplifier is off */
void speaker_feed(int leaves, int volume);
enum { SPEAKER_UNUSED, SPEAKER_PLAYED, SPEAKER_BUSY, SPEAKER_FAILED, SPEAKER_STUCK };
int speaker_state(void);
#endif
