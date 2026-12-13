/* SPDX-License-Identifier: GPL-3.0-or-later
 * Tensor 146-LED unified scene / transport demonstrator.
 * All frame packet output currently goes ONLY to explicitly injected test
 * sockets. There is deliberately NO executable live LED-write mode.
 * OpenLinkHub stays the exclusive USB/cooling owner.
 */
#define _POSIX_C_SOURCE 200809L
#define main rgb_manual_embedded_main
#include "rgb_manual.c"
#undef main
#include "rgb_engine.h"
#include <inttypes.h>
#include <time.h>

enum { NATIVE_LEDS = 37, LINK_LEDS = 32, COMMANDER_LEDS = 77,
       TOTAL_LEDS = NATIVE_LEDS + LINK_LEDS + COMMANDER_LEDS };
enum { NATIVE_ZONES = 4, LINK_ZONES = 4, COMMANDER_ZONES = 7,
       TOTAL_ZONES = NATIVE_ZONES + LINK_ZONES + COMMANDER_ZONES };

static const unsigned int hub_leds[2] = {LINK_LEDS, COMMANDER_LEDS};
static const char *hub_names[2] = {
    "iCUE LINK System Hub", "iCUE COMMANDER Core"
};

/* Verified from read-only port 6743 zone enumeration on Tensor. */
static const unsigned int zone_counts[TOTAL_ZONES] = {
    10, 10, 4, 13, 8, 8, 8, 8, 29, 8, 8, 8, 8, 8, 8
};
static const char *zone_names[TOTAL_ZONES] = {
    "ram-a", "ram-b", "rtx-5070", "asus-board",
    "link-rx-1", "link-rx-2", "link-rx-3", "link-rx-4",
    "commander-aio", "commander-fan-1", "commander-fan-2",
    "commander-fan-3", "commander-fan-4",
    "commander-fan-5", "commander-fan-6"
};

static int unified_layout(rgb_layout *layout)
{
    if (!layout) return -1;
    memset(layout, 0, sizeof(*layout));
    size_t offset = 0;
    for (size_t i = 0; i < TOTAL_ZONES; i++) {
        layout->zones[i] = (rgb_zone){zone_names[i], offset, zone_counts[i]};
        offset += zone_counts[i];
    }
    layout->zone_count = TOTAL_ZONES;
    layout->led_count = offset;
    return offset == TOTAL_LEDS ? 0 : -1;
}

static int payload_frame(int fd, uint32_t id,
                         const rgb_pixel *pixels, unsigned int count)
{
    if (fd < 0 || !pixels || count == 0 || count > COMMANDER_LEDS)
        return -1;
    uint8_t payload[6 + COMMANDER_LEDS * 4] = {0};
    put32(payload, 6u + count * 4u);
    put16(payload + 4, (uint16_t)count);
    for (unsigned int j = 0; j < count; j++) {
        payload[6 + j * 4] = pixels[j].red;
        payload[7 + j * 4] = pixels[j].green;
        payload[8 + j * 4] = pixels[j].blue;
    }
    return send_packet(fd, id, SDK_SET_LEDS,
                       payload, 6u + count * 4u);
}

/* Shared gradient rendered at one timestamp, split into separate SDK
 * packet streams. fd[0] belongs to OpenRGB and fd[1] to OpenLinkHub,
 * but ONLY mock socketpairs are passed in this version. */
int send_unified_frame(const int fd[2],
                              const Device native[4], const Device hubs[2],
                              const rgb_pixel pixels[TOTAL_LEDS])
{
    if (!fd || !native || !hubs || !pixels || fd[0] < 0 || fd[1] < 0)
        return -1;
    /* Validate ALL controllers before emitting even the first frame.
     * Never partially update native devices with mismatched hub topology. */
    for (int i = 0; i < NATIVE_COUNT; i++)
        if (native[i].leds != expected_leds[i]) return -1;
    for (int i = 0; i < 2; i++)
        if (strcmp(hubs[i].name, hub_names[i]) ||
            hubs[i].leds != hub_leds[i]) return -1;
    size_t offset = 0;
    for (int i = 0; i < NATIVE_COUNT; i++) {
        if (native[i].leds != expected_leds[i] ||
            payload_frame(fd[0], native[i].id, pixels + offset,
                          native[i].leds)) return -1;
        offset += native[i].leds;
    }
    for (int i = 0; i < 2; i++) {
        if (strcmp(hubs[i].name, hub_names[i]) ||
            hubs[i].leds != hub_leds[i] ||
            payload_frame(fd[1], hubs[i].id, pixels + offset,
                          hubs[i].leds)) return -1;
        offset += hubs[i].leds;
    }
    return offset == TOTAL_LEDS ? 0 : -1;
}

