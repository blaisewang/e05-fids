/* Upload protocol and parser checks with the firmware sources. */
#include "../src/proto.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint8_t out[4096]; static unsigned out_n; static int boards; static Board got;
static int send(const uint8_t *d, unsigned n) { assert(out_n + n <= sizeof(out)); memcpy(out + out_n, d, n); out_n += n; return 0; }
static void on_board(const Board *b) { boards++; got = *b; }
static uint8_t light, loud;
static void on_settings(uint8_t b, uint8_t v) { light = b; loud = v; }
static Proto p;

static void frame(uint8_t cmd, const uint8_t *d, unsigned n, unsigned split)
{
    uint8_t f[FRAME_MAX + 8] = {0x9e, 0, 0, cmd, (uint8_t)n, (uint8_t)(n >> 8)}; unsigned i;
    if (n) memcpy(f + 6, d, n);
    for (i = 2; i < n + 6; i++) f[1] += f[i];
    for (i = 0; i < n + 6; i += split) proto_feed(&p, f + i, n + 6 - i < split ? n + 6 - i : split);
}
static uint8_t last_code(uint8_t cmd) { assert(out_n == 7 && out[0] == 0x9e && out[3] == cmd); out_n = 0; return out[6]; }

static unsigned payload(uint8_t *b, unsigned count)
{
    unsigned i;
    memset(b, 0, BOARD_BYTES);
    b[0] = 'F'; b[1] = '1'; b[2] = 1; b[8] = 12; b[10] = (uint8_t)count; b[11] = BOARD_RECORD;
    memcpy(b + 12, "HKG", 3); memcpy(b + 16, "HONG KONG", 9);
    for (i = 0; i < count; i++) { uint8_t *r = b + BOARD_HEADER + i * BOARD_RECORD; r[0] = (uint8_t)i; memcpy(r + 10, "CX153", 5); memcpy(r + 39, "Sydney", 6); }
    return BOARD_HEADER + count * BOARD_RECORD;
}
static void upload(const uint8_t *b, unsigned n, unsigned split)
{
    uint8_t d[202] = {(uint8_t)n, (uint8_t)(n >> 8)}; unsigned at, k;
    out_n = 0; frame(CMD_BEGIN, d, 2, split); assert(last_code(CMD_BEGIN) == RC_OK);
    for (at = 0; at < n; at += k) { k = n - at < 200 ? n - at : 200; d[0] = (uint8_t)at; d[1] = (uint8_t)(at >> 8); memcpy(d + 2, b + at, k); frame(CMD_DATA, d, k + 2, split); }
    assert(!out_n);
}
static uint8_t commit(uint32_t crc, unsigned split)
{
    uint8_t d[4] = {(uint8_t)crc, (uint8_t)(crc >> 8), (uint8_t)(crc >> 16), (uint8_t)(crc >> 24)};
    frame(CMD_COMMIT, d, 4, split);
    return last_code(CMD_COMMIT);
}
int main(void)
{
    static uint8_t b[BOARD_BYTES]; uint8_t junk[300]; unsigned n, i, split; int before;
    assert(proto_crc32((const uint8_t *)"123456789", 9) == 0xcbf43926u);
    p.send = send; p.board = on_board; p.settings = on_settings; p.characters = 907; proto_reset(&p);
    frame(CMD_HELLO, NULL, 0, 1); assert(out_n == 11 && (out[9] | out[10] << 8) == 907 && out[6] == 2 && out[7] == BOARD_FLIGHTS && out[8] == (FEATURE_SETTINGS | FEATURE_CHINESE | FEATURE_STOP | FEATURE_LONG)); out_n = 0;
    for (i = 0; i < 6; i++) {   /* brightness and volume, more bytes are for later */
        static const uint8_t s[6][4] = {{60, 30, 2, RC_OK}, {1, 0, 4, RC_OK}, {100, 100, 2, RC_OK}, {0, 30, 2, RC_CONTENT}, {50, 101, 2, RC_CONTENT}, {50, 0, 1, RC_LENGTH}};
        light = loud = 0xff; frame(CMD_SETTINGS, s[i], s[i][2], 3); assert(last_code(CMD_SETTINGS) == s[i][3]);
        assert(s[i][3] ? light == 0xff && loud == 0xff : light == s[i][0] && loud == s[i][1]);
    }
    for (split = 1; split < 250; split += 31) {
        before = boards; n = payload(b, split % 25); upload(b, n, split);
        assert(commit(proto_crc32(b, n), split) == RC_OK && boards == before + 1 && got.count == split % 25);
    }
    /* Whatever goes wrong, the board on screen is left alone. */
    before = boards;
    n = payload(b, 3); upload(b, n, 20); assert(commit(proto_crc32(b, n) ^ 1, 20) == RC_CHECKSUM);
    assert(commit(proto_crc32(b, n), 20) == RC_STATE);                       /* nothing open */
    b[BOARD_HEADER + 10] = 7; upload(b, n, 20); assert(commit(proto_crc32(b, n), 20) == RC_CONTENT);
    n = payload(b, 3); b[BOARD_HEADER + 8] = ST_COUNT; upload(b, n, 20); assert(commit(proto_crc32(b, n), 20) == RC_CONTENT);
    for (i = 0; i < 9; i++) {   /* Chinese only with its flag, only in names, and never half a character */
        static const struct { int at; const char *s; uint8_t flag, code; } z[9] = {
            {BOARD_HEADER + 39, "上海虹桥", BOARD_CHINESE, RC_OK}, {16, "北京首都 PEK", BOARD_CHINESE, RC_OK}, {BOARD_HEADER + 63, "巴基斯坦国际航空", BOARD_CHINESE, RC_OK},
            {BOARD_HEADER + 39, "上海", 0, RC_CONTENT}, {BOARD_HEADER + 10, "上海", BOARD_CHINESE, RC_CONTENT}, {BOARD_HEADER + 39, "a\xe4\xb8", BOARD_CHINESE, RC_CONTENT},
            {BOARD_HEADER + 39, "\xe4\xb8z", BOARD_CHINESE, RC_CONTENT}, {BOARD_HEADER + 39, "\xc3\xa9", BOARD_CHINESE, RC_CONTENT}, {BOARD_HEADER + 39 + 22, "\xe4\xb8", BOARD_CHINESE, RC_CONTENT}};
        n = payload(b, 3); b[3] = z[i].flag;
        if (z[i].at == BOARD_HEADER + 39 + 22) memset(b + BOARD_HEADER + 39, 'x', 24);
        memcpy(b + z[i].at, z[i].s, strlen(z[i].s)); if (z[i].at == BOARD_HEADER + 39 && i == 0) memset(b + z[i].at + 12, 0, 12);
        upload(b, n, 20); assert(commit(proto_crc32(b, n), 20) == z[i].code);
        if (!i) assert(!strcmp(got.flights[0].city, "上海虹桥")); if (i == 2) assert(!strcmp(got.flights[0].airline, "巴基斯坦国际航空"));
    }
    before = boards;
    junk[0] = 255; junk[1] = 255; frame(CMD_BEGIN, junk, 2, 5); assert(last_code(CMD_BEGIN) == RC_LENGTH);
    junk[0] = 9; junk[1] = 0; frame(CMD_DATA, junk, 60, 5); assert(last_code(CMD_DATA) == RC_STATE);
    frame(0x77, NULL, 0, 6); assert(last_code(0x77) == RC_UNKNOWN);
    n = payload(b, 3); junk[0] = (uint8_t)n; junk[1] = (uint8_t)(n >> 8); frame(CMD_BEGIN, junk, 2, 5); assert(last_code(CMD_BEGIN) == RC_OK);
    proto_reset(&p); assert(commit(proto_crc32(b, n), 5) == RC_STATE && boards == before);   /* link lost halfway */
    srand(5);
    for (i = 0; i < 20000; i++) { unsigned k, m = (unsigned)rand() % 300; for (k = 0; k < m; k++) junk[k] = rand() % 9 ? (uint8_t)rand() : 0x9e; out_n = 0; proto_feed(&p, junk, m); assert(p.used < FRAME_MAX); }
    assert(boards == before);
    proto_reset(&p); out_n = 0; n = payload(b, BOARD_FLIGHTS); upload(b, n, 244);
    assert(commit(proto_crc32(b, n), 244) == RC_OK && boards == before + 1 && got.flights[23].sched == 23);
    puts("PASS: CRC vector, Chinese names, fragmentation, damage, interrupted upload keeps the old board, bounds, 20000 junk packets, recovery");
    return 0;
}
