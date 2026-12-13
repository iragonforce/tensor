/* SPDX-License-Identifier: GPL-3.0-or-later
 * Tensor low-latency MANUAL RGB control through the existing OpenRGB owner.
 *
 * NO /dev access. NO OpenLinkHub/cooling commands. No native SMBus driver.
 * OpenRGB SDK protocol v5, negotiated over loopback TCP; every request
 * re-discovers and verifies all four controllers before any RGB write.
 */
#define _POSIX_C_SOURCE 200809L
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/file.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

#define SDK_MAX 65536u
#define SDK_VERSION 5u
#define SDK_COUNT 0u
#define SDK_DATA 1u
#define SDK_VERSION_CMD 40u
#define SDK_SET_CUSTOM 1100u
#define SDK_SET_LEDS 1050u
#define SDK_SET_ONE 1052u

enum { RAM_A, RAM_B, GPU, ASUS, NATIVE_COUNT };
static const char *role_name[NATIVE_COUNT] = {
    "ram-a", "ram-b", "gpu", "board"
};
static const unsigned int expected_leds[NATIVE_COUNT] = {10, 10, 4, 13};

typedef struct {
    const uint8_t *data;
    size_t size;
    size_t cursor;
    int valid;
} Reader;

typedef struct {
    uint32_t id;
    unsigned int leds;
    char name[128];
    char location[256];
    char mode[64];
} Device;

typedef struct {
    int fd;
    int locked_standby;
    int locked_rgb;
} Context;

static uint16_t read16(Reader *r)
{
    if (!r->valid || r->cursor + 2 > r->size) { r->valid = 0; return 0; }
    const uint8_t *p = r->data + r->cursor;
    r->cursor += 2;
    return (uint16_t)((uint16_t)p[0] | ((uint16_t)p[1] << 8));
}

static uint32_t read32(Reader *r)
{
    if (!r->valid || r->cursor + 4 > r->size) { r->valid = 0; return 0; }
    const uint8_t *p = r->data + r->cursor;
    r->cursor += 4;
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) |
           ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void skip(Reader *r, size_t n)
{
    if (!r->valid || n > r->size - r->cursor) { r->valid = 0; return; }
    r->cursor += n;
}

static void read_string(Reader *r, char *out, size_t capacity)
{
    uint16_t length = read16(r);
    if (!r->valid || !length || length > r->size - r->cursor ||
        !capacity || length > capacity || r->data[r->cursor + length - 1] != 0) {
        r->valid = 0;
        return;
    }
    memcpy(out, r->data + r->cursor, length);
    r->cursor += length;
}

static int decode_device(const uint8_t *data, size_t n, unsigned int version,
                         Device *result)
{
    Reader r = {data, n, 0, 1};
    uint32_t record_len = read32(&r);
    if (record_len != n && record_len != n - 4) return -1;
    (void)read32(&r); /* device type */
    read_string(&r, result->name, sizeof(result->name));
    if (version >= 1) {
        char vendor[256] = {0};
        read_string(&r, vendor, sizeof(vendor));
    }
    for (unsigned int i = 0; i < 3; ++i) {
        char scratch[256] = {0}; /* description, version, serial */
        read_string(&r, scratch, sizeof(scratch));
    }
    read_string(&r, result->location, sizeof(result->location));
    unsigned int modes = read16(&r);
    int active = (int)read32(&r);
    if (!r.valid || modes > 128 || active < 0 || (unsigned int)active >= modes)
        return -1;
    for (unsigned int i = 0; i < modes && r.valid; ++i) {
        char name[128] = {0};
        read_string(&r, name, sizeof(name));
        if (i == (unsigned int)active)
            memcpy(result->mode, name, sizeof(name) < sizeof(result->mode) ?
                   sizeof(name) : sizeof(result->mode) - 1);
        skip(&r, version >= 3 ? 48 : 36);
        unsigned int colors = read16(&r);
        if (colors > 4096) return -1;
        skip(&r, (size_t)colors * 4);
    }
    unsigned int zones = read16(&r);
    if (zones > 128) return -1;
    for (unsigned int i = 0; i < zones && r.valid; ++i) {
        char scratch[256] = {0};
        read_string(&r, scratch, sizeof(scratch));
        skip(&r, 16);
        /* zone_matrix_len counts 32-bit matrix cells, not bytes.
         * Nonempty matrices carry height + width + that many cells. */
        unsigned int matrix_len = read16(&r);
        if (matrix_len) {
            uint32_t height = read32(&r);
            uint32_t width = read32(&r);
            uint64_t cells = (uint64_t)height * (uint64_t)width;
            /* Upstream OpenRGB SDK encodes a matrix length as cell count.
             * OpenLinkHub's target server v4 encodes its length in bytes,
             * including the 8-byte dimensions header. Accept either
             * explicitly, and always consume the same validated cells. */
            if (!cells || cells > 4096 ||
                (matrix_len != cells && matrix_len != 8u + 4u * cells))
                return -1;
            skip(&r, (size_t)cells * 4);
        }
        if (version >= 4) {
            unsigned int segments = read16(&r);
            if (segments > 128) return -1;
            for (unsigned int j = 0; j < segments && r.valid; ++j) {
                char segment[256] = {0};
                read_string(&r, segment, sizeof(segment));
                skip(&r, 12);
            }
        }
        if (version >= 5) skip(&r, 4);
    }
    unsigned int leds = read16(&r);
    if (leds > 1024) return -1;
    for (unsigned int i = 0; i < leds && r.valid; ++i) {
        char name[256] = {0};
        read_string(&r, name, sizeof(name));
        skip(&r, 4);
    }
    unsigned int color_count = read16(&r);
    if (color_count != leds || !leds) return -1;
    skip(&r, (size_t)color_count * 4);
    if (version >= 5) {
        unsigned int display_names = read16(&r);
        if (display_names > 1024) return -1;
        for (unsigned int i = 0; i < display_names && r.valid; ++i) {
            char name[256] = {0};
            read_string(&r, name, sizeof(name));
        }
        skip(&r, 4); /* controller flags */
    }
    if (!r.valid || r.cursor != n || !result->mode[0]) return -1;
    result->leds = leds;
    return 0;
}

