/* SPDX-License-Identifier: GPL-3.0-or-later
 * Isolated pure driver-to-SMBus translation with injectable transport.
 */
#include "rgb_ddr5_transport.h"

#include <errno.h>

int tensor_ddr5_submit(const tensor_smbus_sink *sink,
                       unsigned int bus, unsigned int address,
                       const rgb_pixel *pixels, size_t count)
{
    if (!sink || !sink->write || !pixels || count != TENSOR_DDR5_LED_COUNT)
        return -EINVAL;
    if (!tensor_ddr5_target_allowed(bus, address))
        return -EPERM;

    uint8_t packet[TENSOR_DDR5_PACKET_BYTES];
    if (tensor_ddr5_encode(pixels, count, packet, sizeof(packet)) != 0)
        return -EINVAL;

    /* One transfer, no retry or multi-device side effects. */
    return sink->write(sink->context, bus, address,
                       TENSOR_DDR5_SMBUS_REG, packet, sizeof(packet));
}
