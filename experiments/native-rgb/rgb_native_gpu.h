/* SPDX-License-Identifier: GPL-3.0-or-later
 * Direct ENE SMBus GPU RGB transport; never uses OpenRGB/OpenLinkHub.
 */
#ifndef TENSOR_RGB_NATIVE_GPU_H
#define TENSOR_RGB_NATIVE_GPU_H
#include "rgb_engine.h"
typedef struct {
    int fd;
    char version[16];
    unsigned char leds;
    unsigned char previous_direct;
    rgb_pixel old_colors[4];
    int active;
} tensor_gpu;
int tensor_gpu_open(tensor_gpu *dev);
int tensor_gpu_identify(tensor_gpu *dev);
int tensor_gpu_begin(tensor_gpu *dev);
int tensor_gpu_frame(tensor_gpu *dev, const rgb_pixel pixels[4]);
int tensor_gpu_read_status(tensor_gpu *dev, unsigned char *direct, rgb_pixel *first_led);
int tensor_gpu_end(tensor_gpu *dev);
void tensor_gpu_close(tensor_gpu *dev);
#endif
