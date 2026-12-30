/* Touch input for the E05 panel, reconstructed from this unit's OEM firmware:
 * PB2 SCL, PB1 SDA, PB3 reset, PB8 interrupt (active low), 7-bit address 0x63.
 * Register 0x01: gesture, count, event<<6|xh, xl, yh, yl. Coordinates are 0..359.
 * The OEM image also carries a touch-controller firmware updater. It is left out
 * on purpose: this driver only resets the controller and reads reports. */
#include "system/includes.h"
#include "app_config.h"
#include "gpio.h"
#include "fids_runtime.h"

enum { SDA = 1 << 1, SCL = 1 << 2, RESET = 1 << 3, INT = 1 << 8, ADDRESS = 0x63 };
static volatile uint8_t interrupts, started;
static uint8_t reads, failures, idle, skipped, last[6];

static void wait_bit(void) { udelay(2); }
static void set(u32 pin, int high) { JL_PORTB->OUT_BSR = high ? pin : pin << 16; }

static void sda_input(int input)
{
    gpio_set_mode(PORTB, SDA, input ? PORT_INPUT_PULLUP_10K : PORT_OUTPUT_HIGH);
}
static void start(void)
{
    set(SDA, 1); set(SCL, 1); wait_bit();
    set(SDA, 0); wait_bit();
    set(SCL, 0); wait_bit();
}
static void stop(void)
{
    set(SCL, 0); set(SDA, 0); wait_bit();
    set(SCL, 1); wait_bit();
    set(SDA, 1); wait_bit();
}
static int write_byte(u8 value)
{
    int i, ack;
    for (i = 0; i < 8; i++, value <<= 1) {
        set(SDA, value & 0x80); wait_bit();
        set(SCL, 1); wait_bit();
        set(SCL, 0);
    }
    sda_input(1); wait_bit();
    set(SCL, 1); wait_bit();
    ack = !(JL_PORTB->IN & SDA);
    set(SCL, 0);
    sda_input(0);
    return ack;
}
static u8 read_byte(int more)
{
    u8 value = 0;
    int i;
    sda_input(1);
    for (i = 0; i < 8; i++) {
        wait_bit(); set(SCL, 1); wait_bit();
        value = value << 1 | !!(JL_PORTB->IN & SDA);
        set(SCL, 0);
    }
    sda_input(0);
    set(SDA, !more); wait_bit();
    set(SCL, 1); wait_bit();
    set(SCL, 0);
    return value;
}
static int read_registers(u8 reg, u8 *out, int size)
{
    int i, ok;
    start();
    ok = write_byte(ADDRESS << 1) && write_byte(reg);
    if (ok) {
        start();
        ok = write_byte(ADDRESS << 1 | 1);
        for (i = 0; ok && i < size; i++) out[i] = read_byte(i + 1 < size);
    }
    stop();
    return ok;
}

static void touch_interrupt(enum gpio_port port, u32 pin, enum gpio_irq_edge edge) { interrupts = 1; }

static const struct gpio_irq_config_st touch_irq = {
    .pin = INT, .irq_edge = PORT_IRQ_EDGE_FALL, .callback = touch_interrupt, .irq_priority = 3,
};

void touch_start(void)
{
    gpio_set_mode(PORTB, SCL | SDA | RESET, PORT_OUTPUT_HIGH);
    os_time_dly(5);
    set(RESET, 0); os_time_dly(3);
    set(RESET, 1); os_time_dly(5);
    gpio_set_mode(PORTB, INT, PORT_INPUT_PULLUP_10K);
    gpio_irq_config(PORTB, &touch_irq);
    started = 1;
}

int touch_poll(int *down, int *x, int *y)
{
    u8 r[8], event;
    if (!started) return 0;
    if (!interrupts) {
        /* This panel keeps the line low after a touch, so a low line alone means little. */
        if (JL_PORTB->IN & INT) return 0;
        if (idle && ++skipped < 4) return 0;
    }
    interrupts = skipped = 0;
    if (!read_registers(0x01, r, sizeof(r))) { failures++; return 0; }
    reads++;
    memcpy(last, r, sizeof(last));
    event = r[2] >> 6;
    idle = event != 0 && event != 2;
    *x = (r[2] & 15) << 8 | r[3];
    *y = (r[4] & 15) << 8 | r[5];
    if (event == 3 || (event != 1 && !r[1]) || *x > 400 || *y > 400) return 0;
    *down = event != 1;
    return 1;
}

void touch_diag(uint8_t out[8])
{
    out[0] = reads; out[1] = failures;
    memcpy(out + 2, last, 6);
}
