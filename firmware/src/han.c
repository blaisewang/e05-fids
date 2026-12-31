/* The font has hundreds of characters and the badge needs four sizes of them, far too much for
 * ready-made pictures. So the font holds outlines, and the pictures on the screen stay in a small
 * cache. Pure C and integers only. Called from the UI task alone. */
#include "han.h"
#include <string.h>
#include "han.inc"

enum { ONE = 256 /* a pixel */, COVER = 16 * ONE /* a covered pixel in `sums` */ };
enum { POOL = 10240, ENTRIES = 64 };

/* Signed area to the right of the outline, for each pixel the change against its left neighbour. */
static int16_t sums[HAN_MAX][HAN_MAX + 1];
static uint8_t pool[POOL];
static struct { uint16_t number, at; uint8_t px; } entries[ENTRIES];
static unsigned oldest, held, head;

int han_count(void) { return HAN_COUNT; }

int han_find(unsigned code)
{
    int low = 0, high = HAN_COUNT - 1;
    while (low <= high) {
        int mid = (low + high) / 2;
        if (han_codes[mid] == code) return mid + 1;
        if (han_codes[mid] < code) low = mid + 1; else high = mid - 1;
    }
    return 0;
}

static void edge(int row, int cell, int part, int rise)     /* part: 0..256 of the cell lies left of it */
{
    int spill = rise * part / 16;
    sums[row][cell] += (int16_t)(rise * 16 - spill);
    sums[row][cell + 1] += (int16_t)spill;
}

static void line(int x0, int y0, int x1, int y1)
{
    int sign = 1, y, t;
    if (y0 > y1) { t = x0; x0 = x1; x1 = t; t = y0; y0 = y1; y1 = t; sign = -1; }
    for (y = y0; y < y1;) {
        int row = y / ONE, end = (row + 1) * ONE < y1 ? (row + 1) * ONE : y1, rise = end - y;
        int a = x0 + (x1 - x0) * (y - y0) / (y1 - y0), b = x0 + (x1 - x0) * (end - y0) / (y1 - y0), x, done = 0;
        if (a > b) { t = a; a = b; b = t; }
        if (a == b) edge(row, a / ONE, a % ONE, sign * rise);
        for (x = a; x < b;) {           /* flat pieces cross several pixels of a row */
            int cell = x / ONE, stop = (cell + 1) * ONE < b ? (cell + 1) * ONE : b;
            int upto = rise * (stop - a) / (b - a);
            edge(row, cell, (x + stop) / 2 - cell * ONE, sign * (upto - done));
            done = upto;
            x = stop;
        }
        y = end;
    }
}

static void curve(int x0, int y0, int cx, int cy, int x1, int y1)
{
    int bx = x0 - 2 * cx + x1, by = y0 - 2 * cy + y1, n = 1, i, x = x0, y = y0;
    int bend = (bx < 0 ? -bx : bx) + (by < 0 ? -by : by);
    while (n < 8 && bend > 48 * n * n) n *= 2;      /* stay within a twentieth of a pixel */
    for (i = 1; i <= n; i++) {
        int j = n - i, u = (j * j * x0 + 2 * i * j * cx + i * i * x1) / (n * n), v = (j * j * y0 + 2 * i * j * cy + i * i * y1) / (n * n);
        line(x, y, u, v);
        x = u; y = v;
    }
}

static void render(uint8_t *out, int number, int px)
{
    const uint8_t *g = han_outlines + han_at[number - 1];
    int contours = *g++, row, i, k = 0;
    memset(sums, 0, sizeof(sums));
    while (contours--) {
        int n = *g++, x = 0, y = 0, cx = 0, cy = 0, open = 0;
        const uint8_t *on = g, *at = g + (n + 7) / 8;
        for (i = 0; i <= n; i++) {
            int p = i < n ? i : 0;
            int u = px * (ONE / 2 + (int8_t)at[2 * p]), v = px * (ONE / 2 - (int8_t)at[2 * p + 1]);
            if (!i) {
                /* starts on the curve */
            } else if (on[p / 8] >> p % 8 & 1) {
                if (open) curve(x, y, cx, cy, u, v); else line(x, y, u, v);
                open = 0;
            } else {
                if (open) {
                    int mx = (cx + u) / 2, my = (cy + v) / 2;
                    curve(x, y, cx, cy, mx, my);
                    x = mx; y = my;
                }
                cx = u; cy = v;
                open = 1;
                continue;
            }
            x = u; y = v;
        }
        g = at + 2 * n;
    }
    memset(out, 0, (unsigned)(px * px + 1) / 2);
    for (row = 0; row < px; row++) {
        int sum = 0;
        for (i = 0; i < px; i++, k++) {
            int a = (sum += sums[row][i]) < 0 ? -sum : sum;
            a = a >= COVER ? 15 : (a * 15 + COVER / 2) / COVER;
            out[k / 2] |= (uint8_t)(k & 1 ? a : a << 4);
        }
    }
}

static void drop(void) { oldest = (oldest + 1) % ENTRIES; held--; }

/* The pool is a ring: new pictures push out the oldest. */
const uint8_t *han_glyph(int number, int px)
{
    unsigned size = (unsigned)(px * px + 1) / 2, i, e;
    for (i = 0; i < held; i++) {
        e = (oldest + held - 1 - i) % ENTRIES;
        if (entries[e].number == number && entries[e].px == px) return pool + entries[e].at;
    }
    if (head + size > POOL) {
        while (held && entries[oldest].at >= head) drop();
        head = 0;
    }
    while (held && (held == ENTRIES || (entries[oldest].at >= head && entries[oldest].at < head + size))) drop();
    e = (oldest + held++) % ENTRIES;
    entries[e].number = (uint16_t)number;
    entries[e].px = (uint8_t)px;
    entries[e].at = (uint16_t)head;
    render(pool + head, number, px);
    head += size;
    return pool + entries[e].at;
}
