/* Just enough of the SDK to run fids_runtime.c with real threads on the Mac. */
#ifndef MOCK_SDK_H
#define MOCK_SDK_H
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32;
typedef pthread_mutex_t OS_MUTEX;
#define os_mutex_create(m) pthread_mutex_init(m, NULL)
#define os_mutex_pend(m, t) pthread_mutex_lock(m)
#define os_mutex_post(m) pthread_mutex_unlock(m)
typedef struct { pthread_mutex_t m; pthread_cond_t c; int n; } OS_SEM;
int os_sem_create(OS_SEM *s, int n), os_sem_pend(OS_SEM *s, int timeout), os_sem_post(OS_SEM *s);
int os_task_create(void (*task)(void *), void *arg, int prio, int stack, int queue, const char *name);
void os_time_dly(int ticks);
#define late_initcall(f) int (*mock_init)(void) = f
enum { IO_PORTC_10, IO_PORTC_11, ATT_OP_NOTIFY, AD_CH_IO_PC10 };
typedef struct { volatile u32 IN; } MockPort;
extern MockPort mock_port;
#define JL_PORTB (&mock_port)
u16 sys_timer_add(void *priv, void (*func)(void *priv), u32 msec);
u32 sys_timer_get_ms(void);
enum { P_MEMORY_UNUSED };
static inline unsigned long memory_get_size(int type) { (void)type; return 60 * 1024; }
u32 rand32(void);
int gpio_read(u32 pin);
u32 adc_get_value(u32 ch), adc_get_value_blocking(u32 ch);
void adc_add_sample_ch(u32 ch);
u16 multi_att_get_ccc_config(u16 conn, u16 attr);
void multi_att_set_ccc_config(u16 conn, u16 attr, u16 value);
int app_ble_att_send_data(void *hdl, u16 attr, u8 *data, u16 size, int op);
const u8 *bt_get_mac_addr(void);
struct conn_update_param_t { u16 interval_min, interval_max, latency, timeout; };
enum { BLE_CMD_REQ_CONN_PARAM_UPDATE = 40 };
int ble_user_cmd_prepare(int cmd, int count, ...);
#endif