static void put16(uint8_t *p, uint16_t value)
{
    p[0] = (uint8_t)value;
    p[1] = (uint8_t)(value >> 8);
}

static void put32(uint8_t *p, uint32_t value)
{
    p[0] = (uint8_t)value;
    p[1] = (uint8_t)(value >> 8);
    p[2] = (uint8_t)(value >> 16);
    p[3] = (uint8_t)(value >> 24);
}

static int write_all(int fd, const uint8_t *p, size_t length)
{
    while (length) {
        ssize_t n = send(fd, p, length, MSG_NOSIGNAL);
        if (n < 1) return -1;
        p += (size_t)n;
        length -= (size_t)n;
    }
    return 0;
}

static int read_all(int fd, uint8_t *p, size_t length)
{
    while (length) {
        ssize_t n = recv(fd, p, length, 0);
        if (n < 1) return -1;
        p += (size_t)n;
        length -= (size_t)n;
    }
    return 0;
}

static int send_packet(int fd, uint32_t device, uint32_t opcode,
                       const uint8_t *payload, uint32_t length)
{
    uint8_t header[16] = {'O', 'R', 'G', 'B'};
    if (length > SDK_MAX || (length && !payload)) return -1;
    put32(header + 4, device);
    put32(header + 8, opcode);
    put32(header + 12, length);
    if (write_all(fd, header, sizeof(header))) return -1;
    return length ? write_all(fd, payload, length) : 0;
}

static int response(int fd, uint32_t opcode, uint8_t *payload,
                    size_t capacity, uint32_t *length)
{
    uint8_t header[16];
    if (read_all(fd, header, sizeof(header)) != 0 ||
        memcmp(header, "ORGB", 4) ||
        ((uint32_t)header[8] | ((uint32_t)header[9] << 8) |
         ((uint32_t)header[10] << 16) | ((uint32_t)header[11] << 24)) != opcode)
        return -1;
    uint32_t n = (uint32_t)header[12] | ((uint32_t)header[13] << 8) |
                 ((uint32_t)header[14] << 16) | ((uint32_t)header[15] << 24);
    if (n > capacity || n > SDK_MAX) return -1;
    if (read_all(fd, payload, n) != 0) return -1;
    *length = n;
    return 0;
}

static int connect_sdk(void)
{
    int fd = socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return -1;
    struct timeval timeout = {2, 0};
    int enabled = 1;
    (void)setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
    (void)setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
    (void)setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &enabled, sizeof(enabled));
    struct sockaddr_in address = {0};
    address.sin_family = AF_INET;
    address.sin_port = htons(6742);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (connect(fd, (struct sockaddr *)&address, sizeof(address)) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}

