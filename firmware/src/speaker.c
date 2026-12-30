/* Plays the flap sounds on the built-in class-D amplifier, in a task of its own so that the
 * picture never waits for it. The amplifier runs only while leaves are moving: it keeps the
 * chip awake and would drain the battery. Nothing here touches flash or the SDK's volume store. */
#include "system/includes.h"
#include "app_config.h"
#include "media/includes.h"
#include "asm/dac.h"
#include "sound.h"

/* Quiet blocks of 10 ms before the amplifier goes off, and waits before giving up. */
enum { TAIL = 40, PATIENCE = 50, QUEUE_MS = 40, GREEDY = 8 };
extern struct audio_dac_hdl dac_hdl;

static OS_SEM wake;
static volatile uint8_t ready, wanted, loudness, state, open;
static volatile uint32_t fed;           /* written by the UI task only */
static Sound sound;
static int16_t block[SOUND_BLOCK];

int speaker_state(void) { return state; }

void speaker_feed(int leaves, int volume)
{
    int start = leaves >= 0 && volume > 0;
    if (!ready) return;
    loudness = (uint8_t)volume;
    if (leaves > 0) fed += (uint32_t)leaves;
    if (start && !wanted) { wanted = 1; os_sem_post(&wake); }
    wanted = (uint8_t)start;
}

static int amplifier_on(void)
{
    if (!dac_hdl.pd || dac_hdl.pd->bit_width || dac_hdl.channel != 1) return SPEAKER_FAILED;
    if (audio_dac_is_working(&dac_hdl)) return SPEAKER_BUSY;
    /* Without a limit the library queues 150 ms and the sound falls behind the picture. */
    if (audio_dac_channel_set_attr(&dac_hdl.main_ch, &(struct audio_dac_channel_attr){WRITE_MODE_BLOCK, QUEUE_MS, 8}) < 0 ||
        audio_dac_set_sample_rate(&dac_hdl, SOUND_RATE) < 0 || audio_dac_set_volume(&dac_hdl, 16) < 0 ||
        audio_dac_start(&dac_hdl) < 0) return SPEAKER_FAILED;
    audio_dac_channel_start(&dac_hdl.main_ch);
    return SPEAKER_PLAYED;
}

/* The library's own delayed switch-off waits for a quiet Bluetooth, so ask for it now. */
static void amplifier_off(void)
{
    audio_dac_channel_close(&dac_hdl.main_ch);
    audio_dac_stop(&dac_hdl);
    audio_dac_close(&dac_hdl);
}

/* The queue holds four blocks. A library that swallows many more without a pause is not playing
 * them, and this task would keep the picture from moving: rest now and then in any case. */
static int write_block(void)
{
    static uint8_t greedy;
    uint8_t *p = (uint8_t *)block;
    int left = sizeof(block), waits = 0, n;
    if (++greedy > GREEDY) { greedy = 0; os_time_dly(1); }
    while (left) {
        n = audio_dac_write(&dac_hdl, p, left);
        if (n < 0 || n > left) return 0;
        p += n; left -= n;
        if (n) waits = 0;
        else if (++waits > PATIENCE) return 0;
        if (left) { greedy = 0; os_time_dly(1); }
    }
    return 1;
}

static void speaker_task(void *unused)
{
    uint32_t heard = 0, now;
    int quiet, result;
    for (;;) {
        os_sem_pend(&wake, 0);
        open = 1;
        if (!wanted || !ready) { open = 0; continue; }     /* over before it started */
        heard = fed;
        memset(sound.voice, 0, sizeof(sound.voice));
        result = amplifier_on();
        for (quiet = 0; result == SPEAKER_PLAYED && quiet < TAIL && ready; ) {
            now = fed;
            if (now != heard) sound_leaves(&sound, now - heard);
            heard = now;
            quiet = sound_mix(&sound, block, SOUND_BLOCK, loudness) || wanted ? 0 : quiet + 1;
            if (!write_block()) result = SPEAKER_STUCK;
        }
        if (result == SPEAKER_PLAYED || result == SPEAKER_STUCK) amplifier_off();
        state = (uint8_t)result;
        open = 0;
    }
}

/* Before switching the chip off. The library plays from the memory in which the SDK keeps its
 * sleep and power-off data, so the amplifier has to give it back first. Returns 0 if it does not. */
int speaker_stop(void)
{
    int i;
    ready = 0;
    for (i = 0; i < 100 && open; i++) os_time_dly(1);
    return !open;
}

void speaker_start(void)
{
    sound.seed = rand32() | 1;
    os_sem_create(&wake, 0);
    /* Between the Bluetooth controller (24) and the SDK's own audio tasks (26), so a repaint in
     * the UI task (23) leaves no gaps. A block of 10 ms takes a small part of a millisecond. */
    ready = !os_task_create(speaker_task, NULL, 25, 768, 0, "flaps");
}
