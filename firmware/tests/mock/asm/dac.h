/* The part of the DAC library that speaker.c uses, see tests/speaker_test.c. */
#ifndef MOCK_DAC_H
#define MOCK_DAC_H
#include "system/includes.h"
#define WRITE_MODE_BLOCK 0
struct audio_dac_channel_attr { u8 write_mode; u16 delay_time, protect_time; };
struct audio_dac_channel { struct audio_dac_channel_attr attr; };
struct dac_platform_data { u8 bit_width; };
struct audio_dac_hdl { const struct dac_platform_data *pd; u8 channel; struct audio_dac_channel main_ch; };
int audio_dac_channel_set_attr(struct audio_dac_channel *ch, struct audio_dac_channel_attr *attr);
int audio_dac_set_sample_rate(struct audio_dac_hdl *d, int rate), audio_dac_set_volume(struct audio_dac_hdl *d, u8 gain);
int audio_dac_start(struct audio_dac_hdl *d), audio_dac_stop(struct audio_dac_hdl *d), audio_dac_close(struct audio_dac_hdl *d);
int audio_dac_is_working(struct audio_dac_hdl *d), audio_dac_write(struct audio_dac_hdl *d, void *buf, int len);
void audio_dac_channel_start(void *ch), audio_dac_channel_close(void *ch);
#endif
