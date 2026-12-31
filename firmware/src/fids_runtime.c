/* Bluetooth, button and timer glue. Everything shared sits behind one mutex.
 *
 * Never call the Bluetooth stack with that mutex held. The stack holds a lock of its
 * own while it delivers writes to e05_att_write and takes the same lock to send, so
 * the two tasks would wait for each other for ever. tests/runtime_test.c covers this. */
#include "system/includes.h"
#include "app_config.h"
#include "btstack/bluetooth.h"
#include "btstack/le/ble_api.h"
#include "app_ble_spp_api.h"
#include "gpio.h"
#include "gpadc.h"
#include "asm/cpu.h"
#include "system/user_cfg.h"
#include "e05_runtime.h"
#include "fids_runtime.h"
#include "han.h"
#include "proto.h"
#include "power.h"
#include "sound.h"
#include "ui.h"
#include "version.h"

enum { H_NOTIFY = 0x18, H_NOTIFY_CCC = 0x19, H_WRITE = 0x1b };
enum { TX_SIZE = 512, EVENTS = 16, POLL_MS = 10, TOUCH_LOST_MS = 300 };
enum { KEY_NONE, KEY_0R, KEY_1K, KEY_2K, KEY_UNKNOWN };

static OS_MUTEX lock;
static int ready;
static Proto proto;
static uint8_t tx[TX_SIZE];
static unsigned tx_read, tx_write;
static uint16_t connection;
static uint32_t session;                /* changes with every connection */
static uint32_t tuned, linked_at;       /* session whose link timing was requested */
static uint8_t linked, want_refresh, ui_mode_now, lit_now = 1, new_board;
static uint8_t brightness_now, volume_now, set_brightness, set_volume, new_settings;
static void *ble_handle;
static Board board;
static InputEvent events[EVENTS];
static unsigned event_read, event_write;
static uint8_t key_candidate, key_stable, key_armed, key_last, key_level, key_steps, touch_down;
static uint32_t key_since, key_pressed_at, touch_seen;
static uint32_t boards;

static int queue_send(const uint8_t *data, unsigned size)
{
    unsigned i;
    if (size > TX_SIZE - (tx_write - tx_read)) return -1;
    for (i = 0; i < size; i++) tx[tx_write++ % TX_SIZE] = data[i];
    return 0;
}

static void accept_board(const Board *b) { board = *b; new_board = 1; boards++; }
static void accept_settings(uint8_t brightness, uint8_t volume) { set_brightness = brightness; set_volume = volume; new_settings = 1; }

static unsigned diagnostics(uint8_t *out, unsigned size)
{
    uint32_t up = sys_timer_get_ms();
    unsigned i;
    if (size < 34 + POWER_DIAG) return 0;
    memset(out, 0, 24);
    for (i = 0; i < 4; i++) { out[i] = up >> (8 * i); out[4 + i] = boards >> (8 * i); }
    touch_diag(out + 8);
    out[16] = !!(JL_PORTB->IN & (1 << 8));
    out[17] = (gpio_read(IO_PORTC_10) ? 1 : 0) | (gpio_read(IO_PORTC_11) ? 2 : 0);
    out[18] = ui_mode_now;
    out[19] = board.count;
    power_diag(out + 24);
    out[23 + POWER_DIAG] = key_level;
    i = adc_get_value(AD_CH_IO_PC10);
    out[24 + POWER_DIAG] = i; out[25 + POWER_DIAG] = i >> 8;
    out[26 + POWER_DIAG] = key_last;
    out[27 + POWER_DIAG] = lit_now;
    out[28 + POWER_DIAG] = FIDS_VERSION_PATCH;
    out[29 + POWER_DIAG] = brightness_now;
    out[30 + POWER_DIAG] = volume_now;
    out[31 + POWER_DIAG] = (uint8_t)speaker_state();
    i = memory_get_size(P_MEMORY_UNUSED) >> 4;
    out[32 + POWER_DIAG] = i; out[33 + POWER_DIAG] = i >> 8;
    return 34 + POWER_DIAG;
}

