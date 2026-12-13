#define _POSIX_C_SOURCE 200809L
#include "rgb_engine.h"

#include <errno.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static void usage(const char *name)
{
    fprintf(stderr,
        "Usage: %s [--effect off|static|rainbow|wave|breathe|morph|aurora]"
        " [--frames 1..1000] [--fps 1..1000]"
        " [--speed 0..1000] [--brightness 0..1]"
        " [--set-led INDEX] [--set-color RRGGBB] [--bench FRAMES]\n"
        "Simulates RGB in memory only. Never accesses real hardware.\n", name);
}

static int unsigned_number(const char *s, unsigned long *value)
{
    char *end = NULL;
    errno = 0;
    const unsigned long n = strtoul(s, &end, 10);
    if (errno || !*s || !end || *end) return -1;
    *value = n;
    return 0;
}

static int floating_number(const char *s, double *value)
{
    char *end = NULL;
    errno = 0;
    const double n = strtod(s, &end);
    if (errno || !*s || !end || *end) return -1;
    *value = n;
    return 0;
}

static double monotonic_seconds(void)
{
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC, &t) != 0) return -1.0;
    return (double)t.tv_sec + (double)t.tv_nsec / 1000000000.0;
}

int main(int argc, char **argv)
{
    rgb_layout layout;
    if (rgb_tensor_layout(&layout) != 0) return 1;
    rgb_pixel frame[RGB_MAX_LEDS] = {{0}};
    rgb_scene scene = {
        RGB_RAINBOW, {255, 0, 0}, {0, 0, 255}, 0.7, 0.25, 1.0
    };
    unsigned long frames = 3, fps = 60, override_led = 0, benchmark = 0;
    int have_override = 0, have_color = 0;
    rgb_pixel override_color = {255, 255, 255};

    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--help")) {
            usage(argv[0]);
            return 0;
        }
        if (i + 1 >= argc) { usage(argv[0]); return 2; }
        const char *key = argv[i++];
        const char *value = argv[i];
        if (!strcmp(key, "--effect")) {
            if (!strcmp(value, "off")) scene.effect = RGB_OFF;
            else if (!strcmp(value, "static")) scene.effect = RGB_STATIC;
            else if (!strcmp(value, "rainbow")) scene.effect = RGB_RAINBOW;
            else if (!strcmp(value, "wave")) scene.effect = RGB_WAVE;
            else if (!strcmp(value, "breathe")) scene.effect = RGB_BREATHE;
            else if (!strcmp(value, "morph")) scene.effect = RGB_MORPH;
            else if (!strcmp(value, "aurora")) scene.effect = RGB_AURORA;
            else { usage(argv[0]); return 2; }
        } else if (!strcmp(key, "--fps")) {
            if (unsigned_number(value, &fps) || fps < 1 || fps > 1000) return 2;
        } else if (!strcmp(key, "--frames")) {
            if (unsigned_number(value, &frames) || frames < 1 || frames > 1000) return 2;
        } else if (!strcmp(key, "--bench")) {
            if (unsigned_number(value, &benchmark) || benchmark < 1 ||
                benchmark > 10000000UL) return 2;
        } else if (!strcmp(key, "--speed")) {
            if (floating_number(value, &scene.cycles_per_second)) return 2;
        } else if (!strcmp(key, "--brightness")) {
            if (floating_number(value, &scene.brightness)) return 2;
        } else if (!strcmp(key, "--set-led")) {
            if (unsigned_number(value, &override_led) ||
                override_led >= layout.led_count) return 2;
            have_override = 1;
        } else if (!strcmp(key, "--set-color")) {
            if (rgb_parse_hex(value, &override_color)) return 2;
            have_color = 1;
        } else {
            usage(argv[0]); return 2;
        }
    }
    if (have_override != have_color) {
        fprintf(stderr, "--set-led and --set-color must be used together\n");
        return 2;
    }
    if (benchmark) {
        const double start = monotonic_seconds();
        if (start < 0.0) return 1;
        for (unsigned long i = 0; i < benchmark; i++) {
            const uint64_t t = (uint64_t)i * UINT64_C(1000000);
            if (rgb_render(&layout, &scene, t, frame, RGB_MAX_LEDS)) return 1;
        }
        const double elapsed = monotonic_seconds() - start;
        printf("CPU-only render benchmark: frames=%lu LEDs=%zu seconds=%.6f"
               " frames/s=%.0f LED-updates/s=%.0f checksum=%" PRIu64 "\n",
               benchmark, layout.led_count, elapsed,
               elapsed > 0.0 ? benchmark / elapsed : 0.0,
               elapsed > 0.0 ? benchmark * layout.led_count / elapsed : 0.0,
               rgb_checksum(frame, layout.led_count));
        return 0;
    }
    printf("Simulation only: %zu LEDs across %zu zones; no hardware I/O\n",
           layout.led_count, layout.zone_count);
    for (size_t i = 0; i < layout.zone_count; i++) {
        const rgb_zone z = layout.zones[i];
        printf("  zone %zu: %-15s indexes %zu-%zu\n",
               i, z.name, z.first, z.first + z.count - 1);
    }
    for (unsigned long i = 0; i < frames; i++) {
        const uint64_t t = ((uint64_t)i * UINT64_C(1000000000)) / fps;
        if (rgb_render(&layout, &scene, t, frame, RGB_MAX_LEDS)) {
            fprintf(stderr, "Invalid RGB scene\n");
            return 2;
        }
        if (have_override &&
            rgb_set_led(&layout, frame, RGB_MAX_LEDS, override_led, override_color))
            return 2;
        printf("frame=%lu t_ns=%" PRIu64 " checksum=%" PRIu64
               " led0=#%02X%02X%02X",
               i, t, rgb_checksum(frame, layout.led_count),
               frame[0].red, frame[0].green, frame[0].blue);
        if (have_override)
            printf(" led%lu=#%02X%02X%02X", override_led,
                   frame[override_led].red, frame[override_led].green,
                   frame[override_led].blue);
        putchar('\n');
    }
    return 0;
}
