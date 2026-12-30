/* Hooks called by the board patch from e05-rescue-assistant. Names are fixed there. */
#ifndef E05_RUNTIME_H
#define E05_RUNTIME_H
#include <stdint.h>
#define E05_AUDIO_VALIDATED 0
void e05_connected(uint16_t);
void e05_disconnected(uint16_t);
int e05_is_ccc(uint16_t);
int e05_att_write(void *, uint16_t, uint16_t, uint16_t, uint16_t, uint8_t *, uint16_t);
uint16_t e05_att_read(uint16_t, uint16_t, uint16_t, uint8_t *, uint16_t);

int fids_adv_data(uint8_t out[31]);
int fids_rsp_data(uint8_t out[31]);
uint16_t fids_read_name(uint16_t offset, uint8_t *out, uint16_t size);
#endif