static void push_event(uint8_t kind, uint32_t at, int down, int x, int y)
{
    InputEvent *e = &events[event_write % EVENTS];
    if (event_write - event_read >= EVENTS) {
        /* Drop motion before anything else: the newest slot absorbs it. */
        if (down && kind == INPUT_TOUCH) return;
        event_read++;
    }
    *e = (InputEvent){at, (int16_t)x, (int16_t)y, kind, (uint8_t)down};
    event_write++;
}

static void take_touch(uint32_t now, int fresh, int down, int x, int y)
{
    int t;
    if (fresh) {
        if (board.flags & BOARD_SWAP_XY) { t = x; x = y; y = t; }
        if (board.flags & BOARD_FLIP_X) x = 359 - x;
        if (board.flags & BOARD_FLIP_Y) y = 359 - y;
        touch_seen = now;
        if (down || touch_down) push_event(INPUT_TOUCH, now, down, x, y);
        touch_down = (uint8_t)down;
    } else if (touch_down && now - touch_seen > TOUCH_LOST_MS) {
        touch_down = 0;                 /* the lift report was missed */
        push_event(INPUT_TOUCH, touch_seen, 0, 0, 0);
    }
}

/* Both buttons pull PC10 low, each through its own resistor: 0, 1 or 2 kOhm against
 * 10 kOhm. The limits are the ones the OEM computes. The pin itself stays as R2 left it.
 * The background conversions stop while the chip sleeps between two frames, and their
 * last value can be older than the press, so a pressed line is measured here and now.
 * Tried on a real badge: the upper button is the one without a resistor. */
static uint8_t read_key(void)
{
    uint32_t level;
    if (gpio_read(IO_PORTC_10)) return KEY_NONE;
    level = adc_get_value_blocking(AD_CH_IO_PC10);
    if (level > 2389) return KEY_UNKNOWN;       /* not settled, or released in between */
    key_level = (uint8_t)(level >> 4);
    return level <= 186 ? KEY_0R : level <= 527 ? KEY_1K : KEY_2K;
}

static void push_key(uint32_t now, int step)
{
    uint8_t screen = (board.flags & BOARD_SCREEN_KEY) >> 4;
    key_last = key_stable;
    push_event(INPUT_BUTTON, now, step, key_stable == (screen ? screen : KEY_0R) ? BUTTON_SCREEN : BUTTON_NEXT, 0);
}

/* A held button acts after 0.7 s, once more half a second later and then four times a second,
 * which takes the brightness from one end to the other in 3 s. PC10 held for 8 seconds is the
 * R2 rescue reset, so nothing happens any more after four. */
static void poll_button(uint32_t now)
{
    uint8_t key = read_key();
    unsigned next = key_steps < 2 ? 700 + key_steps * 500u : 950 + key_steps * 250u;
    if (key == KEY_UNKNOWN && key_candidate) key = key_candidate;
    if (key != key_candidate) { key_candidate = key; key_since = now; }
    if (!key && !key_stable) key_armed = 1;
    if (key && key == key_stable && key != KEY_UNKNOWN && key_armed && now - key_pressed_at < 4000 &&
        now - key_pressed_at >= next) push_key(now, ++key_steps);
    if (key == key_stable || now - key_since < 40) return;
    if (!key_stable) { key_pressed_at = key_since; key_steps = 0; }
    else if (key) {
        if (key_stable != KEY_UNKNOWN) key_armed = 0;               /* both buttons: ignore them until released */
    }
    else if (key_armed && !key_steps && key_since - key_pressed_at < 4000) push_key(now, 0);
    key_stable = key;
}

