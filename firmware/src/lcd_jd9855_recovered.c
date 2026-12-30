/* E05 display module reconstructed from the owner's OEM image.
 * This is readable replacement source, not recovered original source text.
 * Data tables are checked byte-for-byte; callbacks follow the disassembly.
 * Board initialization, touch, power management and OEM application are separate.
 */
#include "app_config.h"
#include "includes.h"
#include "ui/lcd/lcd_drive.h"
#include "asm/power/power_gate.h"

extern struct lcd_platform_data *lcd_get_platform_data(void);

/* OEM 0xc01a544, also used by the public SDK panel modules. */
void delay_2ms(int count)
{
    if (count * 2 > 10) os_time_dly(count / 5 + 1);
    else mdelay(count * 2);
}

const u8 e05_lcd_init[] __attribute__((used,section(".e05.text.const"),aligned(4))) = {
#include "lcd_jd9855_init.inc"
};

const struct dbi_param e05_lcd_param __attribute__((used,section(".e05.text.const"))) = {
    .scr_x=0, .scr_y=0, .scr_w=360, .scr_h=360,
    .lcd_width=360, .lcd_height=360, .lcd_type=LCD_TYPE_SPI,
    .buffer_num=2, .buffer_size=21600,
    .in_width=360, .in_height=360, .in_format=OUTPUT_FORMAT_RGB565,
    .in_stride=0, .debug_mode_en=0, .debug_mode_color=0xff0000,
    .fps=90,
    .spi={.spi_mode=QSPI_MODE|QSPI_SUBMODE1,
          .pixel_type=PIXEL_1P2T|PIXEL_1T2B,
          .out_format=FORMAT_RGB565, .spi_dat_mode=SPI_MODE_UNIDIR,
          .read_pin_select=READ_PIN_SEL_PA8},
};

const struct lcd_platform_data e05_lcd_pins __attribute__((used,section(".e05.text.const"))) = {
    .pin_reset=IO_PORTA_05, .pin_en=NO_CONFIG_PORT,
    .pin_en_ex=NO_CONFIG_PORT, .pin_bl=IO_LCD_PG, .pin_te=IO_PORTA_06,
};

static u8 brightness = 100;
void e05_lcd_brightness(u8 percent) { brightness = percent; }

/* OEM 0xc04a520: identical GPIO policy to the SDK's lcd_bl_ctrl helper. Full brightness
 * and dark stay on this plain switch. In between the pin goes to the 10 kHz PWM that the
 * SDK starts together with the panel, with the duty the OEM uses at 0xc017180. The switch
 * takes the pin back by clearing bit 0. */
int e05_lcd_backlight(u8 on)
{
    if (!on || brightness >= 100) {
        lcd_bl_ctrl(on);
        return 0;
    }
    power_gate_pwm_set_duty(IO_LCD_PG, brightness * 100);
    JL_IOMC->LCDPG_CON |= 1;
    return 0;
}

/* OEM 0xc04a55e: display-off, sleep-in, 60 units of delay_2ms. */
void e05_lcd_enter_sleep(void)
{
    lcd_write_cmd(0x28, NULL, 0);
    lcd_write_cmd(0x10, NULL, 0);
    delay_2ms(60);
}

/* OEM 0xc04a57c: low/high reset when configured, then replay all 709 bytes.
 * Calls at OEM 0xc04a598/5a6 target the power-gate helper at 0xc01f77a.
 * The recovered board uses PA5; retain the OEM's alternative IO_MT_PG path.
 */
void e05_lcd_exit_sleep(void)
{
    const struct lcd_platform_data *p=lcd_get_platform_data();
    if (p && p->pin_reset != NO_CONFIG_PORT) {
        if (p->pin_reset == IO_MT_PG) {
            power_gate_open_drain_output(p->pin_reset,0);
            delay_2ms(5);
            power_gate_open_drain_output(p->pin_reset,1);
        } else {
            gpio_set_mode(IO_PORT_SPILT(p->pin_reset),PORT_OUTPUT_LOW);
            delay_2ms(5);
            gpio_set_mode(IO_PORT_SPILT(p->pin_reset),PORT_OUTPUT_HIGH);
        }
    }
    delay_2ms(5);
    lcd_drv_cmd_list((u8 *)e05_lcd_init,sizeof(e05_lcd_init));
}

REGISTER_LCD_DEVICE(e05_jd9855) = {
    .logo="jd9855", .column_addr_align=2, .row_addr_align=2,
    .lcd_cmd=(u8 *)e05_lcd_init, .cmd_cnt=sizeof(e05_lcd_init),
    .radius=180, .fill_argb=0xffffffff, .param=(void *)&e05_lcd_param,
    .reset=NULL, .backlight_ctrl=e05_lcd_backlight, .power_ctrl=NULL,
    .entersleep=e05_lcd_enter_sleep, .exitsleep=e05_lcd_exit_sleep,
    .read_id=NULL, .lcd_id=0,
};
