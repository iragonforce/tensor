/* SPDX-License-Identifier: GPL-3.0-or-later
 * Validate that a real monotonic 20 FPS clock feeds an equally paced sink
 * without discarding ~40% of samples due to fractional sleep jitter.
 * No I/O drivers, SDK, HID, networking or fan controls are involved.
 */
#define _POSIX_C_SOURCE 200809L
#include "rgb_native_scheduler.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { size_t expected_count; unsigned packets; } Record;
static int record(void *context, const rgb_pixel *pixels,
                  size_t count, uint64_t elapsed_ns)
{
    Record *r = context;
    (void)elapsed_ns;
    if (count != r->expected_count || pixels == NULL) return -1;
    r->packets++;
    return 0;
}
int main(void)
{
    tensor_rgb_scheduler scheduler;
    rgb_scene scene = {
        .effect = RGB_MORPH, .primary={255,0,120},
        .secondary={0,130,255}, .brightness=0.6,
        .cycles_per_second=0.18, .spatial_cycles=0
    };
    tensor_rgb_scene_ctx source={.layout=&scheduler.layout,.scene=&scene};
    Record fast={.expected_count=4}, slow={.expected_count=10};
    if (tensor_rgb_scheduler_init(&scheduler,tensor_rgb_scene_provider,&source) ||
        tensor_rgb_scheduler_add_sink(&scheduler,"gpu",20,4,20,record,&fast) ||
        tensor_rgb_scheduler_add_sink(&scheduler,"ram-a",0,10,10,record,&slow))
        return 2;
    scheduler.fps=20;
    scheduler.duration_seconds=1;
    if (tensor_rgb_scheduler_run(&scheduler)) return 2;
    const tensor_rgb_output *gpu=&scheduler.output[0];
    const tensor_rgb_output *ram=&scheduler.output[1];
    printf("DIRECT SCHEDULER: rendered=%llu dropped=%llu "
           "GPU sink=%llu rate_skips=%llu RAM sink=%llu rate_skips=%llu\n",
           (unsigned long long)scheduler.frames_rendered,
           (unsigned long long)scheduler.global_frames_dropped,
           (unsigned long long)gpu->sent,
           (unsigned long long)gpu->rate_skipped,
           (unsigned long long)ram->sent,
           (unsigned long long)ram->rate_skipped);
    /* The 20 FPS output must keep every frame that survived global
     * overdue-frame dropping, despite ordinary monotonic wake-up jitter. */
    if (scheduler.frames_rendered<16 ||
        gpu->rate_skipped!=0 ||
        gpu->sent!=scheduler.frames_rendered ||
        fast.packets!=gpu->sent ||
        ram->sent<7 || ram->sent>=gpu->sent ||
        slow.packets!=ram->sent) {
        fputs("FAILED: native sink pacing regression\n",stderr);
        return 1;
    }
    puts("PASS: native sink follows scheduled clock, not wake-up jitter");
    return 0;
}
