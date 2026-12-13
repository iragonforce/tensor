/* SPDX-License-Identifier: GPL-3.0-or-later
 * Standalone Tensor native RGB RAM pilot, two Corsair Vengeance DDR5 sticks.
 * This sends SMBus block writes directly to /dev/i2c-8 (0x19, 0x1B).
 * It NEVER uses OpenRGB SDK or OpenLinkHub and never touches SPD.
 */
#define _POSIX_C_SOURCE 200809L
#include "rgb_native_scheduler.h"
#include "rgb_ddr5_transport.h"

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>

#define RGB_RAM_NODE "/dev/i2c-8"

static volatile int stopped = 0;
static void stop_on_signal(int sig)
{
    (void)sig;
    stopped = 1;
}

typedef struct {
    unsigned int address;
    int fd;
    uint64_t submissions;
} ram_sink;

static int ram_submit(void *ctx, const rgb_pixel *pixels, size_t count,
                      uint64_t elapsed_ns)
{
    (void)elapsed_ns;
    ram_sink *r = ctx;
    if (!r || count != TENSOR_DDR5_LED_COUNT)
        return -EINVAL;
    const tensor_smbus_sink sink = {tensor_ddr5_linux_sink, &r->fd};
    int rc = tensor_ddr5_submit(&sink, TENSOR_DDR5_SMBUS_BUS,
                                r->address, pixels, count);
    if (!rc) ++r->submissions;
    return rc;
}

static int open_bus(void)
{
    int fd = open(RGB_RAM_NODE, O_RDWR | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0) return -errno;
    struct stat st;
    if (fstat(fd,&st) || !S_ISCHR(st.st_mode) ||
        major(st.st_rdev) != 89 || minor(st.st_rdev) != 8) {
        close(fd);
        return -EPERM;
    }
    return fd;
}
int main(int argc, char **argv)
{
    if (argc != 2 || strcmp(argv[1], "--live-5s")) {
        puts("rgb-native-ram --live-5s  # real RAM colour animation");
        puts("Run only from try-native-ram.sh after OpenRGB relinquishes bus.");
        return 2;
    }
    if (geteuid() == 0) {
        fputs("BLOCKED: never run the RGB pilot as root\n",stderr);
        return 2;
    }
    const char *exclusive = getenv("TENSOR_RAM_RGB_EXCLUSIVE");
    if (!exclusive || strcmp(exclusive, "YES")) {
        fputs("BLOCKED: exclusive RGB bus handoff not acknowledged\n",stderr);
        return 2;
    }
    int fd=open_bus();
    if (fd < 0) {
        fprintf(stderr,"BLOCKED: /dev/i2c-8 unavailable (%s)\n",strerror(-fd));
        return 2;
    }

    rgb_scene scene = {
        .effect=RGB_MORPH,
        .primary={255,255,0},.secondary={0,255,0},
        .brightness=0.65, .cycles_per_second=0.18,
        .spatial_cycles=0
    };
    tensor_rgb_scheduler sched;
    tensor_rgb_scene_ctx source={.layout=&sched.layout,.scene=&scene};
    ram_sink ram_a={.address=0x19,.fd=fd};
    ram_sink ram_b={.address=0x1b,.fd=fd};
    int rc=2;
    if (tensor_rgb_scheduler_init(&sched,tensor_rgb_scene_provider,&source) ||
        tensor_rgb_scheduler_add_sink(&sched,"ram-a",0,10,20,
                                      ram_submit,&ram_a) ||
        tensor_rgb_scheduler_add_sink(&sched,"ram-b",10,10,20,
                                      ram_submit,&ram_b)) {
        fputs("BLOCKED: invalid native RAM scheduler layout\n",stderr);
        goto done;
    }
    sched.fps=20;
    sched.duration_seconds=5;
    sched.stop=&stopped;
    struct sigaction action={.sa_handler=stop_on_signal};
    sigemptyset(&action.sa_mask);
    (void)sigaction(SIGINT,&action,NULL);
    (void)sigaction(SIGTERM,&action,NULL);
    puts("DIRECT RAM RGB: sending yellow-to-green frames via kernel SMBus; "
         "no SDK and no OpenLinkHub RGB bridge.");
    fflush(stdout);
    rc=tensor_rgb_scheduler_run(&sched);
    printf("RAM RGB: frames=%llu dropped=%llu "
           "RAM-A-0x19=%llu RAM-B-0x1B=%llu "
           "rate_skipped=%llu/%llu result=%d\n",
           (unsigned long long)sched.frames_rendered,
           (unsigned long long)sched.global_frames_dropped,
           (unsigned long long)ram_a.submissions,
           (unsigned long long)ram_b.submissions,
           (unsigned long long)sched.output[0].rate_skipped,
           (unsigned long long)sched.output[1].rate_skipped,rc);
    if (!ram_a.submissions || !ram_b.submissions)
        rc=1;
done:
    close(fd);
    if (rc) {
        fputs("RAM RGB submit failed: service wrapper will restore "
              "OpenRGB baseline\n",stderr);
        return 1;
    }
    return 0;
}