static uint32_t get32(const uint8_t *p)
{
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) |
           ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static int role(const Device *device)
{
    if (!strcmp(device->name, "Corsair Vengeance RGB DDR5") &&
        strstr(device->location, "/dev/i2c-8")) {
        if (strstr(device->location, "address 0x19")) return RAM_A;
        if (strstr(device->location, "address 0x1B") ||
            strstr(device->location, "address 0x1b")) return RAM_B;
    }
    if (!strcmp(device->name, "ASUS TUF GeForce RTX 5070 Gaming OC") &&
        strstr(device->location, "/dev/i2c-11") &&
        strstr(device->location, "address 0x67")) return GPU;
    if (!strcmp(device->name, "ASUS ROG STRIX X870-A GAMING WIFI") &&
        strstr(device->location, "/dev/hidraw3")) return ASUS;
    return -1;
}

static int discover(int fd, Device *devices)
{
    uint8_t message[SDK_MAX];
    uint8_t request[4];
    uint32_t length = 0;
    put32(request, SDK_VERSION);
    if (send_packet(fd, 0, SDK_VERSION_CMD, request, 4) ||
        response(fd, SDK_VERSION_CMD, message, sizeof(message), &length) ||
        length != 4) return -1;
    uint32_t server_version = get32(message);
    uint32_t version = server_version < SDK_VERSION ? server_version : SDK_VERSION;
    if (version < 3 || version > 5) return -1;

    if (send_packet(fd, 0, SDK_COUNT, NULL, 0) ||
        response(fd, SDK_COUNT, message, sizeof(message), &length) ||
        length != 4 || get32(message) != NATIVE_COUNT) return -1;

    int seen[NATIVE_COUNT] = {0};
    for (uint32_t id = 0; id < NATIVE_COUNT; ++id) {
        put32(request, version);
        if (send_packet(fd, id, SDK_DATA, request, 4) ||
            response(fd, SDK_DATA, message, sizeof(message), &length))
            return -1;
        Device device = {0};
        if (decode_device(message, length, version, &device)) return -1;
        int r = role(&device);
        if (r < 0 || seen[r] || device.leds != expected_leds[r]) return -1;
        device.id = id;
        devices[r] = device;
        seen[r] = 1;
    }
    for (int i = 0; i < NATIVE_COUNT; ++i)
        if (!seen[i]) return -1;
    return 0;
}

static int parse_hex(const char *text, uint8_t *rgb)
{
    if (strlen(text) != 6) return -1;
    for (int n = 0; n < 3; ++n) {
        char part[3] = {text[n*2], text[n*2+1], 0};
        char *end = NULL;
        unsigned long color = strtoul(part, &end, 16);
        if (!end || *end) return -1;
        rgb[n] = (uint8_t)color;
    }
    return 0;
}

static int parse_index(const char *text, unsigned int limit)
{
    char *end = NULL;
    if (!text[0] || text[0] == '-') return -1;
    unsigned long value = strtoul(text, &end, 10);
    if (!end || *end || value >= limit) return -1;
    return (int)value;
}

static int lock_existing(const char *path)
{
    int fd = open(path, O_RDWR | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0 || flock(fd, LOCK_EX | LOCK_NB) != 0) {
        if (fd >= 0) close(fd);
        return -1;
    }
    return fd;
}

static void release(Context *ctx)
{
    if (ctx->fd >= 0) close(ctx->fd);
    if (ctx->locked_rgb >= 0) close(ctx->locked_rgb);
    if (ctx->locked_standby >= 0) close(ctx->locked_standby);
}

static int acquire(Context *ctx)
{
    char standby[256], marker[256], rgb_lock[512];
    const char *home = getenv("HOME");
    if (!home || !*home) return -1;
    int len = snprintf(standby, sizeof(standby),
                       "/run/user/%ld/tensor-visual-standby.lock", (long)getuid());
    if (len < 0 || (size_t)len >= sizeof(standby)) return -1;
    len = snprintf(marker, sizeof(marker),
                   "/run/user/%ld/tensor-visual-standby.json", (long)getuid());
    if (len < 0 || (size_t)len >= sizeof(marker)) return -1;
    len = snprintf(rgb_lock, sizeof(rgb_lock), "%s/.local/state/tensor-control/rgb.lock", home);
    if (len < 0 || (size_t)len >= sizeof(rgb_lock)) return -1;
    ctx->locked_standby = lock_existing(standby);
    if (ctx->locked_standby < 0) return -1;
    if (access(marker, F_OK) == 0) return -1;
    ctx->locked_rgb = lock_existing(rgb_lock);
    return ctx->locked_rgb < 0 ? -1 : 0;
}

