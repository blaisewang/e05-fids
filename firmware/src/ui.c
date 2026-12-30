/* Split-flap departure board. Pure C, no SDK or LVGL dependency, so the host
 * tests render exactly what the badge shows. All calls come from one task. */
#include "ui.h"
#include <string.h>

typedef struct { uint16_t offset; uint8_t width; } LabelGlyph;
#include "glyphs.inc"

#define RGB(r, g, b) (uint16_t)(((r) & 0xf8) << 8 | ((g) & 0xfc) << 3 | (b) >> 3)
#define INK     RGB(243, 234, 208)
#define AMBER   RGB(255, 196, 70)
#define GREEN   RGB(96, 220, 128)
#define RED     RGB(255, 92, 76)
#define DIM     RGB(122, 118, 106)
#define FAINT   RGB(66, 64, 60)
#define PANEL   RGB(14, 15, 17)
#define BEZEL   RGB(40, 40, 42)

enum { MODE_BOOT, MODE_LIST, MODE_DETAIL };
enum { ROWS = 6, COLS = 16, FLIP_MS = 84, SIDE = 360 };
enum { ROW_TOP = 92, ROW_PITCH = 31, ROW_LEFT = 28, CLOCK_TOP = 283,
       WIDE = 15, WIDE_LEFT = 60 /* rows without columns */, SIDE_NOTE = 131 /* beside the big clock */, COLUMN = 84 };
enum { SPLASH_MS = 4000, SWEEP_MS = 900 };
enum { NOTICE_SCREEN = 1, NOTICE_BRIGHTNESS };
static const uint8_t brightness[] = {5, 10, 15, 20, 30, 40, 50, 60, 80, 100};
enum { BRIGHTEST = sizeof(brightness) - 1, VOLUME = 30 /* percent, until the sender says otherwise */ };
enum { HOLD_MS = 600, VOLUME_MS = 3000, VOLUME_STEP = 10, VOLUME_PX = 18, SAMPLE_MS = 260, LEAD_MS = 40 };
enum { MENU_CLOSED, MENU_ASKS, MENU_LEAVES, MENU_OFF };
enum { MENU_MS = 8000, FAREWELL_MS = 1800, PILL_LEFT = 80, PILL_W = 200, PILL_H = 56, PILL_OFF = 158, PILL_BACK = 228, WORD_LEFT = 81, WORD_TOP = 98 };
enum { DOUBLE_MS = 450, NOTICE_MS = 2500, HOLDING_MS = 10000, STAY_PERCENT = 10 };
enum { DEPART_GRACE = 600, DETAIL_IDLE_MS = 30000, BROWSE_MS = 30000 };

enum { SIZE_S, SIZE_M, SIZE_L, SIZE_X };
static const struct { uint8_t w, h; const uint8_t *glyphs; const char *drum; uint8_t n; } faces[] = {
    {16, 28, glyph_S[0], drum, DRUM_SIZE}, {22, 36, glyph_M[0], drum, DRUM_SIZE},
    {26, 44, glyph_L[0], drum, DRUM_SIZE}, {42, 62, glyph_X[0], digit_drum, DIGIT_SIZE},
};

/* A flap is a pure function of time: shown = from, then `steps` drum positions up to `to`. */
typedef struct { uint8_t from, to, steps; uint16_t ink; uint32_t start; } Flap;

enum { D_NUMBER = 7, D_CITY = 11, D_CITY_LONG = 13, D_TIME = 4, D_GATE = 4, D_TERM = 3, D_DESK = 3, D_STATUS = 12, D_WORD = 9 };
enum { B_NUMBER, B_CITY, B_GATE, B_TERM, B_DESK, B_STATUS, BANKS };
static struct {
    Board board;
    uint32_t now, base_ms, page_ms, touch_ms, input_ms, seed;
    uint8_t mode, connected, has_board, page, pages, visible, refresh, full;
    uint8_t order[BOARD_FLIGHTS], row_flight[ROWS];
    uint8_t touching, lamp, long_city, cells[BANKS];
    uint8_t percent, power, holding, splash, swallow, dark;
    uint8_t stay, clicked, was_lit, notice, light, woke;   /* screen stays on, one press waiting for a second, brightness step, this hold lit the screen */
    uint8_t volume, set_light, set_volume;      /* percent, and what the sender asked for last */
    uint8_t tuning, slid, rattle;               /* volume panel open, this touch did something, leaves are heard */
    uint8_t menu, light_before;                 /* asking about switching off; brightness when this hold began */
    uint32_t menu_ms, busy_word;
    Flap word[D_WORD];
    int16_t grip;                               /* where the finger was at the last step */
    uint32_t tuned_ms, sample_ms, heard_ms;
    uint32_t click_ms, notice_ms;
    uint32_t charge_ms, busy_digits;    /* the charging screen and the volume */
    Flap digits[3];
    int16_t x0, y0, x1, y1;
    uint32_t selected_sched;
    char selected[9], name[16];
    int selected_index;
    uint32_t minute;
    Flap list[ROWS][COLS], clock[4];
    Flap number[D_NUMBER], city[D_CITY_LONG], time[D_TIME], gate[D_GATE], term[D_TERM], desk[D_DESK], status[D_STATUS];
    uint32_t busy_list, busy_clock;
    uint32_t busy_detail[5];
} ui;

/* ---- drawing primitives, all clipped to the current target ---- */
static struct { uint16_t *p; int stride, l, t, r, b; } dst;

static inline uint16_t mix(uint16_t bg, uint16_t fg, unsigned a) /* a: 0..32 */
{
    uint32_t b = (bg | (uint32_t)bg << 16) & 0x07e0f81f, f = (fg | (uint32_t)fg << 16) & 0x07e0f81f;
    b = (b + (((f - b) * a) >> 5)) & 0x07e0f81f;
    return (uint16_t)(b | b >> 16);
}
static inline uint16_t shade(uint16_t c, unsigned a) { return mix(0, c, a); }

static inline void plot(int x, int y, uint16_t c, unsigned a)
{
    uint16_t *p;
    if (x < dst.l || x >= dst.r || y < dst.t || y >= dst.b || !a) return;
    p = dst.p + (y - dst.t) * dst.stride + (x - dst.l);
    *p = a >= 32 ? c : mix(*p, c, a);
}

static void fill(int x, int y, int w, int h, uint16_t c)
{
    int r = x + w < dst.r ? x + w : dst.r, b = y + h < dst.b ? y + h : dst.b, i;
    if (x < dst.l) x = dst.l;
    if (y < dst.t) y = dst.t;
    for (; y < b; y++) {
        uint16_t *p = dst.p + (y - dst.t) * dst.stride - dst.l;
        for (i = x; i < r; i++) p[i] = c;
    }
}

static int hidden(int x, int y, int w, int h)
{
    return x >= dst.r || y >= dst.b || x + w <= dst.l || y + h <= dst.t;
}

static int text_width(const char *s, int big, int spacing)
{
    int w = 0;
    for (; *s; s++) w += (big ? label_B_index : label_T_index)[*s - 32].width + spacing;
    return w ? w - spacing : 0;
}

static void text(int x, int y, const char *s, int big, int spacing, uint16_t c)
{
    const LabelGlyph *index = big ? label_B_index : label_T_index;
    const uint8_t *bits = big ? label_B : label_T;
    int h = big ? LABEL_B_H : LABEL_T_H, i, j;
    if (hidden(x, y, text_width(s, big, spacing) + 1, h)) return;
    for (; *s; s++) {
        LabelGlyph g = index[*s - 32];
        if (!hidden(x, y, g.width, h))
            for (j = 0; j < h; j++) for (i = 0; i < g.width; i++) {
                unsigned n = (unsigned)(j * g.width + i), v = bits[g.offset + n / 2];
                v = n & 1 ? v & 15 : v >> 4;
                if (v) plot(x + i, y + j, c, v * 32 / 15);
            }
        x += g.width + spacing;
    }
}
static void centred(int x, int y, const char *s, int big, int spacing, uint16_t c)
{
    text(x - text_width(s, big, spacing) / 2, y, s, big, spacing, c);
}

