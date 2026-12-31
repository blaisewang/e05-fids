#ifndef FIDS_BOARD_H
#define FIDS_BOARD_H
#include <stdint.h>

/* Wire format of an upload, see docs/protocol.md. Little endian, fixed records. */
enum { BOARD_HEADER = 48, BOARD_RECORD = 128, BOARD_FLIGHTS = 30,
       BOARD_BYTES = BOARD_HEADER + BOARD_RECORD * BOARD_FLIGHTS };
enum { BOARD_SWAP_XY = 1, BOARD_FLIP_X = 2, BOARD_FLIP_Y = 4, BOARD_DEMO = 8,
       BOARD_SCREEN_KEY = 0x30 /* which button switches the screen, 0 = the upper one, KEY_0R */,
       BOARD_CHINESE = 0x40 /* Chinese words, and UTF-8 in the names */ };
enum { ST_SCHEDULED, ST_ESTIMATED, ST_BOARDING_SOON, ST_BOARDING, ST_FINAL_CALL, ST_GATE_CLOSED,
       ST_DEPARTED, ST_DELAYED, ST_CANCELLED, ST_COUNT };

enum { BOARD_SCREEN_S = 60, BOARD_STAY = 0xffff };

typedef struct {
    uint32_t sched, est;            /* airport local seconds since 2000-01-01, est 0 = none */
    uint8_t status;
    char number[9], dest[5], gate[6], term[5], desk[9], city[25], airline[25], stop[25], share[17];
} Flight;

typedef struct {
    uint32_t local, fetched;        /* airport clock when sent, time of the source data */
    uint16_t page_seconds, stale_seconds, screen_seconds;   /* screen: BOARD_STAY = never off */
    uint8_t flags, count;
    char iata[5], airport[25];
    Flight flights[BOARD_FLIGHTS];
} Board;

/* Returns 0 and fills out only when the entire payload is valid. */
int board_parse(Board *out, const uint8_t *data, unsigned size);
#endif
