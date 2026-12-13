/* SPDX-License-Identifier: GPL-3.0-or-later
 * Pure protocol and inventory tests. No network, devices or RGB writes.
 */
#define main tensor_rgb_manual_cli_main
#include "rgb_manual.c"
#undef main
#include <assert.h>

static void add16(uint8_t *buf, size_t *pos, uint16_t n)
{
    put16(buf + *pos, n);
    *pos += 2;
}
static void add32(uint8_t *buf, size_t *pos, uint32_t n)
{
    put32(buf + *pos, n);
    *pos += 4;
}
static void add_str(uint8_t *buf, size_t *pos, const char *s)
{
    size_t n = strlen(s) + 1;
    assert(n < 256);
    add16(buf, pos, (uint16_t)n);
    memcpy(buf + *pos, s, n);
    *pos += n;
}
static size_t make_device(uint8_t *buf, const char *name,
                          const char *loc, unsigned int leds,
                          unsigned int version, int matrix_bytes)
{
    size_t pos = 0;
    add32(buf, &pos, 0); /* fill in total length */
    add32(buf, &pos, 1); /* controller type */
    add_str(buf, &pos, name);
    add_str(buf, &pos, "Vendor");
    add_str(buf, &pos, "description");
    add_str(buf, &pos, "version");
    add_str(buf, &pos, "test-serial");
    add_str(buf, &pos, loc);
    add16(buf, &pos, 1);  /* modes */
    add32(buf, &pos, 0);  /* active mode */
    add_str(buf, &pos, "Rain");
    memset(buf + pos, 0, 48);
    pos += 48;
    add16(buf, &pos, 0);  /* mode colors */
    add16(buf, &pos, 1);  /* a real zone with a matrix and one segment */
    add_str(buf, &pos, "Test zone");
    add32(buf, &pos, 1);    /* type */
    add32(buf, &pos, 0);    /* min LEDs */
    add32(buf, &pos, 100);  /* max LEDs */
    add32(buf, &pos, leds);
    add16(buf, &pos, (uint16_t)(matrix_bytes ? 16 : 2));
    /* two cells; OpenLinkHub 4 reports length in bytes (8+2*4) */
    add32(buf, &pos, 1);    /* height */
    add32(buf, &pos, 2);    /* width */
    add32(buf, &pos, 0);    /* first cell */
    add32(buf, &pos, 1);    /* second cell */
    add16(buf, &pos, 1);    /* one segment (protocol v4+) */
    add_str(buf, &pos, "Segment");
    add32(buf, &pos, 1);    /* segment type */
    add32(buf, &pos, 0);    /* segment first LED */
    add32(buf, &pos, leds); /* segment LED count */
    if (version >= 5) add32(buf, &pos, 0); /* zone flags v5 */
    add16(buf, &pos, (uint16_t)leds);
    for (unsigned int i = 0; i < leds; ++i) {
        add_str(buf, &pos, "LED");
        add32(buf, &pos, i);
    }
    add16(buf, &pos, (uint16_t)leds);
    memset(buf + pos, 0, (size_t)leds * 4);
    pos += (size_t)leds * 4;
    if (version >= 5) {
        add16(buf, &pos, 0); /* v5 alternative LED display names */
        add32(buf, &pos, 0); /* v5 controller flags */
    }
    put32(buf, (uint32_t)pos);
    return pos;
}

int main(void)
{
    uint8_t frame[2048] = {0};
    struct {const char *name, *location; unsigned int leds; int expected;} cases[] = {
        {"Corsair Vengeance RGB DDR5", "I2C: PIIX4 (/dev/i2c-8), address 0x19", 10, RAM_A},
        {"Corsair Vengeance RGB DDR5", "I2C: PIIX4 (/dev/i2c-8), address 0x1B", 10, RAM_B},
        {"ASUS TUF GeForce RTX 5070 Gaming OC", "I2C: NVIDIA (/dev/i2c-11), address 0x67", 4, GPU},
        {"ASUS ROG STRIX X870-A GAMING WIFI", "HID: /dev/hidraw3", 13, ASUS},
    };
    for (size_t i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i) {
        Device dev = {0};
        size_t n = make_device(frame, cases[i].name, cases[i].location, cases[i].leds, 5, 0);
        assert(decode_device(frame, n, 5, &dev) == 0);
        assert(dev.leds == cases[i].leds);
        assert(!strcmp(dev.mode, "Rain"));
        assert(role(&dev) == cases[i].expected);
        assert(dev.leds == expected_leds[role(&dev)]);
        assert(decode_device(frame, n - 1, 5, &dev) == -1);
    }
    {
        Device invalid = {0};
        size_t n = make_device(frame, "Corsair Vengeance RGB DDR5",
                               "I2C: PIIX4 (/dev/i2c-8), address 0x51", 10, 5, 0);
        assert(decode_device(frame, n, 5, &invalid) == 0);
        assert(role(&invalid) == -1); /* SPD address is never a target */
        put32(frame, (uint32_t)(n + 1)); /* corrupted declared length */
        assert(decode_device(frame, n, 5, &invalid) != 0);
    }
    {
        Device olh = {0};
        size_t n = make_device(frame, "iCUE LINK System Hub",
                               "HID: /dev/hidraw4", 32, 4, 1);
        assert(decode_device(frame, n, 4, &olh) == 0);
        assert(olh.leds == 32);
        assert(!strcmp(olh.name, "iCUE LINK System Hub"));
    }
    uint8_t rgb[3];
    assert(parse_hex("FF8000", rgb) == 0);
    assert(rgb[0] == 255 && rgb[1] == 128 && rgb[2] == 0);
    assert(parse_hex("FF00", rgb) < 0);
    assert(parse_hex("GGGGGG", rgb) < 0);
    assert(parse_index("9", 10) == 9);
    assert(parse_index("10", 10) < 0);
    assert(parse_index("-1", 10) < 0);
    uint8_t word[4] = {0};
    put32(word, 0x00123456);
    assert(word[0] == 0x56 && word[1] == 0x34 && word[2] == 0x12 && word[3] == 0);
    puts("PASS: OpenRGB SDK v5 controllers, matrices, segments, four targets, SPD excluded");
    puts("PASS: colour and LED-index validation; NO hardware access");
    return 0;
}