static unsigned root(unsigned v)
{
    unsigned r = 0, bit = 1u << 18;
    while (bit > v) bit >>= 2;
    for (; bit; bit >>= 2) {
        if (v >= r + bit) { v -= r + bit; r = (r >> 1) + bit; } else r >>= 1;
    }
    return r;
}

static void disc(int cx, int cy, int radius, uint16_t c) /* radius in 1/4 px */
{
    int r = radius / 4 + 1, x, y;
    if (hidden(cx - r, cy - r, r * 2 + 1, r * 2 + 1)) return;
    for (y = -r; y <= r; y++) for (x = -r; x <= r; x++) {
        int d = radius - (int)root((unsigned)(x * x + y * y) * 16);
        if (d > -4) plot(cx + x, cy + y, c, d >= 0 ? 32 : (unsigned)(d + 4) * 8);
    }
}

/* Sine for whole degrees, scaled by 1024. */
static const uint16_t sine[91] = {
0,18,36,54,71,89,107,125,143,160,178,195,213,230,248,265,282,299,316,333,350,367,384,400,416,433,449,465,481,496,512,
527,543,558,573,587,602,616,630,644,658,672,685,698,711,724,737,749,761,773,784,796,807,818,828,839,849,859,868,878,887,
896,904,912,920,928,935,943,949,956,962,968,974,979,984,989,994,998,1002,1005,1008,1011,1014,1016,1018,1020,1022,1023,1023,1024,1024};
static int sin_deg(int d)
{
    d = (d % 360 + 360) % 360;
    if (d > 180) return -sin_deg(d - 180);
    return sine[d > 90 ? 180 - d : d];
}

/* Bezel ring from 12 o'clock clockwise, `degrees` lit. Centre is between pixels. */
static void ring(int degrees, uint16_t lit)
{
    int x, y, ex = sin_deg(degrees), ey = -sin_deg(degrees + 90);
    for (y = dst.t; y < dst.b; y++) {
        int dy = 2 * y - (SIDE - 1);
        for (x = dst.l; x < dst.r; x++) {
            int dx = 2 * x - (SIDE - 1), rr = dx * dx + dy * dy, r, a, on;
            if (rr < 336 * 336 || rr > 356 * 356) { /* skip across the disc interior */
                if (rr < 300 * 300 && dx < 0 && -dx / 2 > 4) x += 2;
                continue;
            }
            r = (int)root((unsigned)rr);
            a = r < 340 ? r - 336 : r > 352 ? 356 - r : 4;
            on = degrees >= 360 ? 1 : degrees <= 0 ? 0 : degrees <= 180
                ? dx >= 0 && dx * ey - dy * ex >= 0
                : dx >= 0 || dx * ey - dy * ex >= 0;
            plot(x, y, on ? lit : BEZEL, (unsigned)a * 8);
        }
    }
}

/* Ring gauge with round ends, read clockwise from 12 o'clock like a watch complication.
 * Centre and radii are in 1/4 px. `gap` degrees on each side of the top stay free. */
static void arc(int cx, int cy, int inner, int outer, int from, int to, uint16_t c)
{
    int mid = (inner + outer) / 2, half = (outer - inner) / 2, wide = to - from > 180, x, y, i;
    int ux[2] = {sin_deg(from), sin_deg(to)}, uy[2] = {-sin_deg(from + 90), -sin_deg(to + 90)}, ex[2], ey[2];
    int l, t, r, b;
    for (i = 0; i < 2; i++) { ex[i] = cx + mid * ux[i] / 1024; ey[i] = cy + mid * uy[i] / 1024; }
    l = ex[0] < ex[1] ? ex[0] : ex[1]; r = ex[0] < ex[1] ? ex[1] : ex[0];
    t = ey[0] < ey[1] ? ey[0] : ey[1]; b = ey[0] < ey[1] ? ey[1] : ey[0];
    for (i = (from + 89) / 90 * 90; i <= to; i += 90) {     /* the sides it passes through */
        x = cx + mid * sin_deg(i) / 1024; y = cy - mid * sin_deg(i + 90) / 1024;
        if (x < l) l = x;
        if (x > r) r = x;
        if (y < t) t = y;
        if (y > b) b = y;
    }
    l = (l - half) / 4 - 1; t = (t - half) / 4 - 1; r = (r + half) / 4 + 2; b = (b + half) / 4 + 2;
    if (l < dst.l) l = dst.l;
    if (t < dst.t) t = dst.t;
    if (r > dst.r) r = dst.r;
    if (b > dst.b) b = dst.b;
    for (y = t; y < b; y++) for (x = l; x < r; x++) {
        int dx = 4 * x + 2 - cx, dy = 4 * y + 2 - cy, rr = dx * dx + dy * dy, a = 0, after, before, d;
        if (rr <= inner * inner || rr >= outer * outer) continue;
        after = ux[0] * dy - uy[0] * dx >= 0; before = ux[1] * dy - uy[1] * dx <= 0;
        if (wide ? after || before : after && before) {
            d = (int)root((unsigned)rr);
            a = d - inner < outer - d ? d - inner : outer - d;
        }
        for (i = 0; i < 2 && a < 4; i++) {
            int qx = 4 * x + 2 - ex[i], qy = 4 * y + 2 - ey[i];
            if (qx * qx + qy * qy >= half * half) continue;
            d = half - (int)root((unsigned)(qx * qx + qy * qy));
            if (d > a) a = d;
        }
        if (a > 0) plot(x, y, c, a > 4 ? 32 : (unsigned)a * 8);
    }
}
static void gauge(int cx, int cy, int inner, int outer, int gap, int percent, uint16_t lit, uint16_t track)
{
    arc(cx, cy, inner, outer, gap, 360 - gap, track);
    if (percent > 0) arc(cx, cy, inner, outer, gap, gap + (360 - 2 * gap) * percent / 100, lit);
}

/* Centre and height in px, corners in percent of the height. */
static void polygon(int cx, int cy, int h, const int8_t *px, const int8_t *py, int corners, uint16_t c)
{
    int x, y, i, j, k;
    if (hidden(cx - h / 2, cy - h / 2 - 1, h + 1, h + 2)) return;
    for (y = cy - h / 2 - 1; y <= cy + h / 2; y++) for (x = cx - h / 2; x <= cx + h / 2; x++) {
        unsigned a = 0;
        for (k = 0; k < 16; k++) {
            int sx = (8 * (x - cx) + 2 * (k & 3) + 1) * 100, sy = (8 * (y - cy) + 2 * (k >> 2) + 1) * 100, in = 0;
            for (i = 0, j = corners - 1; i < corners; j = i++) {
                int xi = px[i] * 8 * h, yi = py[i] * 8 * h, xj = px[j] * 8 * h, yj = py[j] * 8 * h;
                if ((yi > sy) != (yj > sy) && sx < (xj - xi) * (sy - yi) / (yj - yi) + xi) in = !in;
            }
            a += (unsigned)in;
        }
        plot(x, y, c, a * 2);
    }
}
static void bolt(int cx, int cy, int h, uint16_t c)
{
    static const int8_t px[6] = {10, -34, -5, -10, 34, 5}, py[6] = {-50, 9, 9, 50, -9, -9};
    polygon(cx, cy, h, px, py, 6, c);
}
static void loudspeaker(int cx, int cy, int h, int waves, uint16_t c)
{
    static const int8_t px[6] = {-50, -28, 4, 4, -28, -50}, py[6] = {-18, -18, -46, 46, 18, 18};
    int i;
    polygon(cx, cy, h, px, py, 6, c);
    for (i = 0; i < waves; i++) arc(4 * cx + h / 4, 4 * cy, h * (9 + 8 * i) / 10, h * (9 + 8 * i) / 10 + 10, 50, 130, c);
}

/* ---- split flaps ---- */
static unsigned roll(unsigned n)
{
    ui.seed = ui.seed * 1664525u + 1013904223u;
    return (ui.seed >> 16) % n;
}

