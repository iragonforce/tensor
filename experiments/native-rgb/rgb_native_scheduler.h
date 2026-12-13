/* SPDX-License-Identifier: GPL-3.0-or-later
 * Tensor independent RGB scheduler. No SDK/network dependency.
 * One monotonic timeline; zone-specific sink rates, no frame backlog.
 * Frame providers may be replaced; none are implicitly installed.
 */
#ifndef TENSOR_RGB_NATIVE_SCHEDULER_H
#define TENSOR_RGB_NATIVE_SCHEDULER_H
#include "rgb_engine.h"
#include <stddef.h>
#include <stdint.h>

enum { TENSOR_NATIVE_LEDS = 146, TENSOR_NATIVE_ZONES = 15,
       TENSOR_NATIVE_SINKS_MAX = 16 };

typedef int (*tensor_rgb_provider)(void *, uint64_t elapsed_ns,
                                   rgb_pixel *, size_t count);
typedef int (*tensor_rgb_sink_write)(void *, const rgb_pixel *, size_t,
                                     uint64_t elapsed_ns);
typedef struct {
    const char *name;
    size_t offset, count;
    uint64_t min_period_ns;
    uint64_t last_submit_ns;
    int has_last;
    tensor_rgb_sink_write write;
    void *context;
    uint64_t sent, rate_skipped;
} tensor_rgb_output;

typedef struct {
    rgb_layout layout;
    tensor_rgb_provider provider;
    void *provider_context;
    tensor_rgb_output output[TENSOR_NATIVE_SINKS_MAX];
    size_t output_count;
    unsigned fps, duration_seconds;
    volatile int *stop;
    uint64_t frames_rendered, global_frames_dropped;
} tensor_rgb_scheduler;

int tensor_rgb_scheduler_init(tensor_rgb_scheduler *scheduler,
                              tensor_rgb_provider provider, void *context);
int tensor_rgb_scheduler_add_sink(tensor_rgb_scheduler *scheduler,
                                  const char *name, size_t offset, size_t count,
                                  unsigned max_fps, tensor_rgb_sink_write write,
                                  void *context);
int tensor_rgb_scheduler_run(tensor_rgb_scheduler *scheduler);
typedef struct {
    const rgb_layout *layout;
    const rgb_scene *scene;
} tensor_rgb_scene_ctx;

int tensor_rgb_scene_provider(void *context, uint64_t elapsed_ns,
                              rgb_pixel *pixels, size_t count);
#endif