int connect_port(uint16_t port)
{
    if (port != 6743) return -1; /* ONLY known read-only target probe */
    int fd = socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return -1;
    struct timeval timeout = {2, 0};
    (void)setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
    (void)setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
    struct sockaddr_in address = {0};
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (connect(fd, (struct sockaddr *)&address, sizeof(address)) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}

int inventory_hubs(int fd, Device hubs[2])
{
    uint8_t buffer[SDK_MAX] = {0}, request[4] = {0};
    uint32_t n = 0, version = 0, count = 0;
    int seen[2] = {0};
    put32(request, 4);
    if (send_packet(fd, 0, SDK_VERSION_CMD, request, 4) ||
        response(fd, SDK_VERSION_CMD, buffer, sizeof(buffer), &n) ||
        n != 4 || (version = get32(buffer)) != 4)
        return -1;
    if (send_packet(fd, 0, SDK_COUNT, NULL, 0) ||
        response(fd, SDK_COUNT, buffer, sizeof(buffer), &n) ||
        n != 4 || (count = get32(buffer)) != 2)
        return -1;
    for (uint32_t id = 0; id < count; id++) {
        put32(request, version);
        if (send_packet(fd, id, SDK_DATA, request, 4) ||
            response(fd, SDK_DATA, buffer, sizeof(buffer), &n))
            return -1;
        Device d = {0};
        if (decode_device(buffer, n, version, &d)) return -1;
        int role = -1;
        for (int i = 0; i < 2; i++)
            if (!strcmp(d.name, hub_names[i])) role = i;
        if (role < 0 || seen[role] || d.leds != hub_leds[role]) return -1;
        d.id = id;
        hubs[role] = d;
        seen[role] = 1;
    }
    return seen[0] && seen[1] ? 0 : -1;
}

static int dry_run(unsigned int fps, unsigned int seconds, rgb_effect effect)
{
    rgb_layout layout;
    if (!fps || fps > 120 || !seconds || seconds > 30 ||
        unified_layout(&layout)) return -1;
    rgb_scene scene = {
        .effect = effect,
        .primary = {255, 0, 135}, .secondary = {0, 130, 255},
        .brightness = 0.65, .cycles_per_second = 0.12,
        .spatial_cycles = 0.7
    };
    rgb_pixel pixels[TOTAL_LEDS] = {{0}};
    uint64_t checksum = 0;
    for (uint64_t frame = 0; frame < (uint64_t)fps * seconds; frame++) {
        uint64_t time_ns = frame * UINT64_C(1000000000) / fps;
        if (rgb_render(&layout, &scene, time_ns, pixels, TOTAL_LEDS))
            return -1;
        checksum ^= rgb_checksum(pixels, TOTAL_LEDS);
    }
    printf("OFFLINE: %u frames, %u LEDs, %u zones, target %u FPS, checksum=%" PRIu64 "\n",
           fps * seconds, TOTAL_LEDS, TOTAL_ZONES, fps, checksum);
    printf("Routing: OpenRGB 37, LINK 32, Commander 77; NO hardware packets sent\n");
    return 0;
}


#ifndef RGB_UNIFIED_TEST
#include <signal.h>

static volatile sig_atomic_t rgb_unified_stop = 0;
static void rgb_unified_signal(int ignored)
{
    (void)ignored;
    rgb_unified_stop = 1;
}

/* The runner arms the separate REST watchdog BEFORE this capability
 * file is written. This program never modifies the OLH service/profile. */
static int check_armed(const char *path)
{
    struct stat info;
    if (!path || stat(path, &info) || !S_ISREG(info.st_mode) ||
        info.st_uid != getuid() || (info.st_mode & 0777) != 0600)
        return -1;
    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return -1;
    char data[32] = {0};
    ssize_t n = read(fd, data, sizeof(data));
    close(fd);
    return n == 18 && memcmp(data, "RGB146-WATCHDOG-OK", 18) == 0 ? 0 : -1;
}

static int live_gradient(const char *armed)
{
    if (check_armed(armed)) {
        fputs("BLOCKED: independent RGB watchdog not armed\n", stderr);
        return 2;
    }
    Context ctx = {.fd=-1, .locked_standby=-1, .locked_rgb=-1};
    int olh = -1, result = 1;
    Device native[NATIVE_COUNT] = {{0}}, hubs[2] = {{0}};
    if (acquire(&ctx) != 0 || (ctx.fd = connect_sdk()) < 0 ||
        discover(ctx.fd, native) != 0 ||
        (olh = connect_port(6743)) < 0 ||
        inventory_hubs(olh, hubs) != 0) {
        fputs("BLOCKED: locks, OpenRGB or verified 32/77-LED hubs missing\n",
              stderr);
        goto cleanup;
    }
    rgb_layout layout;
    if (unified_layout(&layout)) goto cleanup;
    rgb_scene scene = {
        .effect = RGB_MORPH, .primary = {255, 0, 120},
        .secondary = {0, 100, 255}, .brightness = 0.65,
        .cycles_per_second = 0.12, .spatial_cycles = 0.0
    };
    rgb_pixel pixels[TOTAL_LEDS] = {{0}};
    struct sigaction action = {.sa_handler = rgb_unified_signal};
    sigemptyset(&action.sa_mask);
    (void)sigaction(SIGINT, &action, NULL);
    (void)sigaction(SIGTERM, &action, NULL);
    /* Native OpenRGB modes require explicit Custom selection; the OLH
     * bridge is already exposed as Direct and does not need mode writes. */
    for (int i = 0; i < NATIVE_COUNT; ++i)
        if (send_packet(ctx.fd, native[i].id, SDK_SET_CUSTOM, NULL, 0))
            goto cleanup;
    const int sockets[2] = {ctx.fd, olh};
    struct timespec zero;
    if (clock_gettime(CLOCK_MONOTONIC, &zero) != 0) goto cleanup;
    const uint64_t start = (uint64_t)zero.tv_sec * UINT64_C(1000000000) +
                           (uint64_t)zero.tv_nsec;
    unsigned int frames = 0, dropped = 0;
    for (unsigned int i = 0; i < 100 && !rgb_unified_stop; ++i) {
        uint64_t due = start + (uint64_t)i * UINT64_C(50000000);
        struct timespec request = {
            .tv_sec = (time_t)(due / UINT64_C(1000000000)),
            .tv_nsec = (long)(due % UINT64_C(1000000000))
        };
        int rc;
        do {
            rc = clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &request, NULL);
        } while (rc == EINTR && !rgb_unified_stop);
        if (rgb_unified_stop || rc) break;
        struct timespec now;
        if (clock_gettime(CLOCK_MONOTONIC, &now)) break;
        uint64_t elapsed = ((uint64_t)now.tv_sec * UINT64_C(1000000000) +
                            (uint64_t)now.tv_nsec) - start;
        if (elapsed > (uint64_t)(i + 1) * UINT64_C(50000000)) {
            ++dropped;
            continue;
        }
        if (rgb_render(&layout, &scene, elapsed, pixels, TOTAL_LEDS) ||
            send_unified_frame(sockets, native, hubs, pixels)) {
            fputs("FAILED: real RGB frame submission\n", stderr);
            goto cleanup;
        }
        ++frames;
    }
    printf("LIVE 146 LEDs: %u gradient frames sent to six controllers; "
           "late skipped=%u; target=20 FPS\n", frames, dropped);
    puts("Physical LED refresh rate not inferred from socket sends.");
    result = rgb_unified_stop ? 130 : (frames ? 0 : 1);
cleanup:
    if (olh >= 0) close(olh);
    release(&ctx);
    return result;
}
#endif

