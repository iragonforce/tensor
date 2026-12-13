/* SPDX-License-Identifier: GPL-3.0-or-later
 * Tensor RGB animation streamer: OpenRGB owns physical SMBus/HID devices.
 * Explicit --live required; otherwise renders frames purely in memory.
 * This intentionally does NOT talk to OpenLinkHub or Corsair cooling.
 */
#define _POSIX_C_SOURCE 200809L
#define main tensor_manual_embedded_main
#include "rgb_manual.c"
#undef main

#include "rgb_engine.h"
#include <inttypes.h>
#include <math.h>
#include <signal.h>

static volatile sig_atomic_t interrupted = 0;

#ifndef RGB_STREAM_TEST
static void stop_signal(int unused)
{
    (void)unused;
    interrupted = 1;
}
#endif

typedef struct {
    rgb_scene scene;
    unsigned int fps;
    unsigned int seconds;
    int target;
    int live;
} StreamOptions;

typedef struct {
    uint64_t frames_submitted;
    uint64_t frames_skipped;
    uint64_t packets;
    double mean_submit_ms;
    double maximum_submit_ms;
    double elapsed_s;
    uint64_t last_checksum;
} StreamStats;

static int native_layout(rgb_layout *layout)
{
    if (!layout) return -1;
    memset(layout, 0, sizeof(*layout));
    size_t first = 0;
    for (size_t i = 0; i < NATIVE_COUNT; i++) {
        layout->zones[i] = (rgb_zone){role_name[i], first, expected_leds[i]};
        first += expected_leds[i];
    }
    layout->zone_count = NATIVE_COUNT;
    layout->led_count = first;
    return first == 37 ? 0 : -1;
}

static uint64_t nanos_now(void)
{
    struct timespec now;
    if (clock_gettime(CLOCK_MONOTONIC, &now)) return 0;
    return (uint64_t)now.tv_sec * UINT64_C(1000000000) + (uint64_t)now.tv_nsec;
}

static int sleep_until(uint64_t ns)
{
    struct timespec t = {
        .tv_sec = (time_t)(ns / UINT64_C(1000000000)),
        .tv_nsec = (long)(ns % UINT64_C(1000000000))
    };
    for (;;) {
        if (interrupted) return -1;
        int rc = clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &t, NULL);
        if (rc == 0) return 0;
        if (rc != EINTR) return -1;
    }
}

static int send_frame(int fd, const Device *devices, const rgb_pixel *pixels,
                      int target, unsigned int *packets)
{
    const unsigned int first = target < 0 ? 0 : (unsigned int)target;
    const unsigned int end = target < 0 ? NATIVE_COUNT : (unsigned int)target + 1;
    unsigned int offset = 0;
    *packets = 0;
    for (unsigned int i = 0; i < NATIVE_COUNT; ++i) {
        unsigned int count = expected_leds[i];
        if (i >= first && i < end) {
            /* OpenRGB update LEDs: total bytes, count, 4 bytes/LED. */
            uint8_t payload[6 + 13 * 4] = {0};
            put32(payload, 6u + count * 4u);
            put16(payload + 4, (uint16_t)count);
            for (unsigned int j = 0; j < count; ++j) {
                const rgb_pixel p = pixels[offset + j];
                payload[6 + 4*j + 0] = p.red;
                payload[6 + 4*j + 1] = p.green;
                payload[6 + 4*j + 2] = p.blue;
            }
            if (send_packet(fd, devices[i].id, SDK_SET_LEDS,
                            payload, (uint32_t)(6u + count * 4u)))
                return -1;
            ++*packets;
        }
        offset += count;
    }
    return 0;
}

static int begin_manual(int fd, const Device *devices, int target)
{
    const int first = target < 0 ? 0 : target;
    const int end = target < 0 ? NATIVE_COUNT : target + 1;
    for (int i = first; i < end; i++)
        if (send_packet(fd, devices[i].id, SDK_SET_CUSTOM, NULL, 0)) return -1;
    return 0;
}

