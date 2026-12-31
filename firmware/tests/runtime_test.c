/* fids_runtime.c under real concurrency. The Bluetooth stack holds its own lock while
 * it delivers a write, and takes the same lock to send. A runtime that calls the stack
 * with its lock held stops here, exactly as it did on the badge. */
#include "../src/fids_runtime.c"
#include "../src/ui.h"
#include <assert.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

enum { ROUNDS = 150, CONN = 0x50 };
MockPort mock_port = {1 << 8};
static pthread_mutex_t stack = PTHREAD_MUTEX_INITIALIZER, inbox = PTHREAD_MUTEX_INITIALIZER;
static void (*timer)(void *);
static uint8_t got[65536];
static unsigned got_n;
static atomic_int done, ccc, taken, touches, tunings;

u16 sys_timer_add(void *p, void (*f)(void *), u32 ms) { (void)p; (void)ms; timer = f; return 1; }
u32 sys_timer_get_ms(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (u32)(t.tv_sec * 1000 + t.tv_nsec / 1000000); }
int han_count(void) { return 907; }
u32 rand32(void) { static atomic_uint v; return atomic_fetch_add(&v, 2654435761u); }
/* The level on the line. Above 10000 the contact is closed but the converter still sees level - 10000. */
static int line = 4095;
int gpio_read(u32 pin) { return pin == IO_PORTC_10 ? line > 1000 && line < 10000 : 0; }
u32 adc_get_value(u32 ch) { assert(ch == AD_CH_IO_PC10); return 3980; }                    /* a stale background value */
u32 adc_get_value_blocking(u32 ch) { assert(ch == AD_CH_IO_PC10); return (u32)(line >= 10000 ? line - 10000 : line); }
void adc_add_sample_ch(u32 ch) { assert(ch == AD_CH_IO_PC10); }
/* Holds a level for ms, then the next one, and returns the last button event. */
static long long press(const int (*steps)[2], int n, int *held)
{
    static uint32_t t = 1000; InputEvent e; int i, ms; long long got = 0;
    for (i = 0; i < n; i++) for (line = steps[i][0], ms = 0; ms < steps[i][1]; ms += 10) poll_button(t += 10);
    while (fids_take_input(&e)) { assert(e.kind == INPUT_BUTTON); got = got * 10 + e.x; *held = e.down; }
    return got;
}
static void buttons(void)
{
    int h = 0;
    assert(!press((int[][2]){{0, 300}, {4095, 200}}, 2, &h));                       /* already down at start */
    assert(press((int[][2]){{3, 150}, {4095, 200}}, 2, &h) == BUTTON_SCREEN && !h);
    assert(press((int[][2]){{3, 1000}, {4095, 200}}, 2, &h) == BUTTON_SCREEN && h == 1);
    assert(press((int[][2]){{3, 2000}, {4095, 200}}, 2, &h) == BUTTON_SCREEN * 11111 && h == 5);              /* acts while it is down */
    assert(press((int[][2]){{682, 1300}, {4095, 200}}, 2, &h) == BUTTON_NEXT * 11 && h == 2);
    assert(!press((int[][2]){{13980, 5000}, {4095, 200}}, 2, &h));                                              /* never without a reading */
    assert(press((int[][2]){{372, 150}, {4095, 200}}, 2, &h) == BUTTON_NEXT && !h);
    assert(press((int[][2]){{682, 150}, {4095, 200}}, 2, &h) == BUTTON_NEXT);
    assert(press((int[][2]){{600, 20}, {372, 150}, {4095, 200}}, 3, &h) == BUTTON_NEXT);  /* contact bounce */
    assert(!press((int[][2]){{372, 30}, {4095, 200}}, 2, &h));
    assert(press((int[][2]){{682, 60}, {4095, 200}}, 2, &h) == BUTTON_NEXT && key_level == 682 >> 4);      /* a quick tap */
    assert(press((int[][2]){{13980, 20}, {682, 60}, {4095, 200}}, 3, &h) == BUTTON_NEXT);                  /* converter late */
    assert(press((int[][2]){{13980, 100}, {682, 60}, {4095, 200}}, 3, &h) == BUTTON_NEXT);
    assert(press((int[][2]){{682, 100}, {13980, 60}, {4095, 200}}, 3, &h) == BUTTON_NEXT);                 /* or early */
    assert(press((int[][2]){{13980, 150}, {4095, 200}}, 2, &h) == BUTTON_NEXT);                                /* no reading at all */
    assert(press((int[][2]){{682, 70}, {4095, 80}, {682, 70}, {4095, 200}}, 4, &h) == BUTTON_NEXT * 11);   /* twice */
    assert(!press((int[][2]){{372, 150}, {0, 150}, {4095, 200}}, 3, &h));           /* both buttons */
    assert(press((int[][2]){{3, 3300}, {4095, 200}}, 2, &h) && h == BUTTON_HELD_OFF - 1); assert(press((int[][2]){{3, 3550}, {4095, 200}}, 2, &h) && h == BUTTON_HELD_OFF);   /* half a second after the brightest step, 4 s before the reset */
    assert(press((int[][2]){{372, 9000}, {4095, 200}}, 2, &h) == 1111111111111 && h == 13);  /* on the way to the rescue reset: over after 4 s */
    assert(press((int[][2]){{0, 70}, {4095, 80}, {0, 70}, {4095, 200}}, 4, &h) == BUTTON_SCREEN * 11);
    board.flags = KEY_2K << 4; assert(press((int[][2]){{0, 150}, {4095, 200}, {682, 150}, {4095, 200}}, 4, &h) == BUTTON_NEXT * 10 + BUTTON_SCREEN);
    board.flags = 0;
}
const u8 *bt_get_mac_addr(void) { return (const u8 *)"\1\2\3\4\5\6"; }
u16 multi_att_get_ccc_config(u16 c, u16 a) { (void)c; (void)a; return (u16)ccc; }
void multi_att_set_ccc_config(u16 c, u16 a, u16 v) { (void)c; (void)a; ccc = v; }
int app_ble_att_send_data(void *h, u16 a, u8 *d, u16 n, int op)
{
    (void)h; (void)a; (void)op;
    pthread_mutex_lock(&stack);
    usleep(20);
    pthread_mutex_lock(&inbox);
    assert(got_n + n <= sizeof(got));
    memcpy(got + got_n, d, n); got_n += n;
    pthread_mutex_unlock(&inbox);
    pthread_mutex_unlock(&stack);
    return 0;
}
int ble_user_cmd_prepare(int cmd, int count, ...) { assert(cmd == BLE_CMD_REQ_CONN_PARAM_UPDATE && count == 2); pthread_mutex_lock(&stack); tunings++; pthread_mutex_unlock(&stack); return 0; }
void touch_diag(uint8_t out[8]) { memset(out, 0, 8); }
void power_start(void) {}
void power_poll(void) {}
int speaker_state(void) { return 1; }
void power_diag(uint8_t out[POWER_DIAG]) { memset(out, 0xa5, POWER_DIAG); }
int touch_poll(int *down, int *x, int *y) { static int n; *x = 10; *y = 20; *down = ++n >> 3 & 1; return !(n & 7); }

