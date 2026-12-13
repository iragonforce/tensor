#include "rgb_engine.h"

#include <math.h>
#include <string.h>

#define RGB_TAU 6.28318530717958647692

static rgb_pixel scale(rgb_pixel p, double brightness)
{
    rgb_pixel out = {
        (uint8_t)lround((double)p.red * brightness),
        (uint8_t)lround((double)p.green * brightness),
        (uint8_t)lround((double)p.blue * brightness)
    };
    return out;
}

static rgb_pixel blend(rgb_pixel a, rgb_pixel b, double fraction)
{
    rgb_pixel out = {
        (uint8_t)lround(a.red + ((double)b.red - a.red) * fraction),
        (uint8_t)lround(a.green + ((double)b.green - a.green) * fraction),
        (uint8_t)lround(a.blue + ((double)b.blue - a.blue) * fraction)
    };
    return out;
}

static rgb_pixel rainbow(double phase)
{
    const double hue = phase - floor(phase);
    const double position = hue * 6.0;
    const int section = (int)position;
    const double fractional = position - section;
    const uint8_t raised = (uint8_t)lround(255.0 * fractional);
    const uint8_t lowered = (uint8_t)lround(255.0 * (1.0 - fractional));
    switch (section) {
        case 0: return (rgb_pixel){255, raised, 0};
        case 1: return (rgb_pixel){lowered, 255, 0};
        case 2: return (rgb_pixel){0, 255, raised};
        case 3: return (rgb_pixel){0, lowered, 255};
        case 4: return (rgb_pixel){raised, 0, 255};
        default: return (rgb_pixel){255, 0, lowered};
    }
}

static int valid_layout(const rgb_layout *layout, size_t capacity)
{
    if (!layout || !layout->led_count || layout->led_count > RGB_MAX_LEDS ||
        layout->led_count > capacity || layout->zone_count > RGB_MAX_ZONES)
        return 0;
    for (size_t i = 0; i < layout->zone_count; i++) {
        const rgb_zone *z = &layout->zones[i];
        if (z->first > layout->led_count ||
            z->count > layout->led_count - z->first)
            return 0;
    }
    return 1;
}

int rgb_tensor_layout(rgb_layout *layout)
{
    if (!layout) return -1;
    /* Logical LED order; physical positions and Commander counts TBD. */
    static const struct { const char *name; size_t count; } zones[] = {
        {"ram-a", 10}, {"ram-b", 10}, {"rtx-5070", 4},
        {"asus-board", 3}, {"argb-header-1", 10},
        {"link-rx-1", 8}, {"link-rx-2", 8},
        {"link-rx-3", 8}, {"link-rx-4", 8}
    };
    memset(layout, 0, sizeof(*layout));
    for (size_t i = 0; i < sizeof(zones) / sizeof(zones[0]); i++) {
        layout->zones[i] = (rgb_zone){zones[i].name, layout->led_count, zones[i].count};
        layout->led_count += zones[i].count;
        layout->zone_count++;
    }
    return layout->led_count == 69 ? 0 : -1;
}