static int apply(int fd, const Device *dev, int index, const uint8_t *color)
{
    uint8_t pixel[4] = {color[0], color[1], color[2], 0};
    if (send_packet(fd, dev->id, SDK_SET_CUSTOM, NULL, 0)) return -1;
    if (index >= 0) {
        uint8_t single[8];
        put32(single, (uint32_t)index);
        memcpy(single + 4, pixel, 4);
        return send_packet(fd, dev->id, SDK_SET_ONE, single, sizeof(single));
    }
    uint8_t frame[6 + 4*13];
    put32(frame, 6u + 4u * dev->leds);
    put16(frame + 4, (uint16_t)dev->leds);
    for (unsigned int i = 0; i < dev->leds; ++i)
        memcpy(frame + 6 + 4*i, pixel, 4);
    return send_packet(fd, dev->id, SDK_SET_LEDS, frame, (uint32_t)(6u + 4u * dev->leds));
}

static void help(void)
{
    puts("Tensor native C manual OpenRGB control (no Corsair hub/OLH changes)");
    puts("  rgb-manual list");
    puts("  rgb-manual set ram-a|ram-b|gpu|board|native-all RRGGBB");
    puts("  rgb-manual led ram-a|ram-b|gpu|board LED_INDEX RRGGBB");
    puts("  rgb-default  # restore saved default RGB profile");
}

int main(int argc, char **argv)
{
    if (argc < 2) { help(); return 2; }
    if (!strcmp(argv[1], "--help")) { help(); return 0; }
    int listing = !strcmp(argv[1], "list");
    int setting = !strcmp(argv[1], "set");
    int one = !strcmp(argv[1], "led");
    if ((!listing && !setting && !one) || (listing && argc != 2) ||
        (setting && argc != 4) || (one && argc != 5)) {
        help();
        return 2;
    }
    int target = -1;
    if (!listing) {
        for (int i = 0; i < NATIVE_COUNT; ++i)
            if (!strcmp(argv[2], role_name[i])) target = i;
        if (target < 0 && !(setting && !strcmp(argv[2], "native-all"))) {
            fputs("Unknown device; try list\n", stderr);
            return 2;
        }
    }
    uint8_t color[3] = {0};
    if (!listing && parse_hex(argv[one ? 4 : 3], color) != 0) {
        fputs("Use six hexadecimal RGB digits, e.g. FF8000\n", stderr);
        return 2;
    }
    Context ctx = {.fd=-1, .locked_standby=-1, .locked_rgb=-1};
    if (!listing && acquire(&ctx) != 0) {
        fputs("BLOCKED: standby/RGB lock busy or standby recovery pending\n", stderr);
        release(&ctx);
        return 2;
    }
    ctx.fd = connect_sdk();
    if (ctx.fd < 0) {
        fputs("OpenRGB SDK 127.0.0.1:6742 unavailable\n", stderr);
        release(&ctx);
        return 2;
    }
    Device devices[NATIVE_COUNT] = {0};
    if (discover(ctx.fd, devices)) {
        fputs("BLOCKED: controller identities, counts, or protocol unexpected\n", stderr);
        release(&ctx);
        return 2;
    }
    if (listing) {
        for (int i = 0; i < NATIVE_COUNT; ++i)
            printf("%-10s %2u LEDs %-12s %s\n", role_name[i],
                   devices[i].leds, devices[i].mode, devices[i].name);
        puts("Corsair LINK fan/AIO LEDs: controlled separately by OpenLinkHub");
        release(&ctx);
        return 0;
    }
    int first = target < 0 ? 0 : target;
    int last = target < 0 ? NATIVE_COUNT : target + 1;
    int led = -1;
    if (one) {
        led = parse_index(argv[3], devices[target].leds);
        if (led < 0) {
            fputs("Invalid LED index\n", stderr);
            release(&ctx);
            return 2;
        }
    }
    struct timespec start = {0}, end = {0};
    (void)clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = first; i < last; ++i) {
        if (apply(ctx.fd, &devices[i], led, color) != 0) {
            fputs("OpenRGB SDK send failed\n", stderr);
            release(&ctx);
            return 2;
        }
    }
    (void)clock_gettime(CLOCK_MONOTONIC, &end);
    double latency_ms = (double)(end.tv_sec - start.tv_sec) * 1000.0 +
                        (double)(end.tv_nsec - start.tv_nsec) / 1.0e6;
    printf("Submitted RGB #%02X%02X%02X to %s via OpenRGB in %.3f ms (transport only)\n",
           color[0], color[1], color[2], target < 0 ? "native-all" : role_name[target],
           latency_ms);
    release(&ctx);
    return 0;
}
