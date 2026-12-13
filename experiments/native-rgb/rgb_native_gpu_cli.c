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
static int gpu_sink(void *ctx, const rgb_pixel *pixels, size_t count,
                    uint64_t elapsed_ns)
{
    (void)elapsed_ns;
    if (count != 4) return -1;
    return tensor_gpu_frame(ctx,pixels);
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
    rgb_scene scene={
        .effect=RGB_MORPH,
        .primary={255,0,120},.secondary={0,130,255},
        .brightness=0.60,.cycles_per_second=0.18,
        .spatial_cycles=0
    };
    tensor_rgb_scheduler scheduler;
    tensor_rgb_scene_ctx source={.layout=&scheduler.layout,.scene=&scene};
    if (tensor_rgb_scheduler_init(&scheduler,tensor_rgb_scene_provider,&source) ||
        tensor_rgb_scheduler_add_sink(&scheduler,"asus-tuf-5070",20,4,20,
                                      gpu_sink,&gpu)) {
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
    return !rc && !running && !restored ? 0 : 1;
}