int rgb_render(const rgb_layout *layout, const rgb_scene *scene,
               uint64_t monotonic_ns, rgb_pixel *out, size_t capacity)
{
    if (!out || !scene || !valid_layout(layout, capacity) ||
        !isfinite(scene->brightness) || scene->brightness < 0.0 ||
        scene->brightness > 1.0 ||
        !isfinite(scene->cycles_per_second) ||
        scene->cycles_per_second < 0.0 || scene->cycles_per_second > 1000.0 ||
        !isfinite(scene->spatial_cycles) ||
        scene->spatial_cycles < 0.0 || scene->spatial_cycles > 1000.0 ||
        scene->effect < RGB_OFF || scene->effect > RGB_AURORA)
        return -1;

    const double seconds = (double)monotonic_ns / 1000000000.0;
    const double elapsed_cycles = seconds * scene->cycles_per_second;
    for (size_t i = 0; i < layout->led_count; ++i) {
        const double spatial = ((double)i / (double)layout->led_count) *
                               scene->spatial_cycles;
        const double phase = elapsed_cycles + spatial;
        rgb_pixel pixel = {0, 0, 0};
        switch (scene->effect) {
            case RGB_OFF:
                break;
            case RGB_STATIC:
                pixel = scene->primary;
                break;
            case RGB_RAINBOW:
                pixel = rainbow(phase);
                break;
            case RGB_WAVE:
                pixel = blend(scene->primary, scene->secondary,
                              0.5 + 0.5 * sin(RGB_TAU * phase));
                break;
            case RGB_BREATHE:
                pixel = scale(scene->primary,
                              0.5 + 0.5 * cos(RGB_TAU * phase));
                break;
            case RGB_MORPH:
                /* Continuous, no discontinuity at the transition. */
                pixel = blend(scene->primary, scene->secondary,
                              0.5 - 0.5 * cos(RGB_TAU * phase));
                break;
            case RGB_AURORA: {
                /* Phase-warped, spatially travelling spectral/tint layers.
                 * No frame-count dependency, random flicker or abrupt cuts. */
                const double warp =
                    0.17 * sin(RGB_TAU * (0.47 * elapsed_cycles + 0.7 * spatial));
                const rgb_pixel spectral = rainbow(phase * 0.28 + warp);
                const double tint_phase =
                    0.5 + 0.5 * sin(RGB_TAU *
                                    (0.40 * elapsed_cycles - 0.75 * spatial));
                const rgb_pixel tint =
                    blend(scene->primary, scene->secondary, tint_phase);
                pixel = blend(spectral, tint, 0.58);
                const double glow = 0.75 + 0.25 *
                    (0.5 + 0.5 * sin(RGB_TAU *
                                    (0.67 * elapsed_cycles - 1.1 * spatial)));
                pixel = scale(pixel, glow);
                break;
            }
        }
        out[i] = scale(pixel, scene->brightness);
    }
    return 0;
}

int rgb_set_led(const rgb_layout *layout, rgb_pixel *frame, size_t capacity,
                size_t index, rgb_pixel value)
{
    if (!frame || !valid_layout(layout, capacity) || index >= layout->led_count)
        return -1;
    frame[index] = value;
    return 0;
}

int rgb_fill_zone(const rgb_layout *layout, rgb_pixel *frame, size_t capacity,
                  size_t zone_index, rgb_pixel value)
{
    if (!frame || !valid_layout(layout, capacity) || zone_index >= layout->zone_count)
        return -1;
    const rgb_zone z = layout->zones[zone_index];
    for (size_t i = z.first; i < z.first + z.count; ++i) frame[i] = value;
    return 0;
}

static int hex_nibble(char c)
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

int rgb_parse_hex(const char *hex, rgb_pixel *result)
{
    if (!hex || !result) return -1;
    if (*hex == '#') ++hex;
    if (strlen(hex) != 6) return -1;
    int nibbles[6];
    for (size_t i = 0; i < 6; ++i) {
        nibbles[i] = hex_nibble(hex[i]);
        if (nibbles[i] < 0) return -1;
    }
    *result = (rgb_pixel){
        (uint8_t)((nibbles[0] << 4) | nibbles[1]),
        (uint8_t)((nibbles[2] << 4) | nibbles[3]),
        (uint8_t)((nibbles[4] << 4) | nibbles[5])
    };
    return 0;
}

uint64_t rgb_checksum(const rgb_pixel *frame, size_t count)
{
    if (!frame) return 0;
    uint64_t value = UINT64_C(14695981039346656037);
    for (size_t i = 0; i < count; i++) {
        const uint8_t channels[] = {frame[i].red, frame[i].green, frame[i].blue};
        for (size_t j = 0; j < 3; j++) {
            value ^= channels[j];
            value *= UINT64_C(1099511628211);
        }
    }
    return value;
}