static void *timer_task(void *u) { while (!done) { timer(u); usleep(60); } return NULL; }
static void *ui_task(void *u)
{
    static Board b; InputEvent e;
    (void)u;
    while (!done) { uint8_t l, v; if (fids_take_settings(&l, &v)) { assert(l == 60 && v == 30); fids_note_ui(1, 1, l, v); } if (fids_take_board(&b)) taken++; while (fids_take_input(&e)) touches++; fids_connected(); usleep(90); }
    return NULL;
}
static void write_attr(uint16_t attr, uint8_t *d, unsigned n)
{
    pthread_mutex_lock(&stack);         /* delivery context of the stack */
    e05_att_write((void *)1, CONN, attr, 0, 0, d, (uint16_t)n);
    pthread_mutex_unlock(&stack);
}
static void frame(uint8_t cmd, const uint8_t *d, unsigned n)
{
    uint8_t f[FRAME_MAX] = {0x9e, 0, 0, cmd, (uint8_t)n, (uint8_t)(n >> 8)}; unsigned i;
    if (n) memcpy(f + 6, d, n);
    for (i = 2; i < n + 6; i++) f[1] += f[i];
    write_attr(H_WRITE, f, n + 6);
}
static void reply(uint8_t cmd, uint8_t *body, unsigned size)
{
    unsigned ok = 0;
    while (!ok) {
        usleep(50);
        pthread_mutex_lock(&inbox);
        if (got_n >= size + 6) {
            assert(got[0] == 0x9e && got[3] == cmd && got[4] == size);
            memcpy(body, got + 6, size);
            got_n -= size + 6; memmove(got, got + size + 6, got_n); ok = 1;
        }
        pthread_mutex_unlock(&inbox);
    }
}
static void stuck(int s) { static const char m[] = "FAIL: deadlock between the runtime and the Bluetooth stack\n"; (void)s; (void)!write(2, m, sizeof(m) - 1); _exit(1); }