static uint8_t position(int size, char c)
{
    const char *d = faces[size].drum, *at;
    if (c >= 'a' && c <= 'z') c -= 32;
    at = c ? strchr(d, c) : d;
    return (uint8_t)(at ? at - d : 0);
}

static int flap_state(const Flap *f, uint32_t now, int n, int *old, int *next)
{
    int32_t e = (int32_t)(now - f->start);
    int k = e < 0 ? -1 : e / FLIP_MS;
    if (k < 0) { *old = *next = f->from; return 0; }
    if (k >= f->steps) { *old = *next = f->to; return 0; }
    *old = k ? (f->to - (f->steps - k) + 2 * n) % n : f->from;
    *next = (f->to - (f->steps - k - 1) + 2 * n) % n;
    return 1 + (e % FLIP_MS) * 255 / FLIP_MS;
}

/* Leaves of a line that reach their stop between two moments, and whether some still have to. */
static int landed(const Flap *line, int count, uint32_t from, uint32_t to, int *moving)
{
    int i, n = 0;
    for (i = 0; i < count; i++) {
        int32_t a = (int32_t)(from - line[i].start) / FLIP_MS, b = (int32_t)(to - line[i].start) / FLIP_MS;
        if (a < 0) a = 0;
        if (b > line[i].steps) b = line[i].steps;
        if (b > a) n += b - a;
        if ((int32_t)(line[i].start + line[i].steps * FLIP_MS - to) > 0) *moving = 1;
    }
    return n;
}

/* Retarget a line. Returns when its last flap settles. */
static uint32_t set_line(Flap *line, int size, int count, const char *s, uint16_t ink, uint32_t start)
{
    uint32_t settled = ui.now;
    int i, n = faces[size].n;
    for (i = 0; i < count; i++) {
        Flap *f = &line[i];
        uint8_t to = position(size, *s);
        if (*s) s++;
        if (to != f->to) {
            int old, next, away;
            flap_state(f, ui.now, n, &old, &next);
            f->from = (uint8_t)next;
            f->to = to;
            away = (to - next + n) % n;
            f->steps = (uint8_t)(away < 3 ? (away ? away : 1) : 3 + roll(away > 6 ? 4 : away - 2));
            f->start = start + (uint32_t)i * 22 + roll(40);
        }
        f->ink = ink;
        if ((int32_t)(f->start + f->steps * FLIP_MS - settled) > 0) settled = f->start + f->steps * FLIP_MS;
    }
    return settled + 40;
}

static inline unsigned glyph_at(const uint8_t *g, int w, int x, int y)
{
    unsigned n = (unsigned)(y * w + x), v = g[n / 2];
    return n & 1 ? v & 15 : v >> 4;
}

/* One pixel row of a flap face, sampled from source row sy and darkened to `light`/32. */
static void flap_row(int x, int y, int size, int glyph, int sy, unsigned light, uint16_t ink)
{
    int w = faces[size].w, h = faces[size].h, i, half = h / 2;
    const uint8_t *g = faces[size].glyphs + glyph * ((w * h + 1) / 2);
    unsigned tone = sy < half ? 44 - (unsigned)sy * 10 / half : 32 - (unsigned)(sy - half) * 8 / half;
    uint16_t face = shade(RGB(tone, tone, tone + 1), light), hi = shade(ink, light);
    uint16_t *p;
    if (y < dst.t || y >= dst.b) return;
    p = dst.p + (y - dst.t) * dst.stride - dst.l;
    for (i = 0; i < w - 1; i++) {
        unsigned v;
        if (x + i < dst.l || x + i >= dst.r) continue;
        if ((sy == 0 || sy == h - 1) && (i == 0 || i == w - 2)) continue; /* rounded corners */
        v = glyph_at(g, w, i, sy);
        p[x + i] = v ? mix(face, hi, v * 32 / 15) : face;
    }
}

static void draw_flap(const Flap *f, int x, int y, int size)
{
    int w = faces[size].w, h = faces[size].h, half = h / 2, old, next, phase, i;
    if (hidden(x, y, w, h)) return;
    phase = flap_state(f, ui.now, faces[size].n, &old, &next);
    if (!phase) {
        for (i = 0; i < h; i++) flap_row(x, y + i, size, next, i, 32, f->ink);
    } else {
        /* The leaf falls around the hinge: cos shrinks it to an edge, then the back unfolds. */
        int angle = phase * 180 / 256, leaf = half * (angle < 90 ? sin_deg(90 - angle) : sin_deg(angle - 90)) / 1024;
        for (i = 0; i < half; i++) flap_row(x, y + i, size, next, i, angle < 90 ? 16 + (unsigned)angle / 6 : 32, f->ink);
        for (i = half; i < h; i++) flap_row(x, y + i, size, old, i, angle < 90 ? 32 : 24, f->ink);
        if (leaf < 1) leaf = 1;
        if (angle < 90)
            for (i = 0; i < leaf; i++)
                flap_row(x, y + half - 1 - i, size, old, half - 1 - i * half / leaf, 32 - (unsigned)angle / 5, f->ink);
        else
            for (i = 0; i < leaf; i++)
                flap_row(x, y + half + i, size, next, half + i * half / leaf, 14 + (unsigned)(angle - 90) / 5, f->ink);
    }
    fill(x, y + half - 1, w - 1, size == SIZE_X ? 2 : 1, RGB(6, 6, 7));
    fill(x, y + half - 3, 1, 5, PANEL);
    fill(x + w - 2, y + half - 3, 1, 5, PANEL);
}

static void draw_line(const Flap *line, int x, int y, int size, int count)
{
    int i;
    for (i = 0; i < count; i++) draw_flap(&line[i], x + i * faces[size].w, y, size);
}
static void draw_bank(const Flap *line, int centre, int y, int size, int count)
{
    draw_line(line, centre - count * faces[size].w / 2, y, size, count);
}

/* ---- content ---- */
static uint32_t local_now(void)
{
    return ui.board.local + (ui.now - ui.base_ms) / 1000;
}
static uint32_t due(const Flight *f) { return f->est ? f->est : f->sched; }

static void clock_text(char out[5], uint32_t t)
{
    unsigned m = t / 60 % 1440;
    out[0] = (char)('0' + m / 600); out[1] = (char)('0' + m / 60 % 10);
    out[2] = (char)('0' + m % 60 / 10); out[3] = (char)('0' + m % 10);
    out[4] = 0;
}

static uint16_t status_ink(uint8_t s)
{
    switch (s) {
    case ST_BOARDING_SOON: case ST_BOARDING: return GREEN;
    case ST_FINAL_CALL: case ST_CANCELLED: return RED;
    case ST_ESTIMATED: case ST_DELAYED: case ST_GATE_CLOSED: return AMBER;
    case ST_DEPARTED: return DIM;
    default: return INK;
    }
}
static const char *const status_words[ST_COUNT] = {
    "ON TIME", "", "BOARDS SOON", "BOARDING", "FINAL CALL", "GATE CLOSED",
    "DEPARTED", "DELAYED", "CANCELLED"};

static int blinking(uint8_t s) { return s == ST_BOARDING || s == ST_FINAL_CALL; }

static int stale(void)
{
    int32_t age = (int32_t)(local_now() / 60) - (int32_t)(ui.board.fetched / 60);
    return age * 60 > ui.board.stale_seconds;
}

/* Cached data stays useful offline: flights leave the board on the badge's own clock.
 * Without fresh data the last page stays up, marked stale, instead of going blank. */
static void refilter(void)
{
    uint32_t now = local_now();
    int i, keep = stale() ? ui.board.count - ROWS : ui.board.count;
    ui.visible = 0;
    for (i = 0; i < ui.board.count; i++) {
        const Flight *f = &ui.board.flights[i];
        if (i >= keep || due(f) + DEPART_GRACE >= now) ui.order[ui.visible++] = (uint8_t)i;
    }
    ui.pages = (uint8_t)((ui.visible + ROWS - 1) / ROWS);
    if (ui.page >= ui.pages) ui.page = 0;
}