static void pump(void *unused)
{
    uint8_t chunk[20];
    unsigned n, i, batch;
    uint32_t now, current, since;
    uint16_t conn;
    void *handle;
    int fresh, down = 0, x = 0, y = 0;
    if (!ready) return;
    power_poll();
    fresh = touch_poll(&down, &x, &y);
    os_mutex_pend(&lock, 0);
    now = sys_timer_get_ms();
    take_touch(now, fresh, down, x, y);
    poll_button(now);
    conn = connection; handle = ble_handle; current = session; since = linked_at;
    os_mutex_post(&lock);

    if (!handle || !multi_att_get_ccc_config(conn, H_NOTIFY_CCC)) return;
    if (tuned != current && now - since > 1500) {
        /* Hosts start with a supervision timeout as short as 0.72 s, which drops a weak
         * link. Ask for 30 to 45 ms and 6 s, within Apple's accessory rules. */
        static struct conn_update_param_t timing = {24, 36, 0, 600};
        tuned = current;
        ble_user_cmd_prepare(BLE_CMD_REQ_CONN_PARAM_UPDATE, 2, conn, &timing);
    }
    for (batch = 0; batch < 4; batch++) {
        os_mutex_pend(&lock, 0);
        n = 0;
        if (session == current) {
            if (want_refresh) { want_refresh = 0; proto_send(&proto, CMD_REFRESH, NULL, 0); }
            n = tx_write - tx_read;
            if (n > sizeof(chunk)) n = sizeof(chunk);
            for (i = 0; i < n; i++) chunk[i] = tx[(tx_read + i) % TX_SIZE];
        }
        os_mutex_post(&lock);
        if (!n || app_ble_att_send_data(handle, H_NOTIFY, chunk, n, ATT_OP_NOTIFY)) return;
        os_mutex_pend(&lock, 0);
        if (session == current) tx_read += n;   /* a new connection starts with an empty queue */
        os_mutex_post(&lock);
    }
}

static int fids_init(void)
{
    os_mutex_create(&lock);
    proto.send = queue_send;
    proto.board = accept_board;
    proto.diag = diagnostics;
    proto.settings = accept_settings;
    proto.characters = (uint16_t)han_count();
    proto_reset(&proto);
    adc_add_sample_ch(AD_CH_IO_PC10);
    ready = 1;
    sys_timer_add(NULL, pump, POLL_MS);
    power_start();
    return 0;
}
late_initcall(fids_init);

static void drop_link(void)
{
    linked = 0; connection = 0; ble_handle = NULL; want_refresh = 0; session++;
    tx_read = tx_write = 0;
    proto_reset(&proto);
}

void e05_connected(uint16_t handle)
{
    if (!ready) return;
    os_mutex_pend(&lock, 0);
    if (!linked) { drop_link(); linked = 1; connection = handle; linked_at = sys_timer_get_ms(); }
    os_mutex_post(&lock);
}
void e05_disconnected(uint16_t handle)
{
    if (!ready) return;
    os_mutex_pend(&lock, 0);
    if (linked && connection == handle) drop_link();
    os_mutex_post(&lock);
}

int e05_is_ccc(uint16_t h) { return h == 0x19 || h == 0x1e || h == 0x21; }

int e05_att_write(void *hdl, uint16_t conn, uint16_t attr, uint16_t mode, uint16_t offset, uint8_t *data, uint16_t size)
{
    if (!e05_is_ccc(attr) && attr != H_WRITE) return 0;
    if (!ready || mode || offset) return 1;
    os_mutex_pend(&lock, 0);
    if (linked && conn == connection) {
        ble_handle = hdl;
        if (attr == H_WRITE) proto_feed(&proto, data, size);
        else if (size == 2 && !data[1] && data[0] <= 1) multi_att_set_ccc_config(conn, attr, data[0]);
    }
    os_mutex_post(&lock);
    return 1;
}

uint16_t e05_att_read(uint16_t conn, uint16_t attr, uint16_t offset, uint8_t *out, uint16_t size)
{
    uint8_t value[2] = {multi_att_get_ccc_config(conn, attr), 0};
    if (!out) return 2;
    if (offset >= 2) return 0;
    if (size > 2 - offset) size = 2 - offset;
    memcpy(out, value + offset, size);
    return size;
}

