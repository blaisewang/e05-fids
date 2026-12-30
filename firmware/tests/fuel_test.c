/* The battery percentage against the original curves and a simulated cell. */
#include "../src/fuel.c"
#include <assert.h>
#include <stdio.h>
#include <string.h>
static int run(Fuel *f, unsigned mv, int charging, int full, int seconds) { int p = 0; while (seconds--) p = fuel_step(f, mv, charging, full); return p; }
/* The voltage a cell with this charge shows, by the curve itself. */
static unsigned volts(int percent, int charging) { unsigned mv = 3400; while (mv < 4200 && fuel_curve(mv, charging) < percent) mv++; return mv; }
int main(void)
{
    static Fuel f; int i, c, last, p; unsigned mv;
    for (c = 0; c < 2; c++) for (last = 0, mv = 0; mv < 5000; mv++) { p = fuel_curve(mv, c); assert(p >= last && p <= 100); last = p; }
    assert(fuel_curve(4150, 0) == 100 && fuel_curve(3790, 0) == 50 && fuel_curve(3499, 0) == 0 && fuel_curve(4175, 1) == 100 && fuel_curve(3918, 1) == 50);
    assert(fuel_curve(4135, 1) == 88);                                              /* where the SDK said 98 */
    memset(&f, 0, sizeof(f)); assert(fuel_step(&f, 0, 1, 0) == FUEL_UNKNOWN && fuel_step(&f, 4135, 1, 0) == 88);
    assert(run(&f, 4135, 1, 0, 3600) == 88); assert(run(&f, 4195, 1, 0, 7200) == 99); assert(fuel_step(&f, 4195, 0, 1) == 100);
    for (i = 0; i <= 100; i += 5) {                                                 /* plugging in and out does not jump */
        memset(&f, 0, sizeof(f)); p = run(&f, volts(i, 0), 0, 0, 300); assert(p >= i && p <= i + 1);
        for (c = 0; c < 20; c++) { last = p; p = fuel_step(&f, volts(i, 0) + (unsigned)c * 6, 1, 0); assert(p == last); }
        p = run(&f, volts(i, 1), 1, 0, 600); assert(p >= i - 1 && p <= i + 2);
        p = run(&f, volts(i, 0), 0, 0, 600); assert(p >= i - 1 && p <= i + 2);
    }
    memset(&f, 0, sizeof(f)); fuel_step(&f, 4100, 0, 0); assert(f.percent > 90);     /* restarted on USB, charger not on yet */
    assert(run(&f, 4059, 1, 0, 61) == 80);
    memset(&f, 0, sizeof(f)); run(&f, volts(20, 1), 1, 0, 100);                      /* a whole charge, noisy: never back, no leaps */
    for (last = f.percent, i = 0; i < 12000; i++) { p = fuel_step(&f, volts(20 + i / 150, 1) + (unsigned)(i * 7 % 13) - 6, 1, 0); assert(p == last || p == last + 1); last = p; }
    assert(p >= 97 && p <= 99);
    for (i = 0; i < 40000; i++) { p = fuel_step(&f, volts(99 - i / 420, 0) + (unsigned)(i * 5 % 11) - 5, 0, 0); assert(p == last || p == last - 1); last = p; }
    assert(p >= 3 && p <= 6);
    memset(&f, 0, sizeof(f)); run(&f, 3790, 0, 0, 100); for (i = 0; i < 3600; i++) fuel_step(&f, i % 40 ? 3790 : 3600, 0, 0); assert(f.percent >= 45);   /* load spikes */
    puts("PASS: both battery curves, plugging in and out, restart on USB, noisy full charge and discharge");
    return 0;
}
