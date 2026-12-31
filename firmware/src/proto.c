#include "proto.h"
#include <string.h>

enum { PROTOCOL_VERSION = 2 };

int proto_send(Proto *p, uint8_t cmd, const uint8_t *data, unsigned size)
{
    uint8_t packet[FRAME_HEAD + 64], sum = 0;
    unsigned i;
    if (size > 64) return -1;
    packet[0] = 0x9e;
    packet[2] = p->serial++;
    packet[3] = cmd;
    packet[4] = (uint8_t)size;
    packet[5] = 0;
    if (size) memcpy(packet + FRAME_HEAD, data, size);
    for (i = 2; i < size + FRAME_HEAD; i++) sum += packet[i];
    packet[1] = sum;
    return p->send(packet, size + FRAME_HEAD);
}

static void answer(Proto *p, uint8_t cmd, uint8_t code)
{
    if (code == RC_OK) p->accepted++; else p->rejected++;
    proto_send(p, cmd, &code, 1);
}

uint32_t proto_crc32(const uint8_t *data, unsigned size)
{
    uint32_t crc = 0xffffffffu;
    int i;
    while (size--) {
        crc ^= *data++;
        for (i = 0; i < 8; i++) crc = crc >> 1 ^ (crc & 1 ? 0xedb88320u : 0);
    }
    return ~crc;
}

static uint32_t le32(const uint8_t *b)
{
    return b[0] | (uint32_t)b[1] << 8 | (uint32_t)b[2] << 16 | (uint32_t)b[3] << 24;
}

static void handle(Proto *p, uint8_t cmd, const uint8_t *b, unsigned n)
{
    uint8_t code = RC_OK, reply[64];
    unsigned offset;
    switch (cmd) {
    case CMD_HELLO:
        reply[0] = PROTOCOL_VERSION;
        reply[1] = BOARD_FLIGHTS;
        reply[2] = FEATURE_SETTINGS | FEATURE_CHINESE | FEATURE_STOP | FEATURE_LONG;
        reply[3] = (uint8_t)p->characters;
        reply[4] = (uint8_t)(p->characters >> 8);
        proto_send(p, cmd, reply, 5);
        return;
    case CMD_DIAG:
        proto_send(p, cmd, reply, p->diag ? p->diag(reply, sizeof(reply)) : 0);
        return;
    case CMD_BEGIN:
        if (n != 2) { code = RC_LENGTH; break; }
        p->total = b[0] | (unsigned)b[1] << 8;
        p->received = 0;
        p->open = p->total >= BOARD_HEADER && p->total <= BOARD_BYTES;
        if (!p->open) code = RC_LENGTH;
        break;
    case CMD_DATA:                      /* silent on success, the commit reports the result */
        if (n < 3) { code = RC_LENGTH; break; }
        offset = b[0] | (unsigned)b[1] << 8;
        if (!p->open || offset != p->received || n - 2 > p->total - offset) {
            p->open = 0;
            code = RC_STATE;
            break;
        }
        memcpy(p->payload + offset, b + 2, n - 2);
        p->received += n - 2;
        return;
    case CMD_COMMIT:
        if (n != 4) code = RC_LENGTH;
        else if (!p->open || p->received != p->total) code = RC_STATE;
        else if (proto_crc32(p->payload, p->total) != le32(b)) code = RC_CHECKSUM;
        else if (board_parse(&p->parsed, p->payload, p->total)) code = RC_CONTENT;
        else p->board(&p->parsed);
        p->open = 0;
        break;
    case CMD_SETTINGS:                  /* later versions may append more */
        if (n < 2) code = RC_LENGTH;
        else if (!b[0] || b[0] > 100 || b[1] > 100) code = RC_CONTENT;
        else p->settings(b[0], b[1]);
        break;
    default:
        code = RC_UNKNOWN;
    }
    answer(p, cmd, code);
}

void proto_reset(Proto *p)
{
    p->used = p->total = p->received = 0;
    p->open = 0;
}

void proto_feed(Proto *p, const uint8_t *data, unsigned size)
{
    unsigned need, i;
    uint8_t sum;
    while (size--) {
        uint8_t byte = *data++;
        if (!p->used && byte != 0x9e) continue;
        p->rx[p->used++] = byte;
        while (p->used >= FRAME_HEAD) {
            need = FRAME_HEAD + p->rx[4] + ((unsigned)p->rx[5] << 8);
            if (need <= FRAME_MAX) {
                if (p->used < need) break;
                for (sum = 0, i = 2; i < need; i++) sum += p->rx[i];
                if (sum == p->rx[1]) {
                    handle(p, p->rx[3], p->rx + FRAME_HEAD, need - FRAME_HEAD);
                    p->used = 0;        /* bytes arrive one at a time, nothing follows */
                    break;
                }
            }
            p->rejected++;              /* resynchronise on the next start byte */
            for (i = 1; i < p->used && p->rx[i] != 0x9e; i++) {}
            p->used -= i;
            memmove(p->rx, p->rx + i, p->used);
        }
    }
}
