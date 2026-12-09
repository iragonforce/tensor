/* SPDX-License-Identifier: GPL-3.0-or-later
 * Prints a simulated DDR5 SMBus write plan; NEVER opens /dev/i2c-*.
 */
#include "corsair_ddr5_packet.h"
#include <inttypes.h>
#include <stdio.h>

int main(void)
{
    rgb_layout layout;
    rgb_pixel frame[RGB_MAX_LEDS] = {{0}};
    rgb_scene scene = {
        RGB_RAINBOW, {255, 0, 0}, {0, 0, 255}, 0.5, 0.25, 1.0
    };
    if (rgb_tensor_layout(&layout) ||
        rgb_render(&layout, &scene, UINT64_C(1000000000), frame, RGB_MAX_LEDS))
        return 1;

    const unsigned int address[] = {0x19, 0x1B};
    puts("DDR5 DRY RUN: predicted packet bytes only. No device access.");
    for (size_t ram = 0; ram < 2; ++ram) {
        const rgb_zone z = layout.zones[ram];
        uint8_t payload[TENSOR_DDR5_PACKET_BYTES];
        if (!tensor_ddr5_target_allowed(8, address[ram]) ||
            tensor_ddr5_encode(&frame[z.first], z.count,
                               payload, sizeof(payload)))
            return 1;
        printf("SIMULATED /dev/i2c-8 addr=0x%02X reg=0x%02X len=32 packet=",
               address[ram], TENSOR_DDR5_SMBUS_REG);
        for (size_t i = 0; i < sizeof(payload); ++i)
            printf("%02X", payload[i]);
        putchar('\n');
    }
    return 0;
}