static void compose_row(char out[COLS + 1], const Flight *f)
{
    char t[5];
    clock_text(t, due(f));
    memset(out, ' ', COLS);
    out[COLS] = 0;
    memcpy(out, t, 4);
    memcpy(out + 4, f->number, strlen(f->number) > 6 ? 6 : strlen(f->number));
    memcpy(out + 10, f->dest, strlen(f->dest) > 3 ? 3 : strlen(f->dest));
    memcpy(out + 13, f->gate, strlen(f->gate) > 3 ? 3 : strlen(f->gate));
}

static void show_list(uint32_t cascade)
{
    char line[COLS + 1];
    int r;
    for (r = 0; r < ROWS; r++) {
        unsigned slot = ui.page * ROWS + (unsigned)r;
        uint16_t ink = INK;
        uint32_t settled;
        if (slot < ui.visible) {
            const Flight *f = &ui.board.flights[ui.order[slot]];
            ui.row_flight[r] = ui.order[slot];
            compose_row(line, f);
            if (f->status == ST_DEPARTED || f->status == ST_GATE_CLOSED) ink = DIM;
            settled = set_line(ui.list[r], SIZE_S, COLS, line, ink, ui.now + (uint32_t)r * cascade);
            if (f->status == ST_CANCELLED) for (int i = 0; i < 4; i++) ui.list[r][i].ink = RED;
            else if (f->est && f->est / 60 != f->sched / 60 && ink != DIM)
                for (int i = 0; i < 4; i++) ui.list[r][i].ink = AMBER;
        } else {
            ui.row_flight[r] = 0xff;
            settled = set_line(ui.list[r], SIZE_S, COLS, !ui.visible && r == 2 ? " NO DEPARTURES" : "",
                               INK, ui.now + (uint32_t)r * cascade);
        }
        if ((int32_t)(settled - ui.busy_list) > 0) ui.busy_list = settled;
    }
}

static void show_clock(void)
{
    char t[5];
    clock_text(t, local_now());
    ui.busy_clock = set_line(ui.clock, SIZE_M, 4, t, AMBER, ui.now);
}

static const Flight *chosen(void) { return &ui.board.flights[ui.selected_index]; }

/* Centre a text in a bank of at most `most` flaps. The bank gives up one flap when that
 * leaves the same number of blanks on both sides. */
static uint32_t set_bank(int bank, Flap *flaps, int size, int most, const char *in, uint16_t ink, uint32_t start)
{
    char line[D_CITY_LONG + 1];
    int n = (int)strlen(in), cells;
    if (n > most) {         /* prefer cutting at a word */
        for (n = most; n > most / 2 && in[n] != ' '; n--) {}
        if (in[n] != ' ') n = most;
    }
    cells = most - ((most - n) & 1);
    if (ui.cells[bank] != cells) {
        ui.cells[bank] = (uint8_t)cells;
        ui.full = 1;
        memset(flaps, 0, sizeof(Flap) * (unsigned)most);
    }
    memset(line, ' ', sizeof(line));
    memcpy(line + (cells - n) / 2, in, (unsigned)n);
    line[cells] = 0;
    return set_line(flaps, size, cells, line, ink, start);
}

static void show_detail(void)
{
    const Flight *f = chosen();
    uint16_t ink = status_ink(f->status);
    char t[5], est[10] = "EST ";
    const char *word = status_words[f->status];
    clock_text(t, due(f));
    if (!*word) {
        memcpy(est + 4, t, 2); est[6] = ':'; memcpy(est + 7, t + 2, 3);
        word = est;
    }
    ui.busy_detail[0] = set_bank(B_NUMBER, ui.number, SIZE_M, D_NUMBER, f->number, INK, ui.now);
    if (ui.long_city != (strlen(f->city) > D_CITY)) {
        ui.long_city = !ui.long_city;   /* another bank of smaller leaves */
        ui.cells[B_CITY] = 0;
    }
    ui.busy_detail[1] = set_bank(B_CITY, ui.city, ui.long_city ? SIZE_M : SIZE_L, ui.long_city ? D_CITY_LONG : D_CITY,
                                 f->city[0] ? f->city : f->dest, INK, ui.now + 80);
    ui.busy_detail[2] = set_line(ui.time, SIZE_X, D_TIME, t, f->est && f->est / 60 != f->sched / 60 ? AMBER : INK, ui.now + 160);
    ui.busy_detail[3] = set_bank(B_GATE, ui.gate, SIZE_M, D_GATE, f->gate[0] ? f->gate : "-", AMBER, ui.now + 240) + 200;
    set_bank(B_TERM, ui.term, SIZE_M, D_TERM, f->term[0] ? f->term : "-", INK, ui.now + 240);
    set_bank(B_DESK, ui.desk, SIZE_M, D_DESK, f->desk[0] ? f->desk : "-", INK, ui.now + 240);
    ui.busy_detail[4] = set_bank(B_STATUS, ui.status, SIZE_S, D_STATUS, word, ink, ui.now + 320);
}

static void show(uint32_t cascade)
{
    refilter();
    show_clock();
    if (ui.mode == MODE_DETAIL) show_detail();
    show_list(cascade);
    ui.full = 1;
}

static void open_flight(int index)
{
    const Flight *f = &ui.board.flights[index];
    if (ui.mode != MODE_DETAIL) {       /* every bank starts from blank leaves */
        memset(ui.number, 0, sizeof(ui.number)); memset(ui.city, 0, sizeof(ui.city));
        memset(ui.time, 0, sizeof(ui.time)); memset(ui.gate, 0, sizeof(ui.gate));
        memset(ui.term, 0, sizeof(ui.term)); memset(ui.desk, 0, sizeof(ui.desk));
        memset(ui.status, 0, sizeof(ui.status));
    }
    ui.mode = MODE_DETAIL;
    ui.selected_index = index;
    ui.selected_sched = f->sched;
    memcpy(ui.selected, f->number, sizeof(ui.selected));
    show_detail();
    ui.full = ui.rattle = 1;
}

static void close_flight(void)
{
    ui.mode = MODE_LIST;
    ui.page_ms = ui.now + BROWSE_MS;
    memset(ui.list, 0, sizeof(ui.list));
    show(45);
    ui.rattle = 1;
}

static void turn_page(int step, uint32_t hold)
{
    if (ui.pages > 1) {
        ui.page = (uint8_t)((ui.page + ui.pages + step) % ui.pages);
        show_list(70);
        ui.full = ui.rattle = 1;
    }
    ui.page_ms = ui.now + hold;
}

static void neighbour(int step)
{
    int i;
    for (i = 0; i < ui.visible; i++) if (ui.order[i] == ui.selected_index) break;
    if (!ui.visible) return;
    i = i == ui.visible ? 0 : (i + step + ui.visible) % ui.visible;
    ui.page = (uint8_t)(i / ROWS);
    open_flight(ui.order[i]);
}

/* ---- public state machine ---- */
static void percent_text(char out[4], int value)
{
    int n = 0;
    if (value >= 100) out[n++] = '1';
    if (value >= 10) out[n++] = (char)('0' + value / 10 % 10);
    out[n++] = (char)('0' + value % 10);
    out[n] = 0;
}
static void show_digits(int value, uint16_t ink, uint32_t start)
{
    char t[4];
    percent_text(t, value);
    ui.busy_digits = set_line(ui.digits, SIZE_X, 3, t, ink, start);
}

/* The volume takes the whole screen for a moment. It opens under a resting finger, and that
 * same finger can go on to slide. While it is open the two buttons belong to it. */
