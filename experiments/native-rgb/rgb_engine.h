#ifndef TENSOR_NATIVE_RGB_ENGINE_H
#define TENSOR_NATIVE_RGB_ENGINE_H

#include <stddef.h>
#include <stdint.h>

#define RGB_MAX_LEDS 1024u
#define RGB_MAX_ZONES 32u

typedef struct {
    uint8_t red;
    uint8_t green;
    uint8_t blue;
} rgb_pixel;

typedef struct {
    const char *name;
    size_t first;
    size_t count;
} rgb_zone;

typedef struct {
    rgb_zone zones[RGB_MAX_ZONES];
    size_t zone_count;
    size_t led_count;
} rgb_layout;

typedef enum {
    RGB_OFF,
    RGB_STATIC,
    RGB_RAINBOW,
    RGB_WAVE,
    RGB_BREATHE,
    RGB_MORPH,
    RGB_AURORA
} rgb_effect;

typedef struct {
    rgb_effect effect;
    rgb_pixel primary;
    rgb_pixel secondary;
    double brightness;         /* 0.0 - 1.0 */
    double cycles_per_second;  /* 0.0 - 1000.0 */
    double spatial_cycles;     /* 0.0 - 1000.0 across the full layout */
} rgb_scene;

/* Tensor inventory verified 2026-12-09: 69 LEDs; Commander LEDs excluded. */
int rgb_tensor_layout(rgb_layout *layout);

/* Pure CPU functions: never open or communicate with a hardware device. */
int rgb_render(const rgb_layout *layout, const rgb_scene *scene,
               uint64_t monotonic_ns, rgb_pixel *out, size_t capacity);
int rgb_set_led(const rgb_layout *layout, rgb_pixel *frame, size_t capacity,
                size_t index, rgb_pixel value);
int rgb_fill_zone(const rgb_layout *layout, rgb_pixel *frame, size_t capacity,
                  size_t zone_index, rgb_pixel value);
int rgb_parse_hex(const char *hex, rgb_pixel *result);
uint64_t rgb_checksum(const rgb_pixel *frame, size_t count);

#endif
