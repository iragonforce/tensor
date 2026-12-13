/* SPDX-License-Identifier: GPL-3.0-or-later
 * 146-addressable-LED, source-independent C11 clock scheduler.
 * Writes go exclusively to injected native sink callbacks.
 * The scheduler never opens a socket, REST API, USB or I2C bus.
 */
#define _POSIX_C_SOURCE 200809L
#include "rgb_native_scheduler.h"
#include <errno.h>
#include <string.h>
#include <time.h>

static const size_t counts[TENSOR_NATIVE_ZONES] =
    {10,10,4,13,8,8,8,8,29,8,8,8,8,8,8};
static const char * const zone_names[TENSOR_NATIVE_ZONES] = {
    "ram-a","ram-b","gpu","motherboard","link-rx-1",
    "link-rx-2","link-rx-3","link-rx-4",
    "commander-aio","commander-fan-1","commander-fan-2",
    "commander-fan-3","commander-fan-4","commander-fan-5",
    "commander-fan-6"
};

int tensor_rgb_scheduler_init(tensor_rgb_scheduler *s,
                              tensor_rgb_provider provider, void *ctx)
{
    if (!s || !provider) return -1;
    memset(s, 0, sizeof(*s));
    s->provider = provider;
    s->provider_context = ctx;
    s->fps = 30;
    s->duration_seconds = 5;
    size_t offset=0;
    for (unsigned i=0; i<TENSOR_NATIVE_ZONES; ++i) {
        s->layout.zones[i] = (rgb_zone){zone_names[i],offset,counts[i]};
        offset += counts[i];
    }
    s->layout.zone_count = TENSOR_NATIVE_ZONES;
    s->layout.led_count = offset;
    return offset == TENSOR_NATIVE_LEDS ? 0 : -1;
}
int tensor_rgb_scheduler_add_sink(tensor_rgb_scheduler *s,
                                  const char *name, size_t offset, size_t count,
                                  unsigned max_fps, tensor_rgb_sink_write write,
                                  void *context)
{
    if (!s || !name || !write || s->output_count >= TENSOR_NATIVE_SINKS_MAX ||
        !count || offset >= TENSOR_NATIVE_LEDS ||
        count > TENSOR_NATIVE_LEDS - offset ||
        !max_fps || max_fps > 120) return -1;
    for (size_t i=0; i<s->output_count; ++i) {
        const tensor_rgb_output *o = &s->output[i];
        if (offset < o->offset+o->count && o->offset < offset+count)
            return -1;
    }
    s->output[s->output_count++] = (tensor_rgb_output){
        .name=name,.offset=offset,.count=count,
        .min_period_ns=UINT64_C(1000000000)/max_fps,
        .write=write,.context=context
    };
    return 0;
}
static int mono(uint64_t *out)
{
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC,&t)) return -1;
    *out = (uint64_t)t.tv_sec * UINT64_C(1000000000) + (uint64_t)t.tv_nsec;
    return 0;
}
static int wait_until(uint64_t time_ns, volatile int *stop)
{
    struct timespec deadline = {
        .tv_sec = (time_t)(time_ns/UINT64_C(1000000000)),
        .tv_nsec = (long)(time_ns%UINT64_C(1000000000))
    };
    int rc;
    while ((rc=clock_nanosleep(CLOCK_MONOTONIC,TIMER_ABSTIME,
                               &deadline,NULL)) == EINTR)
        if (stop && *stop) return 1;
    return rc ? -1 : 0;
}
int tensor_rgb_scheduler_run(tensor_rgb_scheduler *s)
{
    if (!s || !s->provider || !s->output_count ||
        !s->fps || s->fps>120 ||
        !s->duration_seconds || s->duration_seconds > 30) return -1;
    uint64_t start;
    if (mono(&start)) return -1;
    const uint64_t total=(uint64_t)s->fps*s->duration_seconds;
    rgb_pixel all[TENSOR_NATIVE_LEDS];
    for (uint64_t frame=0; frame<total; ++frame) {
        if (s->stop && *s->stop) return 1;
        uint64_t due=start+frame*UINT64_C(1000000000)/s->fps;
        int rc=wait_until(due,s->stop);
        if (rc) return rc;
        uint64_t now;
        if (mono(&now)) return -1;
        if (now < start) return -1;
        /* Drop late frames and render current monotonic time instead. */
        uint64_t current=(now-start)*s->fps/UINT64_C(1000000000);
        if (current>frame) {
            uint64_t bounded=current<total?current:total;
            s->global_frames_dropped += bounded-frame;
            frame=bounded;
            if (frame>=total) break;
        }
        if (s->provider(s->provider_context,now-start,all,
                        TENSOR_NATIVE_LEDS)) return -1;
        ++s->frames_rendered;
        for (size_t i=0;i<s->output_count;++i) {
            tensor_rgb_output *o=&s->output[i];
            /* Rate-limit against the scheduler's ideal frame timeline,
             * not successive wake-up timestamps. Otherwise ±1 ms clock
             * jitter converts a 20 FPS sink on a 20 FPS scheduler into
             * ~12 FPS even when the bus is fully available.
             * This is scheduled pacing, NOT a physical USB/SMBus FPS
             * measurement; late frames are still dropped above. */
            uint64_t scheduled_rel=frame*UINT64_C(1000000000)/s->fps;
            if (o->has_last &&
                scheduled_rel-o->last_submit_ns < o->min_period_ns) {
                ++o->rate_skipped;
                continue;
            }
            if (o->write(o->context,all+o->offset,o->count,now-start))
                return -1;
            o->last_submit_ns=scheduled_rel;
            o->has_last=1;
            ++o->sent;
        }
    }
    return 0;
}
int tensor_rgb_scene_provider(void *context, uint64_t elapsed_ns,
                              rgb_pixel *pixels, size_t count)
{
    const tensor_rgb_scene_ctx *shim=context;
    if (!shim || !shim->layout || !shim->scene) return -1;
    return rgb_render(shim->layout,shim->scene,elapsed_ns,pixels,count);
}
