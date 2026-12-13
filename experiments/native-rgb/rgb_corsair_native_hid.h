/* SPDX-License-Identifier: GPL-3.0-or-later
 * Direct Corsair LINK / Commander Core USB HID RGB protocol.
 * Facts from OpenLinkHub src/devices/{lsh,cc} and common.ProcessMultiChunkPacket.
 * No SDK, REST, TCP, OpenLinkHub dependency, or cooling command.
 */
#ifndef TENSOR_RGB_CORSAIR_NATIVE_HID_H
#define TENSOR_RGB_CORSAIR_NATIVE_HID_H
#include "rgb_engine.h"
#include <stddef.h>
#include <stdint.h>

typedef enum {
    TENSOR_CORSAIR_LINK = 1,       /* 1b1c:0c3f, 4 x 8 RGB fan LEDs */
    TENSOR_CORSAIR_COMMANDER = 2   /* 1b1c:0c32, AIO 29 + 6 x 8 RGB */
} tensor_corsair_model;

enum {
    TENSOR_CORSAIR_LINK_LEDS = 32,
    TENSOR_CORSAIR_COMMANDER_LEDS = 77,
    TENSOR_CORSAIR_REPORT_MAX = 513,
    TENSOR_CORSAIR_REPORTS_MAX = 4
};

typedef struct {
    size_t length;
    uint8_t data[TENSOR_CORSAIR_REPORT_MAX];
} tensor_corsair_report;

typedef struct {
    tensor_corsair_report report[TENSOR_CORSAIR_REPORTS_MAX];
    size_t count;
} tensor_corsair_batch;

/* Independent protocol encoding. No device file is opened or written. */
int tensor_corsair_encode_rgb(tensor_corsair_model model,
                               const rgb_pixel *pixels, size_t count,
                               tensor_corsair_batch *out);

/* Original software-mode and RGB endpoint command sequence. Separate from
 * colour frames; only a verified cooling owner may send these packets. */
int tensor_corsair_encode_init(tensor_corsair_model model,
                                tensor_corsair_batch *out);

/* Native Linux HIDraw I/O. Must be called by an exclusive owner with cooling
 * failover VERIFIED. No caller is exposed by the initial CLI.
 * Validates the exact HID_ID in sysfs; does not accept generic USB devices.
 */
int tensor_corsair_open_verified(const char *hidraw_path,
                                  tensor_corsair_model model);
int tensor_corsair_transmit(int fd, const tensor_corsair_batch *batch,
                             tensor_corsair_model model, int timeout_ms);
void tensor_corsair_close(int fd);

/* Read-only device discovery: prints matching /dev/hidrawN and HID name. */
int tensor_corsair_list_devices(void);

/* Drop-in sink for rgb_native_scheduler's output callbacks. The caller must
 * first establish exclusive HID ownership and verified cooling safety. */
typedef struct {
    int fd;
    tensor_corsair_model model;
    int timeout_ms;
} tensor_corsair_live_sink;
int tensor_corsair_rgb_sink(void *context, const rgb_pixel *pixels,
                             size_t count, uint64_t elapsed_ns);

#endif