static void open_volume(void)
{
    memset(ui.digits, 0, sizeof(ui.digits));
    show_digits(ui.volume, ui.volume ? AMBER : DIM, ui.now);
    ui.tuning = ui.slid = ui.full = ui.rattle = 1;
    ui.notice = ui.clicked = 0;
    ui.grip = ui.y1;
    ui.tuned_ms = ui.now;
}
static void close_volume(void)
{
    ui.tuning = 0;
    ui.full = 1;
    ui.page_ms = ui.now + ui.board.page_seconds * 1000u;
}
static void turn_volume(int step)
{
    int v = step > 0 ? ui.volume / VOLUME_STEP * VOLUME_STEP + VOLUME_STEP
                     : (ui.volume + VOLUME_STEP - 1) / VOLUME_STEP * VOLUME_STEP - VOLUME_STEP;
    ui.tuned_ms = ui.now;
    if (v < 0 || v > 100) return;
    ui.volume = (uint8_t)v;
    show_digits(v, v ? AMBER : DIM, ui.now);
    ui.sample_ms = ui.now;              /* let it be heard */
    ui.full = ui.rattle = 1;
}

/* Holding the upper button on past the brightest step asks whether to switch off. The brightness
 * goes back to what it was, and the rest of that hold, or a finger already there, answers nothing. */
static void open_menu(void)
{
    memset(ui.word, 0, sizeof(ui.word));
    ui.busy_word = set_line(ui.word, SIZE_M, D_WORD, "POWER OFF", AMBER, ui.now);
    ui.light = ui.light_before;
    ui.swallow = ui.touching;
    ui.touching = ui.splash = ui.notice = ui.clicked = 0;
    ui.menu = MENU_ASKS;
    ui.menu_ms = ui.now;
    ui.full = ui.rattle = 1;
}
static void close_menu(void)
{
    ui.menu = MENU_CLOSED;
    ui.full = 1;
    ui.page_ms = ui.now + ui.board.page_seconds * 1000u;
}
static void switch_off(void)
{
    ui.menu_ms = ui.now;
    ui.full = 1;
    if (ui.power) return;               /* USB would start it again at once, the screen says so */
    ui.menu = MENU_LEAVES;
    ui.busy_word = set_line(ui.word, SIZE_M, D_WORD, " GOODBYE ", INK, ui.now);
    ui.rattle = 1;
}

/* Plugging in shows the charging screen for a moment. A flat badge stays on it. */
static int charge_screen(void) { return ui.splash || ui.holding; }
static void show_charge(int fresh)
{
    if (fresh || ui.tuning) memset(ui.digits, 0, sizeof(ui.digits));
    if (fresh) ui.charge_ms = ui.now;
    ui.tuning = 0;
    show_digits(ui.percent, INK, ui.now + (fresh ? 150 : 0));
}

void ui_init(const char *name, uint32_t seed)
{
    memset(&ui, 0, sizeof(ui));
    ui.seed = seed | 1;
    strncpy(ui.name, name, sizeof(ui.name) - 1);
    ui.percent = 0xff;
    ui.light = BRIGHTEST;
    ui.volume = ui.set_volume = VOLUME;
    ui.set_light = brightness[BRIGHTEST];
    set_line(ui.list[1], SIZE_S, COLS, "    F I D S", INK, 200);
    set_line(ui.list[2], SIZE_S, COLS, "  WAITING FOR", INK, 500);
    ui.busy_list = set_line(ui.list[3], SIZE_S, COLS, "  FLIGHT DATA", AMBER, 800);
    ui.full = 1;
}

void ui_power(int percent, int state, int holding)
{
    int plugged = ui.percent != 0xff && !ui.power && state, held = ui.holding;
    if (percent > 100) percent = 100;
    if (ui.percent == percent && ui.power == state && held == !!holding) return;
    ui.percent = (uint8_t)percent;
    ui.power = (uint8_t)state;
    ui.holding = !!holding;
    if (plugged && !held) ui.splash = 1;
    if (plugged || held != ui.holding) ui.input_ms = ui.now;
    if (held != ui.holding) ui.dark = 0;                            /* too flat to start, or starting now */
    if (!state || held || ui.holding) ui.splash = 0;
    if (ui.menu != MENU_OFF && charge_screen()) ui.menu = MENU_CLOSED;
    if (charge_screen()) show_charge(ui.holding ? !held : plugged);
    ui.full = 1;
}

void ui_board(const Board *board, uint32_t now)
{
    int i, first = !ui.has_board;
    ui.now = now;
    ui.board = *board;
    ui.base_ms = now;
    ui.minute = local_now() / 60;
    if (first) {
        ui.has_board = 1;
        ui.mode = MODE_LIST;
        ui.dark = 0;                    /* the wait is over */
        ui.input_ms = now;
        ui.page_ms = now + board->page_seconds * 1000u;
    }
    if (ui.mode == MODE_DETAIL) {       /* follow the same flight across refreshes */
        for (i = 0; i < board->count; i++)
            if (board->flights[i].sched == ui.selected_sched && !strcmp(board->flights[i].number, ui.selected)) break;
        if (i == board->count) { close_flight(); ui.rattle = 0; return; }
        ui.selected_index = i;
    }
    show(first ? 90 : 45);
}

void ui_link(int connected)
{
    if (ui.connected != !!connected) { ui.connected = !!connected; ui.full = 1; }
}

int ui_take_refresh(void) { int r = ui.refresh; ui.refresh = 0; return r; }
int ui_mode(void) { return ui.mode; }

static void tap(int x, int y)
{
    int row = (y - ROW_TOP) / ROW_PITCH;
    (void)x;
    if (ui.mode == MODE_DETAIL) { close_flight(); return; }
    if (ui.mode != MODE_LIST) return;
    if (y < ROW_TOP - 8) { ui.refresh = 1; return; }          /* header: ask the sender for fresh data */
    if (y >= ROW_TOP + ROWS * ROW_PITCH + 4) { turn_page(1, BROWSE_MS); return; }
    if (row < 0) row = 0;
    if (row >= ROWS) row = ROWS - 1;
    if (ui.row_flight[row] != 0xff && ui.visible) open_flight(ui.row_flight[row]);
}

void ui_touch(uint32_t now, int down, int x, int y)
{
    int dx, dy;
    ui.now = now;
    if (!ui_lit()) ui.tuning = 0;
    if (down && (!ui_lit() || ui.menu == MENU_LEAVES)) { ui.swallow = 1; ui.touching = 0; }     /* a pocket must not wake it */
    if (down && ui.splash) { ui.splash = ui.dark = 0; ui.swallow = 1; ui.full = 1; ui.input_ms = now; }  /* this touch only closes it */
    if (ui.swallow) { ui.swallow = !!down; return; }
    if (down) {
        if (!ui.touching) { ui.touching = 1; ui.x0 = (int16_t)x; ui.y0 = ui.grip = (int16_t)y; ui.touch_ms = now; ui.slid = 0; }
        ui.x1 = (int16_t)x; ui.y1 = (int16_t)y;
        ui.input_ms = now;
        if (ui.menu) ui.menu_ms = now;
        if (!ui.tuning) return;
        ui.tuned_ms = now;
        for (; ui.grip - y >= VOLUME_PX; ui.grip -= VOLUME_PX) { ui.slid = 1; turn_volume(1); }
        for (; y - ui.grip >= VOLUME_PX; ui.grip += VOLUME_PX) { ui.slid = 1; turn_volume(-1); }
        return;
    }
    if (!ui.touching) return;
    ui.touching = 0;
    ui.input_ms = now;
    dx = ui.x1 - ui.x0; dy = ui.y1 - ui.y0;
    if (ui.menu) {
        if (dx * dx + dy * dy >= 24 * 24) return;
        if (ui.x0 >= PILL_LEFT && ui.x0 < PILL_LEFT + PILL_W && ui.y0 >= PILL_OFF && ui.y0 < PILL_OFF + PILL_H) switch_off();
        else close_menu();
        return;
    }
    if (ui.tuning) {
        ui.tuned_ms = now;
        if (!ui.slid && dx * dx + dy * dy < 24 * 24 && now - ui.touch_ms < HOLD_MS) close_volume();
        return;
    }
    if (dx * dx + dy * dy < 24 * 24) {
        if (now - ui.touch_ms < HOLD_MS + 60) tap(ui.x0, ui.y0);
    } else if (ui.mode == MODE_LIST) {
        int along = dx * dx > dy * dy ? dx : dy;
        turn_page(along < 0 ? 1 : -1, BROWSE_MS);
    } else if (ui.mode == MODE_DETAIL) {
        if (dx * dx > dy * dy) neighbour(dx < 0 ? 1 : -1);
        else close_flight();
    }
}

