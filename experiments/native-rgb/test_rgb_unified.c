/* SPDX-License-Identifier: GPL-3.0-or-later
 * Unified 146-LED dual transport simulation. Network-free socketpairs ONLY.
 */
#define RGB_UNIFIED_TEST 1
#include "rgb_unified.c"
#include <assert.h>

static void get_packet(int fd, unsigned int want_id, unsigned int want_count,
                       const rgb_pixel *want)
{
    uint8_t header[16] = {0};
    assert(read_all(fd, header, 16) == 0);
    assert(memcmp(header, "ORGB", 4) == 0);
    assert(get32(header + 4) == want_id);
    assert(get32(header + 8) == SDK_SET_LEDS);
    assert(get32(header + 12) == 6u + 4u * want_count);
    uint8_t bytes[6 + COMMANDER_LEDS * 4] = {0};
    assert(read_all(fd, bytes, 6 + 4 * want_count) == 0);
    assert(get32(bytes) == 6u + 4u * want_count);
    assert(((unsigned int)bytes[4] | ((unsigned int)bytes[5] << 8)) == want_count);
    for (unsigned int i = 0; i < want_count; i++) {
        assert(bytes[6 + 4 * i] == want[i].red);
        assert(bytes[7 + 4 * i] == want[i].green);
        assert(bytes[8 + 4 * i] == want[i].blue);
        assert(bytes[9 + 4 * i] == 0);
    }
}

int main(void)
{
    rgb_layout layout = {0};
    assert(unified_layout(&layout) == 0);
    assert(layout.led_count == 146);
    assert(layout.zone_count == 15);
    assert(layout.zones[8].first == 69);
    assert(layout.zones[8].count == 29);
    assert(layout.zones[9].first == 98);
    assert(layout.zones[14].first == 138);
    assert(layout.zones[14].count == 8);

    rgb_scene scene = {
        .effect = RGB_MORPH,
        .primary = {255, 5, 20}, .secondary = {5, 130, 250},
        .brightness = 1.0, .cycles_per_second = 1,
        .spatial_cycles = 0.0
    };
    rgb_pixel pixels[TOTAL_LEDS] = {{0}};
    assert(rgb_render(&layout, &scene, 0, pixels, TOTAL_LEDS) == 0);
    assert(pixels[0].red == 255);
    assert(pixels[145].red == 255);
    assert(rgb_render(&layout, &scene, 500000000ull, pixels, TOTAL_LEDS) == 0);
    assert(pixels[0].red == 5);
    assert(pixels[145].red == 5);

    int native[2] = {-1, -1}, hubs[2] = {-1, -1};
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, native) == 0);
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, hubs) == 0);
    int fd[2] = {native[0], hubs[0]};
    Device native_devices[NATIVE_COUNT] = {{0}};
    Device hub_devices[2] = {{0}};
    for (int i = 0; i < NATIVE_COUNT; i++) {
        native_devices[i].id = (uint32_t)(i + 3);
        native_devices[i].leds = expected_leds[i];
    }
    for (int i = 0; i < 2; i++) {
        hub_devices[i].id = (uint32_t)(i + 1);
        hub_devices[i].leds = hub_leds[i];
        strncpy(hub_devices[i].name, hub_names[i],
                sizeof(hub_devices[i].name) - 1);
    }
    assert(send_unified_frame(fd, native_devices, hub_devices, pixels) == 0);
    size_t offset = 0;
    for (int i = 0; i < NATIVE_COUNT; i++) {
        get_packet(native[1], native_devices[i].id, expected_leds[i],
                   pixels + offset);
        offset += expected_leds[i];
    }
    assert(offset == NATIVE_LEDS);
    for (int i = 0; i < 2; i++) {
        get_packet(hubs[1], hub_devices[i].id, hub_leds[i],
                   pixels + offset);
        offset += hub_leds[i];
    }
    assert(offset == 146);

    hub_devices[0].leds = 31;
    assert(send_unified_frame(fd, native_devices, hub_devices, pixels) != 0);
    hub_devices[0].leds = 32;
    memcpy(hub_devices[0].name, "Wrong Hub", 10);
    assert(send_unified_frame(fd, native_devices, hub_devices, pixels) != 0);

    close(native[0]); close(native[1]);
    close(hubs[0]); close(hubs[1]);
    assert(dry_run(30, 1, RGB_AURORA) == 0);
    assert(dry_run(121, 1, RGB_MORPH) != 0);
    puts("PASS: 146 LEDs in 15 zones (37 native, 32 LINK, 77 Commander)");
    puts("PASS: 6 correct frame packets over mock socketpairs; fan topology gates");
    puts("PASS: no OpenRGB/OpenLinkHub/USB/cooling services accessed");
    return 0;
}
