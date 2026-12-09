/* SPDX-License-Identifier: GPL-3.0-or-later
 * Native packet encoder for Tensor's two 10-LED Corsair Vengeance DDR5 sticks.
 * OpenRGB CorsairDRAMController protocol reference (GPL-2.0-or-later).
 * No hardware transport; never opens an SMBus device.
 */
#ifndef TENSOR_CORSAIR_DDR5_PACKET_H
#define TENSOR_CORSAIR_DDR5_PACKET_H

#include "rgb_engine.h"
#include <stddef.h>
#include <stdint.h>

#define TENSOR_DDR5_LED_COUNT 10u
#define TENSOR_DDR5_PACKET_BYTES 32u
#define TENSOR_DDR5_SMBUS_REG 0x31u
#define TENSOR_DDR5_SMBUS_BUS 8u

/* Tensor-specific allowlist, not auto-discovery: /dev/i2c-8, 0x19 / 0x1B. */
int tensor_ddr5_target_allowed(unsigned int bus_number, unsigned int address);

/* CRC-8 polynomial 0x07, init 0, non-reflected, xorout 0. */
uint8_t tensor_ddr5_crc8(const uint8_t *data, size_t length);

/* Pure encoder. Packet: 0x0A, ten R/G/B triplets, CRC-8.
 * Does not contact hardware or alter the user's RAM lighting.
 * Returns -1 without writing when args, LED count, or output size invalid.
 */
int tensor_ddr5_encode(const rgb_pixel *pixels, size_t count,
                       uint8_t *packet, size_t capacity);

#endif
