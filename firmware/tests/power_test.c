/* The way off, with power.c, safety.c and fuel.c as they are in the firmware. The badge may only
 * switch off when something can switch it on again, and must restart if the way off gets stuck. */
#include <assert.h>
#include <setjmp.h>
#include <stdio.h>
static int tick_of_release;
#include "../src/power.c"
#include "../src/safety.c"
#undef count
#include "../src/fuel.c"

enum { RUNS, RESET, OFF };
u8 p33[256];
__typeof__(app_var) app_var;
static jmp_buf end;
static int ticks, usb, usb_at, bounce, speaker, panel, armed, enabled, pinr, breaks, lost, posted;
static void (*tick)(void *);
void cpu_reset(void) { longjmp(end, RESET); }
void power_set_soft_poweroff(void) { longjmp(end, OFF); }
void os_time_dly(int n) { while (n--) { ticks++; if (usb_at && ticks >= usb_at) usb = 1; } }
int gpio_read(u32 pin) { assert(pin == IO_PORTC_10); return ticks < tick_of_release ? 0 : ticks < tick_of_release + bounce ? ticks & 1 : 1; }
int gpio_set_mode(int port, u32 pin, int mode) { assert(!port && pin == 1 << 5); panel = mode; return 0; }
void power_gate_open_drain_output(u32 pin, int level) { assert(pin == IO_LCD_PG && level == 1); }
void charge_check_and_set_pinr(int level) { pinr = level; }
int speaker_stop(void) { return speaker; }
void p33_io_wakeup_port_init(const struct _p33_io_wakeup_config *c)
{
    assert(c->gpio == 42 && c->pullup_down_mode == 0x11 && c->filter == 0 && c->edge == FALLING_EDGE && c->callback);
    assert(gpio_read(IO_PORTC_10) || ticks >= RELEASE_TICKS); armed = 1;
    if (breaks) p33[0xc0] = 7;
}
void p33_io_wakeup_enable(u32 gpio, u32 on) { assert(gpio == 42 && on == 1 && armed); enabled = 1; }
int LVCMP_DET_GET(void) { return usb; }
int LDO5V_DET_GET(void) { return usb; }
int IS_CHARGE_EN(void) { return usb; }
int is_reset_source(int s) { return s == 6; }
int app_in_mode(int m) { (void)m; return 0; }
u8 get_charge_full_flag(void) { return 0; }
u8 idle_sub_mode_get(void) { return 0; }
void charge_event_to_user(u8 e) { (void)e; }
int app_send_message2(int m, int a, int b) { (void)m; (void)a; (void)b; return 0; }
u32 sys_timer_get_ms(void) { return 1000; }
u32 adc_get_voltage(u32 ch) { return ch ? 0 : 1000; }
u16 usr_timer_add(void *p, void (*f)(void *), u32 ms, u8 prio) { (void)p; (void)prio; assert(ms == 1000); tick = f; return 1; }
int os_taskq_post_type(const char *task, int type, int n, int *m)
{ assert(!strcmp(task, "app_core") && type == Q_CALLBACK && n == 2 && m[0] == (int)(intptr_t)leave && !m[1]); posted++; return lost; }
void sys_enter_soft_poweroff(enum poweroff_reason r) { assert(r == POWEROFF_NORMAL); app_var.goto_poweroff_flag = 1; }

static int off(int hand, int held, int bounces, int plug_at)
{
    static int how;
    ticks = armed = enabled = usb = 0; pinr = panel = -1; tick_of_release = held; bounce = bounces; usb_at = plug_at;
    by_hand = (u8)hand; p33[0x80] = 0x33; if (!breaks) p33[0xc0] = 34;
    if ((how = setjmp(end))) return how;
    fids_power_off();
    return RUNS;
}
int main(void)
{
    static int i, r;
    speaker = 1;
    assert(off(0, 0, 0, 0) == OFF && !armed && pinr == 1 && panel == PORT_OUTPUT_HIGH);          /* empty: only USB starts it */
    assert(off(1, 0, 0, 0) == OFF && enabled && pinr == 1 && panel == PORT_OUTPUT_HIGH);         /* by hand: a button does too */
    assert(off(1, 150, 9, 0) == OFF && enabled && ticks >= 160 && ticks < 200);                  /* waits for the finger */
    assert(off(1, 100000, 0, 0) == OFF && enabled && ticks < 600);                               /* a jammed button does not keep it on */
    assert(off(1, 0, 0, 5) == RESET && !armed); assert(off(1, 300, 0, 200) == RESET);             /* USB arrives on the way */
    speaker = 0; assert(off(1, 0, 0, 0) == RESET && !armed); speaker = 1;
    breaks = 1; assert(off(1, 0, 0, 0) == RESET); assert(off(1, 0, 0, 0) == RESET); breaks = 0;    /* the rescue key would be gone */
    p33[0x80] = 0; by_hand = 0;
    power_start(); assert(tick);
    for (r = 0; r < 2; r++) {
        by_hand = app_var.goto_poweroff_flag = 0; usb = 0; memset(&safety, 0, sizeof(safety)); lost = r;
        for (i = 0; i < 100; i++) { app_beats++; timer_beats++; ui_beats++; if (setjmp(end)) assert(0); tick(NULL); }
        power_switch_off(); assert(posted == r + 1 && by_hand); if (!r) leave();                   /* the message may get lost */
        i = 0;
        if (!setjmp(end)) for (; i < 60; i++) { app_beats++; timer_beats++; ui_beats++; tick(NULL); }
        assert(i >= 12 && i <= SAFE_CLOSING_S);                                                    /* stuck: restarts instead of staying dark */
    }
    puts("PASS: off only with a way back, release of the button, USB on the way, jammed button, lost message");
    return 0;
}
