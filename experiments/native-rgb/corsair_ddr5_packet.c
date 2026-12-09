/* SPDX-License-Identifier: GPL-3.0-or-later
 * Original C implementation from the documented OpenRGB DDR5 direct protocol.
 * Protocol reference:
 * https://github.com/CalcProgrammer1/OpenRGB/tree/master/Controllers/CorsairDRAMController
 * This compilation unit contains NO I/O, device access, or transport logic.
 */
#include "corsair_ddr5_packet.h"

int tensor_ddr5_target_allowed(unsigned int bus_number, unsigned int address)
{
    return bus_number == TENSOR_DDR5_SMBUS_BUS &&
           (address == 0x19u || address == 0x1Bu);
}

uint8_t tensor_ddr5_crc8(const uint8_t *data, size_t length)
{
    if (!data) return 0;
    uint8_t crc = 0;
    for (size_t i = 0; i < length; ++i) {
        crc ^= data[i];
        for (unsigned int bit = 0; bit < 8; ++bit) {
            const uint8_t high_bit = (uint8_t)(crc & UINT8_C(0x80));
            crc = (uint8_t)(crc << 1);
            if (high_bit) crc = (uint8_t)(crc ^ UINT8_C(0x07));
        }
    }
    return crc;
}

int tensor_ddr5_encode(const rgb_pixel *pixels, size_t count,
                       uint8_t *packet, size_t capacity)
{
    if (!pixels || !packet || count != TENSOR_DDR5_LED_COUNT ||
        capacity < TENSOR_DDR5_PACKET_BYTES)
        return -1;

    /* Ten Vengeance DDR5 LEDs are in ascending order, no index reversal. */
    packet[0] = (uint8_t)TENSOR_DDR5_LED_COUNT;
    for (size_t i = 0; i < TENSOR_DDR5_LED_COUNT; i++) {
        const size_t j = 1 + i * 3;
        packet[j] = pixels[i].red;
        packet[j + 1] = pixels[i].green;
        packet[j + 2] = pixels[i].blue;
    }
    packet[TENSOR_DDR5_PACKET_BYTES - 1] =
        tensor_ddr5_crc8(packet, TENSOR_DDR5_PACKET_BYTES - 1);
    return 0;
}
