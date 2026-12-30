#ifndef FIDS_POWER_H
#define FIDS_POWER_H
#include <stdint.h>

enum { POWER_BATTERY, POWER_CHARGING, POWER_FULL };
enum { POWER_DIAG = 16 };
void power_start(void);
void power_poll(void);                  /* timer task, every pump */
void power_ui_beat(void);               /* UI task, every frame */
void power_view(int *percent, int *state, int *holding);
void power_diag(uint8_t out[POWER_DIAG]);
void power_switch_off(void);            /* the user asked for it. A button starts the badge again */
void fids_power_off(void);              /* replaces power_set_soft_poweroff in the SDK's app code */
#endif