static int stream_scene(const StreamOptions *opts, int fd,
                        const Device *devices, StreamStats *stats)
{
    rgb_layout layout;
    if (!opts || !stats || native_layout(&layout)) return -1;
    if (opts->fps < 1 || opts->fps > 120 || opts->seconds < 1 ||
        opts->seconds > 30 || (opts->live && (!devices || fd < 0)))
        return -1;
    const uint64_t total = (uint64_t)opts->fps * opts->seconds;
    rgb_pixel pixels[37] = {{0}};
    const uint64_t start = nanos_now();
    if (!start) return -1;
    uint64_t index = 0;
    while (index < total && !interrupted) {
        uint64_t due = start + index * UINT64_C(1000000000) / opts->fps;
        if (opts->live && sleep_until(due)) break;
        uint64_t now = opts->live ? nanos_now() :
                       start + index * UINT64_C(1000000000) / opts->fps;
        if (now < start) return -1;
        if (opts->live) {
            /* A slow SMBus controller must not generate frame backlogs. */
            uint64_t real_index = (now - start) * opts->fps /
                                  UINT64_C(1000000000);
            if (real_index > index) {
                uint64_t bounded = real_index < total ? real_index : total;
                stats->frames_skipped += bounded - index;
                index = bounded;
                if (index >= total) break;
            }
        }
        uint64_t offset = now - start;
        if (rgb_render(&layout, &opts->scene, offset, pixels, 37))
            return -1;
        stats->last_checksum = rgb_checksum(pixels, layout.led_count);
        if (opts->live) {
            uint64_t before = nanos_now();
            unsigned int packets = 0;
            if (send_frame(fd, devices, pixels, opts->target, &packets))
                return -1;
            uint64_t after = nanos_now();
            if (after < before) return -1;
            double ms = (double)(after - before) / 1.0e6;
            stats->mean_submit_ms += ms;
            if (ms > stats->maximum_submit_ms)
                stats->maximum_submit_ms = ms;
            stats->packets += packets;
        }
        stats->frames_submitted++;
        ++index;
    }
    const uint64_t end = nanos_now();
    stats->elapsed_s = opts->live && end >= start
                       ? (double)(end - start) / 1.0e9
                       : (double)opts->seconds;
    if (stats->frames_submitted && opts->live)
        stats->mean_submit_ms /= (double)stats->frames_submitted;
    return interrupted ? 130 : 0;
}

static int parse_double(const char *text, double *value, double lo, double hi)
{
    char *end = NULL;
    errno = 0;
    const double number = strtod(text, &end);
    if (errno || !text[0] || !end || *end || !isfinite(number) ||
        number < lo || number > hi) return -1;
    *value = number;
    return 0;
}

static int parse_uint(const char *text, unsigned int *value,
                      unsigned int lo, unsigned int hi)
{
    char *end = NULL;
    errno = 0;
    if (!text[0] || text[0] == '-') return -1;
    unsigned long n = strtoul(text, &end, 10);
    if (errno || !end || *end || n < lo || n > hi) return -1;
    *value = (unsigned int)n;
    return 0;
}

#ifndef RGB_STREAM_TEST
static void stream_help(void)
{
    puts("Tensor RGB real-time C renderer (37 OpenRGB LEDs; cooling untouched)");
    puts("  rgb-stream --effect aurora|rainbow|wave|morph|breathe|static|off");
    puts("             [--fps 1..120] [--seconds 1..30] [--speed 0..10]");
    puts("             [--spatial 0..10] [--brightness 0..1]");
    puts("             [--color RRGGBB] [--color2 RRGGBB]");
    puts("             [--target native-all|ram-a|ram-b|gpu|board] [--live]");
    puts("Default = DRY RUN. --live changes lighting using existing OpenRGB.");
    puts("Restore saved effects manually afterward using rgb-default.");
}
#endif

