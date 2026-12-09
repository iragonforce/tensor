#include "corsair_ddr5_packet.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void)
{
    const uint8_t vector[] = "123456789";
    assert(tensor_ddr5_crc8(vector, sizeof(vector) - 1) == 0xF4u);
    assert(tensor_ddr5_crc8(NULL, 1) == 0);

    assert(tensor_ddr5_target_allowed(8, 0x19));
    assert(tensor_ddr5_target_allowed(8, 0x1B));
    assert(!tensor_ddr5_target_allowed(8, 0x51)); /* SPD: kernel-owned */
    assert(!tensor_ddr5_target_allowed(8, 0x53));
    assert(!tensor_ddr5_target_allowed(11, 0x67)); /* GPU lighting */
    assert(!tensor_ddr5_target_allowed(8, 0x18));

    rgb_pixel pixels[TENSOR_DDR5_LED_COUNT];
    uint8_t buffer[TENSOR_DDR5_PACKET_BYTES + 1] = {0};
    for (size_t i = 0; i < TENSOR_DDR5_LED_COUNT; i++) {
        pixels[i] = (rgb_pixel){(uint8_t)i, (uint8_t)(i + 40), (uint8_t)(i + 80)};
    }
    buffer[TENSOR_DDR5_PACKET_BYTES] = 0xA5u; /* output guard */
    assert(tensor_ddr5_encode(pixels, 10, buffer, 32) == 0);
    assert(buffer[0] == 10);
    for (size_t i = 0; i < 10; i++) {
        assert(buffer[1 + i * 3] == i);
        assert(buffer[2 + i * 3] == i + 40);
        assert(buffer[3 + i * 3] == i + 80);
    }
    assert(buffer[31] == tensor_ddr5_crc8(buffer, 31));
    assert(buffer[32] == 0xA5u);
    const uint8_t checksum_before = buffer[31];
    pixels[0].red++;
    assert(tensor_ddr5_encode(pixels, 10, buffer, 32) == 0);
    assert(buffer[31] != checksum_before);

    uint8_t previous[32];
    memcpy(previous, buffer, sizeof(previous));
    assert(tensor_ddr5_encode(NULL, 10, buffer, 32) != 0);
    assert(tensor_ddr5_encode(pixels, 9, buffer, 32) != 0);
    assert(tensor_ddr5_encode(pixels, 10, buffer, 31) != 0);
    assert(tensor_ddr5_encode(pixels, 10, NULL, 32) != 0);
    assert(memcmp(buffer, previous, sizeof(previous)) == 0);

    rgb_layout layout;
    rgb_pixel frame[RGB_MAX_LEDS] = {{0}};
    rgb_scene scene = {
        RGB_RAINBOW, {255, 0, 0}, {0, 0, 255}, 1.0, 0.5, 1.0
    };
    assert(rgb_tensor_layout(&layout) == 0);
    assert(rgb_render(&layout, &scene, UINT64_C(1000000000),
                      frame, RGB_MAX_LEDS) == 0);
    uint8_t first[32], second[32];
    assert(tensor_ddr5_encode(frame + layout.zones[0].first, 10,
                              first, sizeof(first)) == 0);
    assert(tensor_ddr5_encode(frame + layout.zones[1].first, 10,
                              second, sizeof(second)) == 0);
    assert(memcmp(first, second, sizeof(first)) != 0);
    assert(first[0] == 10 && second[0] == 10);

    puts("PASS: DDR5 CRC-8, 32-byte frames, allowlist, bounds, 2-stick simulation");
    puts("PASS: no real SMBus or LED writes");
    return 0;
}
