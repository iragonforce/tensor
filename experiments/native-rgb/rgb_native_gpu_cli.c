/* SPDX-License-Identifier: GPL-3.0-or-later
 * CLI for first independent native Tensor RGB output.
 * No OpenRGB SDK/socket commands, no OpenLinkHub integration.
 * --run writes directly to the ASUS RTX 5070 ENE controller via /dev/i2c-11.
 * OpenRGB MUST be stopped by an external owner before running.
 */
#define _POSIX_C_SOURCE 200809L
#include "rgb_native_gpu.h"
#include "rgb_native_scheduler.h"
#include <errno.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

static volatile int stopped = 0;
static void stop_requested(int signal_number)
{
    (void)signal_number;
    stopped = 1;
}

static int rgb_server_running(void)
{
    int fd = socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return 1; /* fail closed */
    struct timeval tv = {.tv_sec=0,.tv_usec=250000};
    if (setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&tv,sizeof(tv))) {
        close(fd);return 1;
    }
    struct sockaddr_in a = {0};
    a.sin_family=AF_INET;
    a.sin_port=htons(6742);
    a.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
    int alive = connect(fd,(const struct sockaddr *)&a,sizeof(a))==0;
    close(fd);
    return alive;
}
typedef struct {
    tensor_gpu *device;
    rgb_pixel last_first_led;
    int has_last;
} gpu_sink_context;

static int gpu_sink(void *ctx, const rgb_pixel *pixels, size_t count,
                    uint64_t elapsed_ns)
{
    (void)elapsed_ns;
    gpu_sink_context *sink = ctx;
    if (!sink || count != 4) return -1;
    int rc = tensor_gpu_frame(sink->device, pixels);
    if (!rc) {
        sink->last_first_led = pixels[0];
        sink->has_last = 1;
    }
    return rc;
}
static void help(void)
{
    puts("rgb-native-gpu --identify   # direct ENE SMBus identity read");
    puts("rgb-native-gpu --run        # five-second hardware gradient");
    puts("Both require exclusive ownership: stop OpenRGB first.");
    puts("Run requires TENSOR_GPU_RGB_EXCLUSIVE=YES, no root.");
    puts("No SDK, TCP colour packets, OpenLinkHub, or screen/video source.");
}
int main(int argc, char **argv)
{
    if (argc != 2 ||
        (strcmp(argv[1],"--identify") && strcmp(argv[1],"--run"))) {
        help();
        return 2;
    }
    if (geteuid()==0) {
        fputs("BLOCKED: run as normal user; never sudo\n",stderr);
        return 2;
    }
    /* A socket alone is not conclusive exclusivity; require an explicit
     * external supervisor's ownership handoff as well for live writes. */
    if (rgb_server_running()) {
        fputs("BLOCKED: OpenRGB SDK port 6742 is active; same GPU bus owner\n",stderr);
        return 2;
    }
    const int live = !strcmp(argv[1],"--run");
    if (live) {
        const char *owner = getenv("TENSOR_GPU_RGB_EXCLUSIVE");
        if (!owner || strcmp(owner,"YES")) {
            fputs("BLOCKED: explicit exclusive bus lease not acknowledged\n",stderr);
            return 2;
        }
    }
    tensor_gpu gpu={.fd=-1};
    int rc=tensor_gpu_open(&gpu);
    if (rc) {
        fprintf(stderr,"GPU bus unavailable: %s (%d)\n",strerror(-rc),rc);
        return 2;
    }
    rc=tensor_gpu_identify(&gpu);
    if (rc) {
        fprintf(stderr,
                "BLOCKED: unsupported GPU ENE response: firmware=%s leds=%u error=%d\n",
                gpu.version[0] ? gpu.version : "(unreadable)",gpu.leds,rc);
        tensor_gpu_close(&gpu);
        return 2;
    }
    printf("Native GPU: bus=11 addr=0x67 firmware=%s LEDs=%u\n",
           gpu.version,gpu.leds);
    if (!live) {
        puts("READ ONLY: ENE identity verified; no LED writes");
        tensor_gpu_close(&gpu);
        return 0;
    }
    unsigned char original_direct = 0;
    rgb_pixel original_color = {0};
    rc = tensor_gpu_read_status(&gpu,&original_direct,&original_color);
    if (rc) {
        fprintf(stderr,"BLOCKED: ENE RGB register readback failed (%d)\n",rc);
        tensor_gpu_close(&gpu);
        return 2;
    }
    printf("ENE BEFORE: direct=%u first_led=%02X%02X%02X\n",
           original_direct,original_color.red,original_color.green,
           original_color.blue);
    rgb_scene scene={
        .effect=RGB_MORPH,
        .primary={255,255,0},.secondary={0,255,0},
        .brightness=0.60,.cycles_per_second=0.18,
        .spatial_cycles=0
    };
    tensor_rgb_scheduler scheduler;
    tensor_rgb_scene_ctx source={.layout=&scheduler.layout,.scene=&scene};
    gpu_sink_context sink = {.device=&gpu,.has_last=0};
    if (tensor_rgb_scheduler_init(&scheduler,tensor_rgb_scene_provider,&source) ||
        tensor_rgb_scheduler_add_sink(&scheduler,"asus-tuf-5070",20,4,20,
                                      gpu_sink,&sink)) {
        fputs("GPU scheduler configuration refused\n",stderr);
        tensor_gpu_close(&gpu);
        return 2;
    }
    scheduler.fps=20;
    scheduler.duration_seconds=5;
    scheduler.stop=&stopped;
    struct sigaction action={.sa_handler=stop_requested};
    sigemptyset(&action.sa_mask);
    (void)sigaction(SIGINT,&action,NULL);
    (void)sigaction(SIGTERM,&action,NULL);
    rc=tensor_gpu_begin(&gpu);
    int running=-1;
    if (!rc) running=tensor_rgb_scheduler_run(&scheduler);
    unsigned char observed_direct = 0;
    rgb_pixel observed_color = {0};
    int readback = rc ? rc :
        tensor_gpu_read_status(&gpu,&observed_direct,&observed_color);
    int matches = readback == 0 && sink.has_last &&
                  observed_direct == 1 &&
                  observed_color.red == sink.last_first_led.red &&
                  observed_color.green == sink.last_first_led.green &&
                  observed_color.blue == sink.last_first_led.blue;
    if (!readback && sink.has_last) {
        printf("ENE AFTER: direct=%u expected_first=%02X%02X%02X actual_first=%02X%02X%02X match=%s\n",
               observed_direct,sink.last_first_led.red,
               sink.last_first_led.green,sink.last_first_led.blue,
               observed_color.red,observed_color.green,observed_color.blue,
               matches?"YES":"NO");
    } else {
        printf("ENE READBACK ERROR: %d; submitted=%d\n",
               readback,sink.has_last);
    }
    int restored=tensor_gpu_end(&gpu);
    printf("DIRECT ENE GPU: frames=%llu dropped=%llu output=%llu"
           " restore=%s\n",
           (unsigned long long)scheduler.frames_rendered,
           (unsigned long long)scheduler.global_frames_dropped,
           (unsigned long long)scheduler.output[0].sent,
           restored?"FAILED":"OK");
    if (rc) fprintf(stderr,"Direct mode request failed: %d\n",rc);
    if (restored) fprintf(stderr,"GPU DIRECT MODE RESTORATION ERROR: %d\n",restored);
    tensor_gpu_close(&gpu);
    if (!matches)
        fputs("WARNING: physical ENE registers did not confirm the requested RGB colour\n",
              stderr);
    return !rc && !running && !restored && matches ? 0 : 1;
}
