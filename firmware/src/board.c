#include "board.h"
#include <string.h>

static uint32_t le32(const uint8_t *p)
{
    return p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

/* Fixed field, printable ASCII, NUL padded. Lower case is kept for labels. A name may also hold
 * UTF-8 from U+3000 to U+9FFF, three bytes each and never cut off. */
static int field(char *out, const uint8_t *in, unsigned size, int name)
{
    unsigned i, end = 0;
    for (i = 0; i < size; i++) {
        if (!in[i]) end = 1;
        else if (name && !end && in[i] >= 0xe3 && in[i] <= 0xe9 && i + 2 < size &&
                 (in[i + 1] & 0xc0) == 0x80 && (in[i + 2] & 0xc0) == 0x80) {
            out[i] = (char)in[i];
            out[i + 1] = (char)in[i + 1];
            i += 2;
        }
        else if (end || in[i] < 32 || in[i] > 126) return -1;
        out[i] = (char)in[i];
    }
    out[size] = 0;
    return 0;
}

int board_parse(Board *out, const uint8_t *data, unsigned size)
{
    unsigned i, count;
    int bad = 0, names;
    if (size < BOARD_HEADER || data[0] != 'F' || data[1] != '1' || data[2] != 1) return -1;
    count = data[10];
    if (count > BOARD_FLIGHTS || data[11] != BOARD_RECORD ||
        size != BOARD_HEADER + count * BOARD_RECORD) return -1;
    memset(out, 0, sizeof(*out));
    out->flags = data[3];
    names = out->flags & BOARD_CHINESE;
    out->local = le32(data + 4);
    out->page_seconds = (uint16_t)(data[8] | data[9] << 8);
    out->count = (uint8_t)count;
    bad |= field(out->iata, data + 12, 4, 0);
    bad |= field(out->airport, data + 16, 24, names);
    out->stale_seconds = (uint16_t)(data[40] | data[41] << 8);
    out->screen_seconds = (uint16_t)(data[42] | data[43] << 8);
    out->fetched = le32(data + 44);
    for (i = 0; i < count; i++) {
        const uint8_t *r = data + BOARD_HEADER + i * BOARD_RECORD;
        Flight *f = &out->flights[i];
        f->sched = le32(r);
        f->est = le32(r + 4);
        f->status = r[8];
        if (f->status >= ST_COUNT) return -1;
        bad |= field(f->number, r + 10, 8, 0);
        bad |= field(f->dest, r + 18, 4, 0);
        bad |= field(f->gate, r + 22, 5, 0);
        bad |= field(f->term, r + 27, 4, 0);
        bad |= field(f->desk, r + 31, 8, 0);
        bad |= field(f->city, r + 39, 24, names);
        bad |= field(f->airline, r + 63, 24, names);
        bad |= field(f->stop, r + 87, 24, names);
        bad |= field(f->share, r + 111, 16, names);
    }
    if (out->page_seconds < 4) out->page_seconds = 4;
    if (!out->screen_seconds) out->screen_seconds = BOARD_SCREEN_S;     /* older senders */
    if (out->screen_seconds < 10) out->screen_seconds = 10;
    return bad ? -1 : 0;
}
