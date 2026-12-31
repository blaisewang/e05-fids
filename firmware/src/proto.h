#ifndef FIDS_PROTO_H
#define FIDS_PROTO_H
#include "board.h"

/* Open upload protocol, version 2. See docs/protocol.md.
 * Frame: 9E sum serial cmd len16 data. sum covers serial..data. */
enum { FRAME_MAX = 512, FRAME_HEAD = 6 };
enum { CMD_HELLO = 0x10, CMD_BEGIN = 0x20, CMD_DATA = 0x21, CMD_COMMIT = 0x22,
       CMD_DIAG = 0x30, CMD_REFRESH = 0x40, CMD_SETTINGS = 0x50 };
enum { FEATURE_SETTINGS = 1, FEATURE_CHINESE = 2, FEATURE_STOP = 4, FEATURE_LONG = 8 };     /* third byte of the HELLO reply */
enum { RC_OK, RC_LENGTH, RC_STATE, RC_CHECKSUM, RC_CONTENT, RC_UNKNOWN };

typedef struct Proto {
    int (*send)(const uint8_t *data, unsigned size);
    void (*board)(const Board *board);
    unsigned (*diag)(uint8_t *out, unsigned size);
    void (*settings)(uint8_t brightness, uint8_t volume);
    uint8_t rx[FRAME_MAX], serial, open;
    unsigned used, total, received;
    uint32_t rejected, accepted;
    uint16_t characters;        /* Chinese ones in the font, so that the sender knows which */
    uint8_t payload[BOARD_BYTES];
    Board parsed;
} Proto;

void proto_reset(Proto *p);                                   /* on every connection change */
void proto_feed(Proto *p, const uint8_t *data, unsigned size);
int proto_send(Proto *p, uint8_t cmd, const uint8_t *data, unsigned size);
uint32_t proto_crc32(const uint8_t *data, unsigned size);     /* the common zlib CRC-32 */
#endif