#ifndef RGB_UNIFIED_TEST
int main(int argc, char **argv)
{
    if (argc == 3 && !strcmp(argv[1], "--live-gradient")) {
        return live_gradient(argv[2]);
    }
    if (argc == 2 && !strcmp(argv[1], "--inventory")) {
        int fd = connect_port(6743);
        if (fd < 0) {
            fputs("BLOCKED: OpenLinkHub target port 6743 unavailable\n", stderr);
            return 2;
        }
        Device hubs[2] = {{0}};
        int result = inventory_hubs(fd, hubs);
        close(fd);
        if (result) {
            fputs("BLOCKED: SDK topology or protocol differs; no LED writes made\n",
                  stderr);
            return 2;
        }
        for (int i = 0; i < 2; i++)
            printf("READ-ONLY: %s: %u LEDs (SDK controller %u)\n",
                   hubs[i].name, hubs[i].leds, hubs[i].id);
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--help")) {
        puts("rgb-unified --inventory   # read-only check of OpenLinkHub SDK :6743");
        puts("rgb-unified --dry-run     # 146 LED virtual morph; no service changes");
        puts("rgb-unified --live-gradient WATCHDOG_CAPABILITY (via rgb_live_trial.py only)");
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--dry-run"))
        return dry_run(30, 5, RGB_MORPH) == 0 ? 0 : 2;
    fputs("BLOCKED: use --inventory, --dry-run or supervised --live-gradient\n", stderr);
    return 2;
}
#endif
