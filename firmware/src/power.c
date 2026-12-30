/* Battery, charging and hang safety.
 *
 * The SDK driver charges with the values recovered from the original firmware, see
 * prepare.py. This file adds what keeps a badge recoverable:
 *  - the LCD controller sleeps before the chip switches off, or it would drain the cell,
 *  - inserting USB always wakes the chip, by edge or by the 2 s hardware reset,
 *  - a badge switched off by hand also starts at a press of either button,
 *  - a flat badge on USB charges first and then starts by itself,
 *  - charging ends after 6 hours even if the driver never sees the current drop,
 *  - a task that stops responding restarts the badge. The watchdog alone only sees a
 *    busy CPU, not tasks waiting for each other.
 * PC10's long press reset belongs to the R2 rescue area and is only read here. The wake input
 * for the buttons shares that pin and its first channel, as in the original firmware. */
#include "system/includes.h"
#include "app_config.h"
#include "app_main.h"
#include "app_msg.h"
#include "app_mode_manager/app_mode_manager.h"
#include "app_charge.h"
#include "gpio.h"
#include "gpadc.h"
#include "asm/charge.h"
#include "asm/power_interface.h"
#include "asm/power/power_gate.h"
#include "idle.h"
#include "poweroff.h"
#include "fuel.h"
#include "power.h"
#include "sound.h"
#include "safety.h"
#include "version.h"

/* A wrong value here can damage the cell or stop the chip, so it must not compile. */
_Static_assert(TCFG_CHARGE_ENABLE == 1, "charging must be on");
_Static_assert(TCFG_LOWPOWER_POWER_SEL == PWR_LDO15, "the OEM never uses the DCDC on this board");
_Static_assert(TCFG_CHARGE_FULL_V == CHARGE_FULL_V_4200_4P2V, "4.20 V cell, the OEM uses 4.22 V");
_Static_assert(TCFG_CHARGE_MA == CHARGE_mA_200 && TCFG_CHARGE_TRICKLE_MA == CHARGE_mA_20 && TCFG_CHARGE_FULL_MA == 20, "OEM currents");
_Static_assert(TCFG_CHARGE_POWERON_ENABLE == 1 && TCFG_CHARGE_OFF_POWERON_EN == 1, "charge while running");
_Static_assert(TCFG_POWER_OFF_VOLTAGE == 3500, "keep a reserve for the rescue mode");

/* package.py looks for this in a release, so a build without charging cannot go out again. */
#define TEXT(x) #x
#define VERSION(a, b, c) TEXT(a) "." TEXT(b) "." TEXT(c)
const char fids_build[] __attribute__((used)) =
    "E05-FIDS " VERSION(FIDS_VERSION_MAJOR, FIDS_VERSION_MINOR, FIDS_VERSION_PATCH) " charges to 4200 mV";

enum { APP_PING_MS = 5000, RELEASE_TICKS = 500 };
extern u8 get_charge_full_flag(void);
extern u8 idle_sub_mode_get(void);
extern void charge_event_to_user(u8 event);

static volatile uint32_t ui_beats, timer_beats, app_beats;
static volatile uint8_t want, by_hand;
static uint32_t pinged;
static Safety safety;
static Fuel fuel;
static volatile uint8_t percent = FUEL_UNKNOWN;

static u16 battery_mv(void) { return adc_get_voltage(AD_CH_PMU_VBAT) * AD_CH_PMU_VBAT_DIV; }
static int holding(void) { return app_in_mode(APP_MODE_IDLE) && idle_sub_mode_get() == IDLE_MODE_CHARGE; }

/* Interrupt context, once a second. Restarting is safe at any time: nothing is stored. */
static void second(void *unused)
{
    SafetyInput in = {ui_beats, timer_beats, app_beats, battery_mv(), LVCMP_DET_GET(), holding(), app_var.goto_poweroff_flag || by_hand, IS_CHARGE_EN()};
    int action = safety_step(&safety, &in);
    if (action == SAFE_RESTART) cpu_reset();
    if (action != SAFE_OK) want = action;
    percent = fuel_step(&fuel, in.mv, in.charging, in.powered && get_charge_full_flag());
}

static void app_alive(void) { app_beats++; }

void power_poll(void)
{
    uint32_t now = sys_timer_get_ms();
    timer_beats++;
    if (!pinged || now - pinged >= APP_PING_MS) {
        int call[2] = {(int)app_alive, 0};
        pinged = now | 1;
        os_taskq_post_type("app_core", Q_CALLBACK, 2, call);
    }
    if (want == SAFE_START) {
        want = SAFE_OK;
        app_send_message2(APP_MSG_GOTO_MODE, APP_MODE_POWERON, 0);
    } else if (want == SAFE_OFF) {
        want = SAFE_OK;
        fids_power_off();
    } else if (want == SAFE_FULL) {
        want = SAFE_OK;
        charge_event_to_user(CHARGE_EVENT_CHARGE_FULL);  /* stops, then recharges below 4.0 V */
    }
}