static int parse_options(int argc, char **argv, StreamOptions *options)
{
    if (!options) return -1;
    *options = (StreamOptions){
        .scene = {RGB_AURORA, {255, 0, 140}, {0, 180, 255}, 0.7, 0.4, 1.3},
        .fps = 60, .seconds = 5, .target = -1, .live = 0
    };
    for (int i = 1; i < argc; i++) {
        const char *key = argv[i];
        if (!strcmp(key, "--live")) {
            options->live = 1;
            continue;
        }
        if (i + 1 >= argc) return -1;
        const char *value = argv[++i];
        if (!strcmp(key, "--effect")) {
            if (!strcmp(value, "off")) options->scene.effect = RGB_OFF;
            else if (!strcmp(value, "static")) options->scene.effect = RGB_STATIC;
            else if (!strcmp(value, "rainbow")) options->scene.effect = RGB_RAINBOW;
            else if (!strcmp(value, "wave")) options->scene.effect = RGB_WAVE;
            else if (!strcmp(value, "morph")) {
                options->scene.effect = RGB_MORPH;
                options->scene.spatial_cycles = 0.0;
            } else if (!strcmp(value, "aurora")) options->scene.effect = RGB_AURORA;
            else if (!strcmp(value, "breathe")) options->scene.effect = RGB_BREATHE;
            else return -1;
        } else if (!strcmp(key, "--fps")) {
            if (parse_uint(value, &options->fps, 1, 120)) return -1;
        } else if (!strcmp(key, "--seconds")) {
            if (parse_uint(value, &options->seconds, 1, 30)) return -1;
        } else if (!strcmp(key, "--speed")) {
            if (parse_double(value, &options->scene.cycles_per_second, 0, 10)) return -1;
        } else if (!strcmp(key, "--spatial")) {
            if (parse_double(value, &options->scene.spatial_cycles, 0, 10)) return -1;
        } else if (!strcmp(key, "--brightness")) {
            if (parse_double(value, &options->scene.brightness, 0, 1)) return -1;
        } else if (!strcmp(key, "--color")) {
            if (rgb_parse_hex(value, &options->scene.primary)) return -1;
        } else if (!strcmp(key, "--color2")) {
            if (rgb_parse_hex(value, &options->scene.secondary)) return -1;
        } else if (!strcmp(key, "--target")) {
            if (!strcmp(value, "native-all")) options->target = -1;
            else {
                int match = -1;
                for (int j = 0; j < NATIVE_COUNT; j++)
                    if (!strcmp(value, role_name[j])) match = j;
                if (match < 0) return -1;
                options->target = match;
            }
        } else {
            return -1;
        }
    }
    return 0;
}

#ifndef RGB_STREAM_TEST
int main(int argc, char **argv)
{
    if (argc == 2 && !strcmp(argv[1], "--help")) {
        stream_help();
        return 0;
    }
    StreamOptions options;
    if (parse_options(argc, argv, &options)) {
        stream_help();
        return 2;
    }
    Context ctx = {.fd=-1, .locked_standby=-1, .locked_rgb=-1};
    Device devices[NATIVE_COUNT] = {{0}};
    if (options.live) {
        if (acquire(&ctx) || (ctx.fd = connect_sdk()) < 0 ||
            discover(ctx.fd, devices)) {
            fputs("BLOCKED: RGB standby locks or verified OpenRGB inventory unavailable\n",
                  stderr);
            release(&ctx);
            return 2;
        }
        struct sigaction action = {.sa_handler = stop_signal};
        sigemptyset(&action.sa_mask);
        (void)sigaction(SIGINT, &action, NULL);
        (void)sigaction(SIGTERM, &action, NULL);
        if (begin_manual(ctx.fd, devices, options.target)) {
            fputs("OpenRGB custom-mode request failed\n", stderr);
            release(&ctx);
            return 2;
        }
    }
    StreamStats stats = {0};
    int result = stream_scene(&options, ctx.fd, devices, &stats);
    release(&ctx);
    printf("Mode=%s target=%s frames=%" PRIu64 " skipped=%" PRIu64
           " packets=%" PRIu64 " elapsed=%.3fs mean_submit=%.4fms"
           " max_submit=%.4fms checksum=%" PRIu64 "\n",
           options.live ? "SDK-LIVE" : "OFFLINE",
           options.target < 0 ? "native-all" : role_name[options.target],
           stats.frames_submitted, stats.frames_skipped,
           stats.packets, stats.elapsed_s, stats.mean_submit_ms,
           stats.maximum_submit_ms, stats.last_checksum);
    if (options.live)
        puts("SDK submission timing is not measured physical LED refresh.");
    return result < 0 ? 1 : result;
}
#endif