int ui_off(void) { return ui.menu == MENU_OFF; }
int ui_lit(void) { return !ui_off() && (!ui.dark || ui.splash); }
int ui_brightness(void) { return brightness[ui.light]; }
int ui_volume(void) { return ui.volume; }

void ui_settings(int light, int volume)
{
    int i;
    if (light != ui.set_light) {
        ui.set_light = (uint8_t)light;
        for (i = 0; i < BRIGHTEST && 2 * light > brightness[i] + brightness[i + 1]; i++) {}
        ui.light = (uint8_t)i;
    }
    if (volume != ui.set_volume) {
        ui.set_volume = ui.volume = (uint8_t)volume;
        if (ui.tuning) { show_digits(volume, volume ? AMBER : DIM, ui.now); ui.full = 1; }
    }
}

/* Heard is only what the user sets in motion: a page, a flight, the way back, the volume. Pages
 * that turn by themselves, the clock, the battery and new data move without a sound. The speaker
 * needs a moment, so look ahead. */
int ui_leaves(void)
{
    uint32_t from = ui.heard_ms, to = ui.now + LEAD_MS;
    int n = 0, moving = 0, r;
    ui.heard_ms = to;
    if (!ui.rattle) return -1;
    if (!ui_lit() || charge_screen()) { ui.rattle = 0; return -1; }
    if ((int32_t)(to - from) < 0 || to - from > 1000) from = to;
    if (ui.menu) {
        n = landed(ui.word, D_WORD, from, to, &moving);
    } else if (ui.tuning) {
        n = landed(ui.digits, 3, from, to, &moving);
        if (ui.now - ui.sample_ms < SAMPLE_MS) { n += 6; moving = 1; }
    } else if (ui.mode == MODE_DETAIL) {
        n = landed(ui.number, ui.cells[B_NUMBER], from, to, &moving) + landed(ui.city, ui.cells[B_CITY], from, to, &moving)
          + landed(ui.time, D_TIME, from, to, &moving) + landed(ui.gate, ui.cells[B_GATE], from, to, &moving)
          + landed(ui.term, ui.cells[B_TERM], from, to, &moving) + landed(ui.desk, ui.cells[B_DESK], from, to, &moving)
          + landed(ui.status, ui.cells[B_STATUS], from, to, &moving);
    } else {
        for (r = 0; r < ROWS; r++) n += landed(ui.list[r], COLS, from, to, &moving);
    }
    ui.rattle = (uint8_t)moving;
    return n;
}

static void notice(int what)
{
    ui.notice = (uint8_t)what;
    ui.notice_ms = ui.now;
    ui.splash = ui.dark = 0;
    ui.full = 1;
}

/* The screen goes dark by itself after a while without input. A flat badge that charges
 * first shows its ring only briefly: the light runs from the cell and can take more than
 * the trickle charge gives. */
static uint32_t light_ms(void)
{
    int low = !ui.power && ui.percent <= STAY_PERCENT, never = ui.board.screen_seconds == BOARD_STAY;
    if (ui.holding) return HOLDING_MS;
    if ((ui.stay || never) && !low) return 0;                       /* the last bit is for the rescue mode */
    return (ui.has_board && !never ? ui.board.screen_seconds : BOARD_SCREEN_S) * 1000u;
}

/* The upper button switches the screen, twice in a row keeps it on. A press on a lit
 * screen waits for a possible second one. The lower button goes to the next page or flight.
 * Held, the upper one makes the screen brighter and the lower one darker, step by step.
 * Either one lights a dark screen, and the rest of that hold does nothing.
 * While the volume is open both change that instead, pressed or held.
 * Held for 3.5 s the upper one asks about switching off, then it means yes and the lower one no. */
void ui_button(uint32_t now, int button, int held)
{
    ui.now = now;
    ui.input_ms = now;
    if (ui.menu) {
        if (held || ui.menu != MENU_ASKS) return;
        if (button == BUTTON_SCREEN) switch_off(); else close_menu();
        return;
    }
    if (held <= 1) ui.light_before = ui.light;
    if (ui.tuning && ui_lit()) { turn_volume(button == BUTTON_SCREEN ? 1 : -1); return; }
    if (held == BUTTON_HELD_OFF && button == BUTTON_SCREEN && !ui.holding && ui_lit()) { open_menu(); return; }
    if (held > 1 && (ui.woke || ui.holding || !ui_lit())) return;
    ui.woke = !ui_lit();
    if (held && !ui.woke && !ui.holding) {
        if (button == BUTTON_SCREEN) ui.light += ui.light < BRIGHTEST;
        else ui.light -= ui.light > 0;
        notice(NOTICE_BRIGHTNESS);
        return;
    }
    if (button == BUTTON_SCREEN && !ui.holding) {
        if (ui.clicked && now - ui.click_ms <= DOUBLE_MS) {
            ui.clicked = 0;
            ui.stay = !ui.stay;
            notice(NOTICE_SCREEN);
            return;
        }
        ui.clicked = 1;
        ui.click_ms = now;
        ui.was_lit = (uint8_t)ui_lit();
        if (ui_lit()) { ui.touching = 0; return; }                  /* ui_tick switches it off */
    }
    if (!ui_lit()) {
        ui.dark = 0;
        ui.refresh = 1;                 /* the sender may have saved downloads meanwhile */
        if (ui.mode == MODE_LIST) { ui.page = 0; close_flight(); }  /* flaps in, next departures first */
        ui.full = 1;
        return;
    }
    if (button == BUTTON_SCREEN) { ui.dark = 1; return; }
    if (ui.splash) { ui.splash = ui.dark = 0; ui.full = 1; return; }
    if (ui.mode == MODE_LIST) {
        turn_page(1, BROWSE_MS);
    } else if (ui.mode == MODE_DETAIL) {
        neighbour(1);
    }
}

