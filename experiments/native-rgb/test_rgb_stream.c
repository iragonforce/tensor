/* SPDX-License-Identifier: GPL-3.0-or-later
 * Pure C tests for the persistent RGB animation streamer.
 * Uses an in-memory AF_UNIX socket pair, NEVER OpenRGB or hardware.
 */
#define RGB_STREAM_TEST 1
#include "rgb_stream.c"
#include <assert.h>

static void packet_header(int fd, uint32_t want_id, uint32_t want_op,
                          uint32_t want_bytes, uint8_t *out)
{
    uint8_t header[16] = {0};
    assert(read_all(fd, header, sizeof(header)) == 0);
    assert(memcmp(header, "ORGB", 4) == 0);
    assert(get32(header + 4) == want_id);
    assert(get32(header + 8) == want_op);
    assert(get32(header + 12) == want_bytes);
    if (want_bytes) assert(read_all(fd, out, want_bytes) == 0);
}

static void test_stream_frame_packets(void)
{
    int fd[2] = {-1, -1};
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, fd) == 0);
    Device devices[NATIVE_COUNT] = {{0}};
    for (int i = 0; i < NATIVE_COUNT; ++i)
        devices[i].id = (uint32_t)(i + 10);

    rgb_pixel frame[37] = {{0}};
    for (int i = 0; i < 37; i++)
        frame[i] = (rgb_pixel){(uint8_t)i, (uint8_t)(100 + i),
                               (uint8_t)(200 - i)};
    unsigned int packets = 0;
    assert(begin_manual(fd[0], devices, -1) == 0);
    for (int i = 0; i < NATIVE_COUNT; ++i) {
        uint8_t ignore[4] = {0};
        packet_header(fd[1], (uint32_t)(i + 10),
                      SDK_SET_CUSTOM, 0, ignore);
    }
    assert(send_frame(fd[0], devices, frame, -1, &packets) == 0);
    assert(packets == 4);
    unsigned int offset = 0;
    for (int i = 0; i < NATIVE_COUNT; ++i) {
        const unsigned int count = expected_leds[i];
        uint8_t buffer[6 + 4 * 13] = {0};
        packet_header(fd[1], (uint32_t)(i + 10),
                      SDK_SET_LEDS, 6 + 4 * count, buffer);
        assert(get32(buffer) == 6 + 4 * count);
        assert(((unsigned)buffer[4] | ((unsigned)buffer[5] << 8)) == count);
        for (unsigned int j = 0; j < count; ++j) {
            const rgb_pixel c = frame[offset + j];
            assert(buffer[6 + 4*j] == c.red);
            assert(buffer[6 + 4*j + 1] == c.green);
            assert(buffer[6 + 4*j + 2] == c.blue);
            assert(buffer[6 + 4*j + 3] == 0);
        }
        offset += count;
    }
    assert(offset == 37);

    assert(send_frame(fd[0], devices, frame, RAM_B, &packets) == 0);
    assert(packets == 1);
    uint8_t single[6 + 4 * 13] = {0};
    packet_header(fd[1], 11, SDK_SET_LEDS, 46, single);
    assert(single[6] == 10);
    assert(single[7] == 110);
    assert(single[8] == 190);

    close(fd[0]);
    close(fd[1]);
}

static void test_render_and_parse(void)
{
    rgb_layout layout;
    assert(native_layout(&layout) == 0);
    assert(layout.led_count == 37);
    assert(layout.zone_count == 4);
    assert(layout.zones[0].first == 0 && layout.zones[1].first == 10);
    assert(layout.zones[2].first == 20 && layout.zones[3].first == 24);

    char *argv[] = {
        "rgb-stream", "--effect", "aurora", "--fps", "120", "--seconds", "1",
        "--target", "ram-a", "--color", "FF0077", "--color2", "00AAFF",
        "--brightness", "0.6"
    };
    StreamOptions opt;
    assert(parse_options((int)(sizeof(argv)/sizeof(argv[0])), argv, &opt) == 0);
    assert(opt.live == 0);
    assert(opt.scene.effect == RGB_AURORA);
    assert(opt.target == RAM_A);
    assert(opt.fps == 120);
    StreamStats stats = {0};
    assert(stream_scene(&opt, -1, NULL, &stats) == 0);
    assert(stats.frames_submitted == 120);
    assert(stats.packets == 0);
    assert(stats.frames_skipped == 0);
    assert(stats.last_checksum != 0);
    assert(stats.mean_submit_ms == 0.0);

    char *morph[] = {
        "rgb-stream", "--effect", "morph", "--speed", "1",
        "--seconds", "1", "--fps", "60", "--brightness", "1"
    };
    assert(parse_options((int)(sizeof(morph)/sizeof(morph[0])), morph, &opt) == 0);
    assert(opt.scene.effect == RGB_MORPH);
    assert(opt.scene.spatial_cycles == 0.0);
    rgb_pixel p[37] = {{0}};
    assert(rgb_render(&layout, &opt.scene, 0, p, 37) == 0);
    assert(p[0].red == opt.scene.primary.red);
    assert(p[0].green == opt.scene.primary.green);
    assert(p[0].blue == opt.scene.primary.blue);
    assert(rgb_render(&layout, &opt.scene, UINT64_C(500000000), p, 37) == 0);
    assert(p[0].red == opt.scene.secondary.red);
    assert(p[0].green == opt.scene.secondary.green);
    assert(p[0].blue == opt.scene.secondary.blue);

    char *invalid[] = {"rgb-stream", "--fps", "240"};
    assert(parse_options(3, invalid, &opt) != 0);
    char *bad_brightness[] = {"rgb-stream", "--brightness", "nan"};
    assert(parse_options(3, bad_brightness, &opt) != 0);
    char *bad_target[] = {"rgb-stream", "--target", "corsair-hub"};
    assert(parse_options(3, bad_target, &opt) != 0);
    char *bad_length[] = {"rgb-stream", "--seconds", "1000"};
    assert(parse_options(3, bad_length, &opt) != 0);
}

int main(void)
{
    test_stream_frame_packets();
    test_render_and_parse();
    puts("PASS: 37-LED C renderer, morph and aurora, bounded 120 fps offline");
    puts("PASS: 4 SDK colour frames + one-device targeting on AF_UNIX mock");
    puts("PASS: no OpenRGB, USB, I2C or live lighting service accessed");
    return 0;
}