int fids_take_board(Board *out)
{
    int fresh;
    if (!ready) return 0;
    os_mutex_pend(&lock, 0);
    fresh = new_board;
    if (fresh) { *out = board; new_board = 0; }
    os_mutex_post(&lock);
    return fresh;
}
int fids_take_settings(uint8_t *brightness, uint8_t *volume)
{
    int fresh;
    if (!ready) return 0;
    os_mutex_pend(&lock, 0);
    fresh = new_settings;
    *brightness = set_brightness; *volume = set_volume;
    new_settings = 0;
    os_mutex_post(&lock);
    return fresh;
}
int fids_take_input(InputEvent *out)
{
    int some;
    if (!ready) return 0;
    os_mutex_pend(&lock, 0);
    some = event_read != event_write;
    if (some) *out = events[event_read++ % EVENTS];
    os_mutex_post(&lock);
    return some;
}
int fids_connected(void)
{
    int up;
    if (!ready) return 0;
    os_mutex_pend(&lock, 0);
    up = linked;
    os_mutex_post(&lock);
    return up;
}
void fids_request_refresh(void)
{
    if (!ready) return;
    os_mutex_pend(&lock, 0);
    want_refresh = 1;
    os_mutex_post(&lock);
}
void fids_note_ui(int mode, int lit, int brightness, int volume)
{
    if (!ready) return;
    os_mutex_pend(&lock, 0);
    ui_mode_now = (uint8_t)mode; lit_now = (uint8_t)lit;
    brightness_now = (uint8_t)brightness; volume_now = (uint8_t)volume;
    os_mutex_post(&lock);
}

/* Stable per-unit name from the Bluetooth address, never the address itself. */
const char *fids_name(void)
{
    static char name[10] = "FIDS-0000";
    static const char hex[] = "0123456789ABCDEF";
    const u8 *mac = bt_get_mac_addr();
    unsigned i, h = 0x811c;
    for (i = 0; mac && i < 6; i++) h = ((h ^ mac[i]) * 0x0193u) & 0xffff;
    for (i = 0; i < 4; i++) name[5 + i] = hex[h >> (12 - 4 * i) & 15];
    return name;
}

/* Device Name characteristic. A null buffer asks for the length. */
uint16_t fids_read_name(uint16_t offset, uint8_t *out, uint16_t size)
{
    const char *name = fids_name();
    unsigned n = strlen(name);
    if (!out) return n;
    if (offset >= n) return 0;
    if (size > n - offset) size = n - offset;
    memcpy(out, name + offset, size);
    return size;
}

int fids_adv_data(uint8_t out[31])
{
    /* Flags, then the complete 128-bit service UUID c2e6fd00-e966-1000-8000-bef9c223df6a. */
    static const uint8_t data[] = {2, 1, 6, 17, 7, 0x6a,0xdf,0x23,0xc2,0xf9,0xbe,0,0x80,0,0x10,0x66,0xe9,0,0xfd,0xe6,0xc2};
    memset(out, 0, 31);
    memcpy(out, data, sizeof(data));
    return sizeof(data);
}
int fids_rsp_data(uint8_t out[31])
{
    const char *name = fids_name();
    unsigned n = strlen(name);
    memset(out, 0, 31);
    out[0] = n + 1; out[1] = 9;
    memcpy(out + 2, name, n);
    return n + 2;
}

/* The board has no JieLi resource package: every resource open is refused. */
void *lv_res_fopen(const char *name, const char *mode) { return NULL; }
int lv_res_fget_attrs(void *file, void *attrs) { return -1; }
int lv_res_fclose(void *file) { return -1; }
/* LVGL's own pointer stays idle. Touches reach the UI through fids_take_input. */
void get_touch_x_y_status(int32_t *x, int32_t *y, uint8_t *pressed) { *x = 0; *y = 0; *pressed = 0; }
