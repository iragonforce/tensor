#include "rgb_engine.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static int pixel_eq(rgb_pixel a, rgb_pixel b)
{
    return a.red == b.red && a.green == b.green && a.blue == b.blue;
}

int main(void)
{
    rgb_layout layout;
    rgb_pixel a[RGB_MAX_LEDS] = {{0}};
    rgb_pixel b[RGB_MAX_LEDS] = {{0}};
    rgb_pixel red = {255, 0, 0};
    rgb_pixel green = {0, 255, 0};
    rgb_pixel blue = {0, 0, 255};
    rgb_pixel black = {0, 0, 0};

    assert(rgb_tensor_layout(&layout) == 0);
    assert(layout.led_count == 69);
    assert(layout.zone_count == 9);
    assert(layout.zones[4].first == 27);
    assert(layout.zones[4].count == 10);
    assert(layout.zones[8].first == 61);

    rgb_scene scene = {RGB_STATIC, red, blue, 1.0, 1.0, 0.0};
    assert(rgb_render(&layout, &scene, 0, a, RGB_MAX_LEDS) == 0);
    for (size_t i = 0; i < layout.led_count; i++) assert(pixel_eq(a[i], red));

    assert(rgb_fill_zone(&layout, a, RGB_MAX_LEDS, 4, green) == 0);
    assert(pixel_eq(a[26], red));
    for (size_t i = 27; i <= 36; i++) assert(pixel_eq(a[i], green));
    assert(pixel_eq(a[37], red));
    assert(rgb_set_led(&layout, a, RGB_MAX_LEDS, 27, blue) == 0);
    assert(pixel_eq(a[27], blue));

    assert(rgb_set_led(&layout, a, RGB_MAX_LEDS, 69, red) != 0);
    assert(rgb_fill_zone(&layout, a, RGB_MAX_LEDS, 9, red) != 0);
    assert(rgb_render(&layout, &scene, 0, a, 68) != 0);

    scene.effect = RGB_OFF;
    assert(rgb_render(&layout, &scene, 0, a, RGB_MAX_LEDS) == 0);
    for (size_t i = 0; i < layout.led_count; i++) assert(pixel_eq(a[i], black));

    scene.effect = RGB_RAINBOW;
    scene.spatial_cycles = 1.0;
    assert(rgb_render(&layout, &scene, 0, a, RGB_MAX_LEDS) == 0);
    assert(pixel_eq(a[0], red));
    assert(!pixel_eq(a[0], a[34]));
    assert(rgb_render(&layout, &scene, 0, b, RGB_MAX_LEDS) == 0);
    assert(memcmp(a, b, layout.led_count * sizeof(rgb_pixel)) == 0);
    assert(rgb_render(&layout, &scene, 250000000ULL, b, RGB_MAX_LEDS) == 0);
    assert(rgb_checksum(a, layout.led_count) != rgb_checksum(b, layout.led_count));

    scene.effect = RGB_WAVE;
    scene.spatial_cycles = 0.0;
    assert(rgb_render(&layout, &scene, 0, a, RGB_MAX_LEDS) == 0);
    assert(pixel_eq(a[0], (rgb_pixel){128, 0, 128}));
    assert(rgb_render(&layout, &scene, 250000000ULL, a, RGB_MAX_LEDS) == 0);
    assert(pixel_eq(a[0], blue));

    scene.effect = RGB_BREATHE;
    assert(rgb_render(&layout, &scene, 0, a, RGB_MAX_LEDS) == 0);
    assert(pixel_eq(a[0], red));
    assert(rgb_render(&layout, &scene, 500000000ULL, a, RGB_MAX_LEDS) == 0);
    assert(pixel_eq(a[0], black));

    scene.brightness = 0.0;
    assert(rgb_render(&layout, &scene, 0, a, RGB_MAX_LEDS) == 0);
    assert(pixel_eq(a[0], black));
    scene.brightness = 1.1;
    assert(rgb_render(&layout, &scene, 0, a, RGB_MAX_LEDS) != 0);
    scene.brightness = 1.0;
    scene.cycles_per_second = -1.0;
    assert(rgb_render(&layout, &scene, 0, a, RGB_MAX_LEDS) != 0);

    rgb_pixel parsed;
    assert(rgb_parse_hex("#00ff80", &parsed) == 0);
    assert(pixel_eq(parsed, (rgb_pixel){0, 255, 128}));
    assert(rgb_parse_hex("zzzzzz", &parsed) != 0);
    assert(rgb_parse_hex("#f00", &parsed) != 0);

    puts("PASS: topology, single-LED writes, zones, effects, timing, bounds and validation");
    return 0;
}