int main(void)
{
    static uint8_t b[BOARD_BYTES]; uint8_t on[2] = {1, 0}, r[5], d[240]; pthread_t t, u; unsigned i, at, k;
    signal(SIGALRM, stuck); alarm(15);
    mock_init(); buttons();
    { uint8_t n[16]; assert(fids_read_name(0, NULL, 0) == 9 && fids_read_name(0, n, 16) == 9 && !memcmp(n, "FIDS-", 5) && fids_read_name(5, n, 2) == 2 && fids_read_name(9, n, 16) == 0); }
    pthread_create(&t, NULL, timer_task, NULL); pthread_create(&u, NULL, ui_task, NULL);
    b[0] = 'F'; b[1] = '1'; b[2] = 1; b[8] = 12; b[10] = BOARD_FLIGHTS; b[11] = BOARD_RECORD;
    for (i = 0; i < ROUNDS; i++) {
        uint32_t crc;
        if (i % 10 == 0) {              /* reconnect now and then, with replies possibly in flight */
            pthread_mutex_lock(&stack); e05_disconnected(CONN); e05_connected(CONN); pthread_mutex_unlock(&stack);
            write_attr(H_NOTIFY_CCC, on, 2);
            frame(CMD_HELLO, NULL, 0); reply(CMD_HELLO, r, 5); assert((r[3] | r[4] << 8) == 907 && r[0] == 2 && r[1] == BOARD_FLIGHTS && r[2] == (FEATURE_SETTINGS | FEATURE_CHINESE | FEATURE_STOP | FEATURE_LONG));
            d[0] = 60; d[1] = 30; frame(CMD_SETTINGS, d, 2); reply(CMD_SETTINGS, r, 1); assert(r[0] == RC_OK);
            frame(CMD_DIAG, NULL, 0); reply(CMD_DIAG, d, 34 + POWER_DIAG); assert((d[32 + POWER_DIAG] | d[33 + POWER_DIAG] << 8) == 60 * 64); assert(d[28 + POWER_DIAG] == FIDS_VERSION_PATCH && d[31 + POWER_DIAG] == 1); assert(d[24] == 0xa5 && d[22 + POWER_DIAG] == 0xa5 && d[23 + POWER_DIAG] == key_level && d[24 + POWER_DIAG] == (3980 & 255) && d[25 + POWER_DIAG] == 3980 >> 8);
        }
        d[0] = sizeof(b) & 255; d[1] = sizeof(b) >> 8; frame(CMD_BEGIN, d, 2);
        for (at = 0; at < sizeof(b); at += k) { k = sizeof(b) - at < 236 ? sizeof(b) - at : 236; d[0] = (uint8_t)at; d[1] = (uint8_t)(at >> 8); memcpy(d + 2, b + at, k); frame(CMD_DATA, d, k + 2); }
        crc = proto_crc32(b, sizeof(b)); for (k = 0; k < 4; k++) d[k] = (uint8_t)(crc >> 8 * k);
        frame(CMD_COMMIT, d, 4);
        reply(CMD_BEGIN, r, 1); assert(r[0] == RC_OK);
        reply(CMD_COMMIT, r, 1); assert(r[0] == RC_OK);
    }
    usleep(1700000); done = 1;                 /* long enough for the link timing request */ pthread_join(t, NULL); pthread_join(u, NULL);
    if (boards != ROUNDS || !taken || !touches || tunings != 1) { printf("FAIL: boards %u, shown %d, touch events %d, timing requests %d\n", (unsigned)boards, (int)taken, (int)touches, (int)tunings); return 1; }
    printf("PASS: %d uploads against a locking Bluetooth stack, %d boards shown, %d touch events, two buttons on one pin\n", ROUNDS, (int)taken, (int)touches);
    return 0;
}