int ui_tick(uint32_t now, UiRect d[UI_DIRTY_MAX])
{
    int n = 0, r, i;
    uint8_t lamp;
    uint32_t before = ui.now;
    ui.now = now;
    if (ui.has_board) {
        uint32_t minute = local_now() / 60;
        if (minute != ui.minute) {
            uint8_t visible = ui.visible;
            ui.minute = minute;
            refilter();
            show_clock();
            if (ui.visible != visible && ui.mode == MODE_LIST) show_list(45);
            ui.full = 1;                /* countdown ring, stale marker and page label */
        }
        if (ui.mode == MODE_LIST && ui_lit() && !ui.tuning && !ui.menu && (int32_t)(now - ui.page_ms) >= 0) { turn_page(1, ui.board.page_seconds * 1000u); ui.rattle = 0; }
        if (ui.mode == MODE_DETAIL && now - ui.input_ms > DETAIL_IDLE_MS) { close_flight(); ui.rattle = 0; }
    }
    if (ui.touching && !ui.tuning && !ui.menu && !ui.slid && !charge_screen() && ui_lit() && now - ui.touch_ms >= HOLD_MS) {
        int dx = ui.x1 - ui.x0, dy = ui.y1 - ui.y0;
        ui.slid = 1;                    /* only once per touch */
        if (dx * dx + dy * dy < 24 * 24) open_volume();
    }
    if (ui.tuning && !ui.touching && now - ui.tuned_ms > VOLUME_MS) close_volume();
    if (ui.menu == MENU_ASKS && !ui.touching && now - ui.menu_ms > MENU_MS) close_menu();
    if (ui.menu == MENU_LEAVES && now - ui.menu_ms > FAREWELL_MS) ui.menu = MENU_OFF;
    if (ui.splash && now - ui.charge_ms >= SPLASH_MS) { ui.splash = 0; ui.full = 1; }
    if (ui.notice && now - ui.notice_ms > NOTICE_MS) { ui.notice = 0; ui.full = 1; }
    if (ui.clicked && now - ui.click_ms > DOUBLE_MS) {
        ui.clicked = 0;
        if (ui.was_lit) { ui.dark = 1; ui.splash = 0; ui.stay = 0; }
    }
    if (!ui.dark && light_ms() && now - ui.input_ms > light_ms()) ui.dark = 1;
    if (!ui_lit()) {
        ui.tuning = 0;
        if (!ui_off()) ui.menu = MENU_CLOSED;
        return 0;
    }     /* nothing may reach a sleeping panel */
    if (ui.full) {
        ui.full = 0;
        ui.lamp = (uint8_t)(now / 500 & 1);
        d[0] = (UiRect){0, 0, SIDE, SIDE};
        return 1;
    }
    /* Repaint one extra frame after settling, using the previous tick time. */
    if (charge_screen()) {
        if ((int32_t)(ui.charge_ms + SWEEP_MS + 40 - before) > 0) d[n++] = (UiRect){44, 34, 272, 282};
        else {
            if ((int32_t)(ui.busy_digits - before) > 0) d[n++] = (UiRect){100, 149, 160, 62};
            if (ui.holding) d[n++] = (UiRect){160, 36, 40, 40};
        }
        return n;
    }
    if (ui.menu) {
        if ((int32_t)(ui.busy_word - before) > 0) d[n++] = (UiRect){WORD_LEFT, WORD_TOP, D_WORD * 22, 36};
        return n;
    }
    if (ui.tuning) {
        if ((int32_t)(ui.busy_digits - before) > 0) d[n++] = (UiRect){100, 149, 160, 62};
        return n;
    }
    if (ui.mode != MODE_DETAIL) {
        if ((int32_t)(ui.busy_list - before) > 0)
            for (r = 0; r < ROWS; r++) {
                for (i = 0; i < COLS; i++) {
                    const Flap *f = &ui.list[r][i];
                    if ((int32_t)(f->start + f->steps * FLIP_MS + 40 - before) > 0) break;
                }
                if (i < COLS) d[n++] = (UiRect){ROW_LEFT - 12, (int16_t)(ROW_TOP + r * ROW_PITCH), SIDE - 2 * (ROW_LEFT - 12), 28};
            }
        if ((int32_t)(ui.busy_clock - before) > 0) d[n++] = (UiRect){126, CLOCK_TOP, 108, 36};
        lamp = (uint8_t)(now / 500 & 1);
        if (lamp != ui.lamp && ui.mode == MODE_LIST) {
            ui.lamp = lamp;
            for (r = 0; r < ROWS && n < UI_DIRTY_MAX; r++)
                if (ui.row_flight[r] != 0xff && blinking(ui.board.flights[ui.row_flight[r]].status))
                    d[n++] = (UiRect){ROW_LEFT + 294, (int16_t)(ROW_TOP + r * ROW_PITCH), 14, 28};
        }
    } else {
        static const UiRect banks[5] = {{102, 44, 156, 36}, {36, 100, 290, 44}, {84, 152, 192, 62}, {50, 238, 260, 36}, {82, 284, 196, 28}};
        for (i = 0; i < 5; i++) if ((int32_t)(ui.busy_detail[i] - before) > 0) d[n++] = banks[i];
    }
    return n;
}

/* ---- painting ---- */
static void colon(int x, int y, int h, int r, uint16_t c)
{
    disc(x, y + h / 3, r, c);
    disc(x, y + h * 2 / 3, r, c);
}

static uint16_t battery_ink(void) { return ui.power ? GREEN : ui.percent <= 10 ? RED : ui.percent <= 20 ? AMBER : GREEN; }

/* Answers a double press, in place of the small print. */
static void paint_notice(void)
{
    char t[] = "SCREEN OFF AFTER 00000 S", b[16] = "BRIGHTNESS ";
    uint32_t s = light_ms() / 1000;
    int n = 17, unit = 10000;
    if (s) {
        while (unit > 1 && s < (uint32_t)unit) unit /= 10;
        for (; unit; unit /= 10) t[n++] = (char)('0' + s / unit % 10);
        memcpy(t + n, " S", 3);
    }
    percent_text(b + 11, brightness[ui.light]);
    strcat(b, "%");
    centred(180, 318, ui.notice == NOTICE_BRIGHTNESS ? b : s ? t : "SCREEN STAYS ON", 0, 1, AMBER);
}

/* Along the bezel: the battery at the bottom fills from left to right, the pages sit
 * on the right like the scroll mark of a watch, one stroke each. */
enum { EDGE_IN = 684, EDGE_OUT = 704, BATTERY_ARC = 32, PAGE_ARC = 7, PAGE_STEP = 11 };

static void paint_battery(void)
{
    uint16_t c = battery_ink();
    char t[6];
    int n, x;
    if (ui.percent == 0xff || dst.b <= 318) return;
    arc(720, 720, EDGE_IN, EDGE_OUT, 180 - BATTERY_ARC, 180 + BATTERY_ARC, shade(c, 8));
    if (ui.percent) arc(720, 720, EDGE_IN, EDGE_OUT, 180 + BATTERY_ARC - 2 * BATTERY_ARC * ui.percent / 100, 180 + BATTERY_ARC, c);
    percent_text(t, ui.percent);
    n = (int)strlen(t); t[n] = '%'; t[n + 1] = 0;
    x = 180 - (text_width(t, 0, 0) - (ui.power ? 10 : 0)) / 2;
    text(x, 333, t, 0, 0, ui.power || ui.percent <= 20 ? c : DIM);
    if (ui.power) bolt(x - 7, 342, 12, c);
}

static void paint_pages(void)
{
    int i, a = 90 - ((ui.pages - 1) * PAGE_STEP + PAGE_ARC) / 2;
    if (ui.pages < 2 || dst.r <= 330) return;
    for (i = 0; i < ui.pages; i++, a += PAGE_STEP) arc(720, 720, EDGE_IN, EDGE_OUT, a, a + PAGE_ARC, i == ui.page ? INK : FAINT);
}

/* The number is centred, the sign hangs beside it. */
static void paint_digits(int value)
{
    char t[4];
    int n, x;
    percent_text(t, value);
    n = (int)strlen(t);
    x = 180 - n * 42 / 2;
    draw_line(ui.digits, x, 149, SIZE_X, n);
    text(x + n * 42 + 3, 190, "%", 1, 0, DIM);
}

static void paint_volume(void)
{
    uint16_t c = ui.volume ? AMBER : DIM;
    gauge(720, 720, 456, 520, 19, ui.volume, c, shade(AMBER, 7));
    loudspeaker(!ui.volume ? 187 : ui.volume <= 50 ? 183 : 180, 58, 30, !ui.volume ? 0 : ui.volume <= 50 ? 1 : 2, c);
    paint_digits(ui.volume);
    centred(180, 224, ui.volume ? "VOLUME" : "MUTED", 1, 3, INK);
    centred(180, 250, "SLIDE UP OR DOWN", 0, 1, DIM);
}

/* The two choices stand where the two buttons are: the upper one and the lower one. */
static void paint_pill(int y, const char *what, const char *button, uint16_t face)
{
    disc(PILL_LEFT + PILL_H / 2, y + PILL_H / 2, PILL_H * 2, face);
    disc(PILL_LEFT + PILL_W - PILL_H / 2, y + PILL_H / 2, PILL_H * 2, face);
    fill(PILL_LEFT + PILL_H / 2, y, PILL_W - PILL_H, PILL_H + 1, face);
    centred(180, y + 7, what, 1, 2, INK);
    centred(180, y + 32, button, 0, 1, mix(face, INK, 18));
}
static void paint_menu(void)
{
    uint16_t c = ui.menu == MENU_ASKS ? AMBER : DIM;
    arc(720, 240, 58, 72, 40, 320, c);
    fill(178, 40, 4, 20, c);
    draw_line(ui.word, WORD_LEFT, WORD_TOP, SIZE_M, D_WORD);
    if (ui.menu != MENU_ASKS) return;
    if (ui.power) {
        centred(180, 164, "UNPLUG USB FIRST", 1, 1, INK);
        centred(180, 192, "IT STAYS ON WHILE CHARGING", 0, 1, DIM);
    } else paint_pill(PILL_OFF, "SWITCH OFF", "UPPER BUTTON", RGB(168, 40, 34));
    paint_pill(PILL_BACK, "CANCEL", "LOWER BUTTON", RGB(48, 48, 52));
}

