/* SPDX-License-Identifier: GPL-3.0-or-later
 * Tensor Corsair DDR5 SMBus transport interface.
 * Hardware I/O must remain disabled until safe ownership handoff is proven.
 */
#ifndef TENSOR_DDR5_TRANSPORT_H
#define TENSOR_DDR5_TRANSPORT_H

#include "corsair_ddr5_packet.h"
#include <stddef.h>
#include <stdint.h>

typedef int (*tensor_smbus_block_write)(
    void *context, unsigned int bus, unsigned int address,
    unsigned int register_id, const uint8_t *data, size_t length);

typedef struct {
    tensor_smbus_block_write write;
    void *context;
} tensor_smbus_sink;

/* Encode one 10-LED RGB frame, validate exact bus/address, submit one
 * 32-byte SMBus block to an injected sink. Never scans any bus.
 * Return 0 or a negative error; no automatic retries.
 */
int tensor_ddr5_submit(const tensor_smbus_sink *sink,
                       unsigned int bus, unsigned int address,
                       const rgb_pixel *pixels, size_t count);

/* Real Linux i2c-dev backend (disabled unless specifically compiled with
 * TENSOR_NATIVE_ENABLE_HARDWARE_WRITES). Takes a pre-opened FD and NEVER
 * opens /dev/i2c-* itself. No CLI in this branch calls it.
 * Enforces the exact /dev/i2c-8 char-device major/minor and target allowlist.
 */
int tensor_ddr5_linux_write_fd(int fd, unsigned int bus, unsigned int address,
                               unsigned int register_id,
                               const uint8_t *data, size_t length);
int tensor_ddr5_linux_sink(void *context, unsigned int bus,
                           unsigned int address, unsigned int register_id,
                           const uint8_t *data, size_t length);

#endif
