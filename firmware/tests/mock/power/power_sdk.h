/* Just enough of the SDK to run power.c on the Mac. */
#ifndef POWER_SDK_H
#define POWER_SDK_H
#include <stdint.h>
#include <string.h>
typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32;
enum { TCFG_CHARGE_ENABLE = 1, PWR_LDO15 = 1, TCFG_LOWPOWER_POWER_SEL = PWR_LDO15, CHARGE_FULL_V_4200_4P2V = 8, TCFG_CHARGE_FULL_V = 8,
       CHARGE_mA_200 = 3, TCFG_CHARGE_MA = 3, CHARGE_mA_20 = 1, TCFG_CHARGE_TRICKLE_MA = 1, TCFG_CHARGE_FULL_MA = 20,
       TCFG_CHARGE_POWERON_ENABLE = 1, TCFG_CHARGE_OFF_POWERON_EN = 1, TCFG_POWER_OFF_VOLTAGE = 3500 };
enum { AD_CH_PMU_VBAT, AD_CH_PMU_VBAT_DIV = 4, AD_CH_PMU_PROGI = 1 };
enum { APP_MODE_IDLE = 1, APP_MODE_POWERON, IDLE_MODE_CHARGE = 3, APP_MSG_GOTO_MODE = 9, CHARGE_EVENT_CHARGE_FULL = 2, Q_CALLBACK = 5 };
enum { IO_LCD_PG = 231, IO_PORTA_05 = 5, IO_PORTC_10 = 42, PORT_OUTPUT_LOW = 0, PORT_OUTPUT_HIGH = 1, PORT_INPUT_PULLUP_10K = 0x11 };
#define IO_PORT_SPILT(io) (io) / 16, 1 << (io) % 16
#define P33_ACCESS(x) (x)
#define P3_CHG_CON0 0x10
#define P3_PINR_CON1 0x81
#define P33_CON_GET(r) p33[r]
extern u8 p33[256];
typedef enum { RISING_EDGE = 1, FALLING_EDGE, BOTH_EDGE } P33_IO_WKUP_EDGE;
typedef enum { PORT_FLT_DISABLE } P33_IO_WKUP_FLT;
struct _p33_io_wakeup_config { u32 gpio; int pullup_down_mode; P33_IO_WKUP_FLT filter; P33_IO_WKUP_EDGE edge; void (*callback)(P33_IO_WKUP_EDGE edge); };
void p33_io_wakeup_port_init(const struct _p33_io_wakeup_config *config), p33_io_wakeup_enable(u32 gpio, u32 enable);
enum poweroff_reason { POWEROFF_NORMAL };
void sys_enter_soft_poweroff(enum poweroff_reason reason), power_set_soft_poweroff(void), cpu_reset(void);
extern struct { u8 goto_poweroff_flag; } app_var;
u32 sys_timer_get_ms(void), adc_get_voltage(u32 ch);
int app_in_mode(int mode), LVCMP_DET_GET(void), LDO5V_DET_GET(void), IS_CHARGE_EN(void), is_reset_source(int source);
int os_taskq_post_type(const char *task, int type, int count, int *message), app_send_message2(int message, int a, int b);
int gpio_read(u32 pin), gpio_set_mode(int port, u32 pin, int mode);
void power_gate_open_drain_output(u32 pin, int level), charge_check_and_set_pinr(int level), os_time_dly(int ticks);
u16 usr_timer_add(void *priv, void (*func)(void *priv), u32 msec, u8 priority);
#endif