static void paint_charge(void)
{
    uint32_t e = ui.now - ui.charge_ms, wave = ui.now % 2048;
    uint16_t c = battery_ink();
    int shown = ui.percent, left;
    if (e < SWEEP_MS) {                 /* the ring runs up and slows down towards the value */
        left = 1024 - (int)(e * 1024 / SWEEP_MS);
        shown -= shown * (left * left / 1024 * left / 1024) / 1024;
    }
    gauge(720, 720, 456, 520, 13, shown, c, shade(c, 7));
    if (ui.power) bolt(180, 58, 34, shade(c, ui.holding ? 14 + (unsigned)(wave < 1024 ? wave : 2047 - wave) * 18 / 1023 : 32));
    paint_digits(ui.percent);
    if (ui.holding) centred(180, 118, "LOW BATTERY", 1, 2, AMBER);
    centred(180, 224, ui.power == 2 ? "CHARGED" : ui.power ? "CHARGING" : "PLUG IN", 1, 3, INK);
    if (ui.holding) centred(180, 250, "STARTS BY ITSELF", 0, 1, DIM);
}

static void paint_list(void)
{
    static const struct { int16_t x; const char *s; } heads[] = {{36, "TIME"}, {128, "FLIGHT"}, {208, "TO"}, {264, "GATE"}};    /* centres */
    int r, i;
    char t[5], foot[40];
    if (dst.t < ROW_TOP) {
        centred(180, 24, ui.mode == MODE_BOOT ? "FLIGHT INFORMATION" : "DEPARTURES", 1, 3, INK);
        centred(180, 50, ui.mode == MODE_BOOT ? ui.name : ui.board.airport, 0, 1, AMBER);
        if (ui.mode == MODE_LIST && ui.visible)
            for (i = 0; i < 4; i++) centred(ROW_LEFT + heads[i].x, 74, heads[i].s, 0, 1, DIM);
    }
    for (r = 0; r < ROWS; r++) {
        int y = ROW_TOP + r * ROW_PITCH;
        const Flap *f = ui.list[r];
        if (hidden(0, y, SIDE, 28)) continue;
        if (ui.mode == MODE_BOOT || !ui.visible) { draw_line(f, WIDE_LEFT, y, SIZE_S, WIDE); continue; }
        draw_line(f, ROW_LEFT, y, SIZE_S, 2);
        draw_line(f + 2, ROW_LEFT + 40, y, SIZE_S, 2);
        draw_line(f + 4, ROW_LEFT + 80, y, SIZE_S, 6);
        draw_line(f + 10, ROW_LEFT + 184, y, SIZE_S, 3);
        draw_line(f + 13, ROW_LEFT + 240, y, SIZE_S, 3);
        if (ui.row_flight[r] != 0xff) {
            uint8_t s = ui.board.flights[ui.row_flight[r]].status;
            uint16_t c = s == ST_SCHEDULED ? FAINT : status_ink(s);
            colon(ROW_LEFT + 35, y, 28, 6, f[0].ink);
            disc(ROW_LEFT + 300, y + 14, 16, blinking(s) && (ui.now / 500 & 1) ? BEZEL : c);
        }
    }
    if (dst.b > CLOCK_TOP && ui.mode == MODE_LIST) {
        int old = stale();
        draw_line(ui.clock, 130, CLOCK_TOP, SIZE_M, 2);
        draw_line(ui.clock + 2, 188, CLOCK_TOP, SIZE_M, 2);
        colon(181, CLOCK_TOP, 36, 8, AMBER);
        clock_text(t, ui.board.fetched);
        memcpy(foot, old ? "STALE " : ui.board.flags & BOARD_DEMO ? "DEMO  " : "UPD   ", 6);
        i = old ? 6 : ui.board.flags & BOARD_DEMO ? 5 : 4;
        foot[i++] = t[0]; foot[i++] = t[1]; foot[i++] = ':'; foot[i++] = t[2]; foot[i++] = t[3]; foot[i] = 0;
        i = 186 - text_width(foot, 0, 1) / 2;
        if (!ui.notice) {
            text(i, 318, foot, 0, 1, old ? RED : DIM);
            disc(i - 9, 327, 12, ui.connected ? GREEN : old ? RED : FAINT);
        }
    }
    if (ui.notice) paint_notice();
    if (ui.mode == MODE_LIST) paint_pages();
    paint_battery();
}

static void paint_detail(void)
{
    const Flight *f = chosen();
    /* Whole minutes, so it only changes together with the clock and a full repaint. */
    int32_t left = (int32_t)(due(f) / 60) - (int32_t)(local_now() / 60);
    uint16_t ink = status_ink(f->status);
    char t[5], line[40];
    /* One full turn is an hour: the ring empties as the time approaches. */
    ring(f->status == ST_DEPARTED || left <= 0 ? 0 : left >= 60 ? 360 : left * 6, ink == INK ? AMBER : ink);
    centred(180, 22, "DEPARTURE TO", 0, 2, DIM);
    draw_bank(ui.number, 180, 44, SIZE_M, ui.cells[B_NUMBER]);
    centred(180, 81, f->airline, 0, 1, AMBER);
    if (ui.long_city) draw_bank(ui.city, 180, 104, SIZE_M, ui.cells[B_CITY]);
    else draw_bank(ui.city, 180, 100, SIZE_L, ui.cells[B_CITY]);
    draw_line(ui.time, 88, 152, SIZE_X, 2);
    draw_line(ui.time + 2, 189, 152, SIZE_X, 2);
    colon(180, 152, 62, 13, ui.time[0].ink);
    if (f->est && f->est / 60 != f->sched / 60) {
        clock_text(t, f->sched);
        memcpy(line, t, 2); line[2] = ':'; memcpy(line + 3, t + 2, 3);
        centred(180 + SIDE_NOTE, 175, line, 0, 0, DIM);
        fill(180 + SIDE_NOTE - text_width(line, 0, 0) / 2 - 3, 184, text_width(line, 0, 0) + 6, 1, DIM);
    }
    if (left > 0 && left < 1000 && f->status != ST_DEPARTED && f->status != ST_CANCELLED) {
        int n = 0, v = (int)left;
        if (v >= 100) line[n++] = (char)('0' + v / 100);
        if (v >= 10) line[n++] = (char)('0' + v / 10 % 10);
        line[n++] = (char)('0' + v % 10); line[n] = 0;
        centred(180 - SIDE_NOTE, 163, line, 1, 0, INK);
        centred(180 - SIDE_NOTE, 185, "MIN", 0, 1, DIM);
    }
    centred(180 - COLUMN, 219, "GATE", 0, 1, DIM);
    centred(180, 219, "TERMINAL", 0, 1, DIM);
    centred(180 + COLUMN, 219, "CHECK-IN", 0, 1, DIM);
    draw_bank(ui.gate, 180 - COLUMN, 238, SIZE_M, ui.cells[B_GATE]);
    draw_bank(ui.term, 180, 238, SIZE_M, ui.cells[B_TERM]);
    draw_bank(ui.desk, 180 + COLUMN, 238, SIZE_M, ui.cells[B_DESK]);
    draw_bank(ui.status, 180, 284, SIZE_S, ui.cells[B_STATUS]);
    if (ui.notice) paint_notice();
    else if (f->share[0]) centred(180, 317, f->share, 0, 1, DIM);
}

void ui_paint(uint16_t *pixels, int stride, int left, int top, int width, int height)
{
    dst.p = pixels; dst.stride = stride;
    dst.l = left; dst.t = top; dst.r = left + width; dst.b = top + height;
    fill(left, top, width, height, PANEL);
    if (charge_screen()) paint_charge(); else if (ui.menu) paint_menu(); else if (ui.tuning) paint_volume(); else if (ui.mode == MODE_DETAIL) paint_detail(); else paint_list();
}