void power_ui_beat(void) { ui_beats++; }

void power_start(void) { usr_timer_add(NULL, second, 1000, 1); }

void power_view(int *level, int *state, int *hold)
{
    *level = percent;
    *state = !LVCMP_DET_GET() ? POWER_BATTERY : get_charge_full_flag() ? POWER_FULL : IS_CHARGE_EN() ? POWER_CHARGING : POWER_BATTERY;
    *hold = holding();
}

void power_diag(uint8_t out[POWER_DIAG])
{
    u16 mv = battery_mv(), sense = adc_get_voltage(AD_CH_PMU_PROGI);
    u8 charger = P33_CON_GET(P3_CHG_CON0);
    int i;
    memset(out, 0, POWER_DIAG);
    out[0] = mv; out[1] = mv >> 8;
    out[2] = percent;
    out[3] = (LVCMP_DET_GET() ? 1 : 0) | (charger & 1 ? 2 : 0) | (get_charge_full_flag() ? 4 : 0)
           | (holding() ? 8 : 0) | (LDO5V_DET_GET() ? 16 : 0) | (charger & 8 ? 32 : 0);
    for (i = 0; i < 32; i++) if (is_reset_source(i)) out[4 + i / 8] |= 1 << i % 8;
    out[8] = sense; out[9] = sense >> 8;
    /* The R2 long press reset as the hardware sees it now: 0x33 on input 34 is armed. */
    out[10] = P33_CON_GET(P33_ACCESS(0x80));
    out[11] = P33_CON_GET(P33_ACCESS(0xc0));
    out[12] = P33_CON_GET(P3_PINR_CON1);
    out[13] = FIDS_VERSION_MAJOR; out[14] = FIDS_VERSION_MINOR;
}

/* Backlight off, then a hardware reset: the controller comes up in sleep mode with its
 * display off. Works without the display bus, which another task may be using. */
static void panel_sleep(void)
{
    power_gate_open_drain_output(IO_LCD_PG, 1);
    gpio_set_mode(IO_PORT_SPILT(IO_PORTA_05), PORT_OUTPUT_LOW);
    os_time_dly(2);
    gpio_set_mode(IO_PORT_SPILT(IO_PORTA_05), PORT_OUTPUT_HIGH);
    os_time_dly(15);
}

/* The same way off as with an empty battery: Bluetooth first, then the idle mode, which ends in
 * fids_power_off. If anything on that way gets stuck, the badge restarts after SAFE_CLOSING_S. */
static void leave(void) { sys_enter_soft_poweroff(POWEROFF_NORMAL); }
void power_switch_off(void)
{
    int call[2] = {(int)leave, 0};
    by_hand = 1;
    os_taskq_post_type("app_core", Q_CALLBACK, 2, call);
}

static int rescue_armed(void) { return P33_CON_GET(P33_ACCESS(0x80)) == 0x33 && P33_CON_GET(P33_ACCESS(0xc0)) == 34; }

/* Values of the original firmware: internal pull-up, falling edge, no filter. The library sees
 * that the long press reset uses the same pin and shares its input without changing it. */
static void woken(P33_IO_WKUP_EDGE edge) {}
static int arm_buttons(void)
{
    static const struct _p33_io_wakeup_config buttons = {
        .gpio = IO_PORTC_10, .pullup_down_mode = PORT_INPUT_PULLUP_10K, .filter = PORT_FLT_DISABLE,
        .edge = FALLING_EDGE, .callback = woken};
    int armed = rescue_armed();
    p33_io_wakeup_port_init(&buttons);
    p33_io_wakeup_enable(IO_PORTC_10, 1);
    return armed && rescue_armed();
}

/* A button that is still down, or bounces when let go, would start the badge again at once. */
static void wait_for_release(void)
{
    int up = 0, i;
    for (i = 0; i < RELEASE_TICKS && up < 10; i++) {
        up = gpio_read(IO_PORTC_10) ? up + 1 : 0;
        os_time_dly(1);
    }
}

void fids_power_off(void)
{
    if (!speaker_stop()) cpu_reset();
    panel_sleep();
    if (by_hand) wait_for_release();
    if (LVCMP_DET_GET()) cpu_reset();   /* USB arrived meanwhile: restart and charge */
    /* A change of the USB input that lasts 2 s resets the chip, even if the wake edge is missed. */
    charge_check_and_set_pinr(!LDO5V_DET_GET());
    if (by_hand && !arm_buttons()) cpu_reset();     /* never go off without a way back */
    power_set_soft_poweroff();
    cpu_reset();
}
