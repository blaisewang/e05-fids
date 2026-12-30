/* speaker.c with real threads against a small DAC: it must never stay on, never open for
 * silence, survive a DAC that stops taking samples, and be off before the chip is. */
#include "../src/speaker.c"
#include <assert.h>
#include <stdatomic.h>
#include <unistd.h>

static atomic_int working, analog, opens, heard, stuck, refuse, level, endless, rests;
static const struct dac_platform_data data;
struct audio_dac_hdl dac_hdl = {&data, 1, {{0, 0, 0}}};
int os_sem_create(OS_SEM *s, int n) { pthread_mutex_init(&s->m, NULL); pthread_cond_init(&s->c, NULL); s->n = n; return 0; }
int os_sem_post(OS_SEM *s) { pthread_mutex_lock(&s->m); s->n++; pthread_cond_signal(&s->c); pthread_mutex_unlock(&s->m); return 0; }
int os_sem_pend(OS_SEM *s, int t) { (void)t; pthread_mutex_lock(&s->m); while (!s->n) pthread_cond_wait(&s->c, &s->m); s->n--; pthread_mutex_unlock(&s->m); return 0; }
int os_task_create(void (*task)(void *), void *arg, int prio, int stack, int queue, const char *name)
{ static pthread_t t; (void)arg; (void)prio; (void)stack; (void)queue; (void)name; return pthread_create(&t, NULL, (void *(*)(void *))task, NULL); }
void os_time_dly(int ticks) { rests++; usleep((unsigned)ticks * 500); }       /* 20 times real speed */
u32 rand32(void) { return 7; }
int audio_dac_channel_set_attr(struct audio_dac_channel *c, struct audio_dac_channel_attr *a) { c->attr = *a; return 0; }
int audio_dac_set_sample_rate(struct audio_dac_hdl *d, int rate) { (void)d; assert(rate == SOUND_RATE && !working); return 0; }
int audio_dac_set_volume(struct audio_dac_hdl *d, u8 gain) { (void)d; assert(gain); return 0; }
int audio_dac_start(struct audio_dac_hdl *d) { (void)d; assert(!working && !analog); if (refuse) return -1; analog = 1; opens++; level = 0; return 0; }
void audio_dac_channel_start(void *ch) { assert(ch == &dac_hdl.main_ch && analog && dac_hdl.main_ch.attr.delay_time == QUEUE_MS); working = 1; }
int audio_dac_is_working(struct audio_dac_hdl *d) { (void)d; return working; }
void audio_dac_channel_close(void *ch) { assert(ch == &dac_hdl.main_ch); working = 0; }
int audio_dac_stop(struct audio_dac_hdl *d) { (void)d; working = 0; return 0; }
int audio_dac_close(struct audio_dac_hdl *d) { (void)d; assert(!working); analog = 0; return 0; }
/* Holds 40 ms and drains with time, taking odd amounts like the real one. */
int audio_dac_write(struct audio_dac_hdl *d, void *buf, int len)
{
    static struct timespec last; struct timespec t; int room, i, n;
    (void)d; assert(working && len > 0 && !(len & 1));
    if (stuck) return 0;
    if (endless) { endless++; return len; }
    clock_gettime(CLOCK_MONOTONIC, &t);
    if (!last.tv_sec) last = t;             /* counts from the start of the computer, days overflow */
    n = (int)(((t.tv_sec - last.tv_sec) * 1000000 + (t.tv_nsec - last.tv_nsec) / 1000) * 20 * SOUND_RATE / 1000000 * 2);
    last = t; if (level > n) level -= n; else level = 0;
    room = SOUND_RATE * QUEUE_MS / 1000 * 2 - level; n = len < room ? len : room & ~1;
    for (i = 0; i < n / 2; i++) if (((int16_t *)buf)[i]) heard++;
    level += n;
    return n;
}
static void feed(int frames, int leaves, int volume) { while (frames--) { speaker_feed(leaves, volume); usleep(1650); } }
static int off(int ms) { while (ms-- && (analog || open)) usleep(1000); return !analog && !open; }
int main(void)
{
    int i;
    speaker_feed(5, 30); assert(!opens);                                             /* not started yet */
    speaker_start(); assert(ready && speaker_state() == SPEAKER_UNUSED && dac_hdl.pd);
    feed(30, -1, 30); feed(30, 8, 0); feed(3, -1, 0); assert(!opens && !analog);         /* at rest and muted: never on */
    feed(30, 8, 30); for (i = 0; i < 100 && heard <= 1000; i++) feed(1, 8, 30); assert(analog && heard > 1000 && opens == 1);   /* a busy computer may be late */ feed(2, -1, 30);
    assert(analog && off(200) && speaker_state() == SPEAKER_PLAYED && opens == 1);       /* off by itself */
    for (i = 0; i < 40; i++) { feed(1 + i % 5, 8, 100); feed(1 + i * 7 % 23, -1, 100); }  /* pages in quick succession */
    feed(1, -1, 100); assert(off(200)); i = opens; assert(i > 1);
    feed(5, 0, 30); feed(1, -1, 30); assert(off(200) && opens == i + 1);                  /* opened early, nothing landed */
    stuck = 1; feed(40, 8, 30); assert(off(200) && speaker_state() == SPEAKER_STUCK); feed(1, -1, 30); stuck = 0;
    endless = 1; rests = 0; feed(40, 8, 30); feed(1, -1, 30); assert(off(200) && rests >= endless / 10 && endless < 3000); endless = 0;   /* does not take the processor */
    refuse = 1; feed(5, 8, 30); feed(1, -1, 30); assert(off(200) && speaker_state() == SPEAKER_FAILED); refuse = 0;
    working = 1; feed(5, 8, 30); feed(1, -1, 30); assert(speaker_state() == SPEAKER_BUSY && !open); working = 0;     /* somebody else's sound goes on */
    feed(10, 8, 30); assert(analog && speaker_state() != SPEAKER_STUCK && speaker_stop() && !analog && !open);        /* before power-off, in mid page */
    i = opens; feed(20, 8, 30); assert(opens == i && !analog && speaker_stop());
    printf("PASS: speaker off at rest, muted, after every page, with a stuck or refusing DAC and before power-off, %d openings\n", i);
    return 0;
}
