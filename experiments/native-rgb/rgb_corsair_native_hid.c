/* SPDX-License-Identifier: GPL-3.0-or-later
 * Standalone Corsair USB HID RGB wire encoder + Linux hidraw transport.
 *
 * Protocol facts: OpenLinkHub (GPL-3.0) src/devices/lsh/lsh.go,
 * src/devices/cc/cc.go, src/common/common.go and src/rgb/rgb.go.
 *
 * This implementation does not drive cooling or talk to OpenLinkHub.
 * Never open a hub concurrently with its cooling owner.
 */
#define _POSIX_C_SOURCE 200809L
#include "rgb_corsair_native_hid.h"
#include "rgb_corsair_report_descriptor.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static size_t report_bytes(tensor_corsair_model model)
{
    if (model == TENSOR_CORSAIR_LINK) return 513;
    if (model == TENSOR_CORSAIR_COMMANDER) return 65;
    return 0;
}
static size_t rgb_count(tensor_corsair_model model)
{
    if (model == TENSOR_CORSAIR_LINK) return TENSOR_CORSAIR_LINK_LEDS;
    if (model == TENSOR_CORSAIR_COMMANDER) return TENSOR_CORSAIR_COMMANDER_LEDS;
    return 0;
}
static size_t header_offset(tensor_corsair_model model)
{
    return model == TENSOR_CORSAIR_LINK ? 3 : 2;
}
static size_t payload_capacity(tensor_corsair_model model)
{
    return model == TENSOR_CORSAIR_LINK ? 508 : 61;
}
/* Each HID report begins with a report-ID byte 0x00, omitted by usbmon
 * usbhid.data in some captures. The LINK report has extra 0x01 at [2];
 * Commander's transport header is 0x08 at [1]. */
static int make_command(tensor_corsair_model model, const uint8_t *command,
                        size_t cmd_size, const uint8_t *payload,
                        size_t payload_size, tensor_corsair_report *out)
{
    size_t n = report_bytes(model), off = header_offset(model);
    if (!out || !command || !cmd_size || !n ||
        off + cmd_size + payload_size > n ||
        (payload_size && !payload)) return -EINVAL;
    memset(out, 0, sizeof(*out));
    out->length = n;
    if (model == TENSOR_CORSAIR_LINK) out->data[2] = 0x01;
    else out->data[1] = 0x08;
    memcpy(out->data + off, command, cmd_size);
    if (payload_size)
        memcpy(out->data + off + cmd_size, payload, payload_size);
    return 0;
}

int tensor_corsair_encode_rgb(tensor_corsair_model model,
                               const rgb_pixel *pixels, size_t count,
                               tensor_corsair_batch *out)
{
    if (!out || !pixels || count != rgb_count(model) ||
        count == 0) return -EINVAL;
    memset(out, 0, sizeof(*out));
    /* OpenLinkHub: LE16(count*3+2), two reserved bytes, datatype
     * 0x12 0x00, and sorted RGB triples in physical LED order. */
    uint8_t body[6 + TENSOR_CORSAIR_COMMANDER_LEDS * 3] = {0};
    size_t size = 6 + count * 3;
    uint16_t declared = (uint16_t)(count * 3 + 2);
    body[0] = (uint8_t)(declared & 0xff);
    body[1] = (uint8_t)(declared >> 8);
    body[4] = 0x12;
    for (size_t i = 0; i < count; i++) {
        body[6 + i*3] = pixels[i].red;
        body[6 + i*3+1] = pixels[i].green;
        body[6 + i*3+2] = pixels[i].blue;
    }
    const uint8_t first[2] = {0x06, 0x00};
    const uint8_t continuation[2] = {0x07, 0x00};
    size_t offset = 0, capacity = payload_capacity(model);
    while (offset < size) {
        if (out->count >= TENSOR_CORSAIR_REPORTS_MAX) return -EOVERFLOW;
        size_t length = size-offset;
        if (length > capacity) length = capacity;
        const uint8_t *cmd = out->count == 0 ? first : continuation;
        int rc = make_command(model, cmd, 2, body+offset, length,
                              &out->report[out->count]);
        if (rc) return rc;
        ++out->count;
        offset += length;
    }
    return 0;
}
int tensor_corsair_encode_init(tensor_corsair_model model,
                                tensor_corsair_batch *out)
{
    if (!out || !report_bytes(model)) return -EINVAL;
    memset(out, 0, sizeof(*out));
    /* Upstream setSoftwareMode, then setColorEndpoint.
     * DO NOT send until hardware-mode cooling failover is verified. */
    static const uint8_t software[] = {0x01,0x03,0x00,0x02};
    static const uint8_t close_ep[] = {0x05,0x01,0x01};
    static const uint8_t open_ep[]  = {0x0d,0x00};
    static const uint8_t mode_rgb[] = {0x22};
    int rc=make_command(model,software,sizeof(software),NULL,0,
                        &out->report[0]);
    if (rc) return rc;
    rc=make_command(model,close_ep,sizeof(close_ep),mode_rgb,1,
                    &out->report[1]);
    if (rc) return rc;
    rc=make_command(model,open_ep,sizeof(open_ep),mode_rgb,1,
                    &out->report[2]);
    if (rc) return rc;
    out->count=3;
    return 0;
}
static int expected_pid(tensor_corsair_model model)
{
    if (model == TENSOR_CORSAIR_LINK) return 0x0c3f;
    if (model == TENSOR_CORSAIR_COMMANDER) return 0x0c32;
    return -1;
}
static int raw_name_valid(const char *path, const char **name)
{
    static const char prefix[]="/dev/hidraw";
    size_t n=sizeof(prefix)-1;
    if (!path || strncmp(path,prefix,n) || path[n]=='\0')
        return 0;
    for (const char *p=path+n;*p;p++)
        if (*p<'0'||*p>'9') return 0;
    *name=path+n-6; /* "hidraw" before the digits */
    return 1;
}
static int sysfs_id(const char *name, unsigned int *vid,
                    unsigned int *pid)
{
    char path[160];
    if (snprintf(path,sizeof(path),
                 "/sys/class/hidraw/%s/device/uevent",name)
        >= (int)sizeof(path)) return -ENAMETOOLONG;
    FILE *fp=fopen(path,"r");
    if (!fp) return -errno;
    int rc=-ENODEV;
    char line[512];
    while (fgets(line,sizeof(line),fp)) {
        unsigned int bus=0,v=0,p=0;
        if (sscanf(line,"HID_ID=%x:%x:%x",&bus,&v,&p)==3 &&
            bus==3) {
            *vid=v;*pid=p;
            rc=0;
            break;
        }
    }
    fclose(fp);
    return rc;
}
/* The /sys/.../report_descriptor attribute advertises the exact output
 * report length. sysfs 'stat' often shows a synthetic 4096-byte file size:
 * read actual contents instead and parse HID Report Size/Count.
 */
static int sysfs_output_wire_bytes(const char *name, size_t *result)
{
    char path[192];
    if (!name || !result) return -EINVAL;
    if (snprintf(path,sizeof(path),
                 "/sys/class/hidraw/%s/device/report_descriptor",name)
        >= (int)sizeof(path)) return -ENAMETOOLONG;
    FILE *f=fopen(path,"rb");
    if(!f) return -errno;
    uint8_t buf[8192];
    size_t n=fread(buf,1,sizeof(buf),f);
    int fail=ferror(f), eof=feof(f);
    fclose(f);
    if(fail) return -EIO;
    if(!n || (n==sizeof(buf) && !eof)) return -EOVERFLOW;
    return tensor_hid_output_wire_size(buf,n,result);
}

int tensor_corsair_list_devices(void)
{
    DIR *d=opendir("/sys/class/hidraw");
    if (!d) return -errno;
    int total=0;
    struct dirent *entry;
    while ((entry=readdir(d))!=NULL) {
        if (strncmp(entry->d_name,"hidraw",6)) continue;
        unsigned int vid=0,pid=0;
        if (sysfs_id(entry->d_name,&vid,&pid)!=0 ||
            vid!=0x1b1c || (pid!=0x0c3f && pid!=0x0c32)) continue;
        const tensor_corsair_model model = pid==0x0c3f ?
            TENSOR_CORSAIR_LINK : TENSOR_CORSAIR_COMMANDER;
        size_t actual=0;
        int rc=sysfs_output_wire_bytes(entry->d_name,&actual);
        int match=rc==0 && actual==report_bytes(model);
        printf("/dev/%s ID %04x:%04x %s output_report=%zu bytes %s\n",
               entry->d_name,vid,pid,
               pid==0x0c3f?"LINK fan hub":"Commander Core AIO/fan hub",
               actual, match?"RGB-CANDIDATE":"NOT-RGB-REPORT");
        ++total;
    }
    closedir(d);
    return total;
}
int tensor_corsair_open_verified(const char *hidraw_path,
                                  tensor_corsair_model model)
{
    const char *name=NULL;
    if (expected_pid(model)<0 || !raw_name_valid(hidraw_path,&name))
        return -EINVAL;
    unsigned int vid=0,pid=0;
    int rc=sysfs_id(name,&vid,&pid);
    if (rc) return rc;
    if (vid!=0x1b1c || pid!=(unsigned int)expected_pid(model))
        return -ENODEV;
    size_t actual=0;
    rc=sysfs_output_wire_bytes(name,&actual);
    if (rc) return rc;
    if (actual!=report_bytes(model)) return -EPROTO;
    int fd=open(hidraw_path,O_RDWR|O_NOFOLLOW|O_CLOEXEC);
    if (fd<0) return -errno;
    struct stat st;
    if (fstat(fd,&st)!=0 || !S_ISCHR(st.st_mode)) {
        close(fd);
        return -EPERM;
    }
    return fd;
}
int tensor_corsair_transmit(int fd, const tensor_corsair_batch *batch,
                             tensor_corsair_model model, int timeout_ms)
{
    if (fd<0 || !batch || !batch->count ||
        batch->count>TENSOR_CORSAIR_REPORTS_MAX ||
        !report_bytes(model) || timeout_ms<1 || timeout_ms>2000)
        return -EINVAL;
    struct stat st;
    if (fstat(fd,&st)!=0 || !S_ISCHR(st.st_mode)) return -EPERM;
    /* Never issue reports on an arbitrary fd. Require matching physical
     * device identity AND matching HID report width at every send. */
    DIR *d=opendir("/sys/class/hidraw");
    if(!d) return -errno;
    int matched=0;
    struct dirent *entry;
    while((entry=readdir(d))!=NULL) {
        if(strncmp(entry->d_name,"hidraw",6)) continue;
        char devpath[96];
        if(snprintf(devpath,sizeof(devpath),"/dev/%s",entry->d_name)
            >=(int)sizeof(devpath)) continue;
        struct stat candidate;
        if(stat(devpath,&candidate)!=0 ||
           !S_ISCHR(candidate.st_mode) ||
           st.st_rdev!=candidate.st_rdev) continue;
        unsigned int vid=0,pid=0;
        size_t actual=0;
        if(sysfs_id(entry->d_name,&vid,&pid)==0 &&
           sysfs_output_wire_bytes(entry->d_name,&actual)==0 &&
           vid==0x1b1c && pid==(unsigned int)expected_pid(model) &&
           actual==report_bytes(model)) matched=1;
        break;
    }
    closedir(d);
    if(!matched) return -EPERM;
    for (size_t i=0;i<batch->count;i++) {
        const tensor_corsair_report *r=&batch->report[i];
        if (r->length!=report_bytes(model) || r->data[0]!=0)
            return -EINVAL;
        ssize_t n=write(fd,r->data,r->length);
        if (n<0) return -errno;
        if ((size_t)n!=r->length) return -EIO;
        struct pollfd pfd={.fd=fd,.events=POLLIN};
        int ready=poll(&pfd,1,timeout_ms);
        if (ready==0) return -ETIMEDOUT;
        if (ready<0) return -errno;
        if (!(pfd.revents&POLLIN)) return -EIO;
        uint8_t reply[TENSOR_CORSAIR_REPORT_MAX];
        n=read(fd,reply,sizeof(reply));
        if (n<0) return -errno;
        if (!n) return -EIO;
    }
    return 0;
}
/* Native hardware sink callback; a configured 146-LED scheduler calls
 * this only after the higher-level cooling supervisor grants exclusivity. */
int tensor_corsair_rgb_sink(void *context, const rgb_pixel *pixels,
                             size_t count, uint64_t elapsed_ns)
{
    (void)elapsed_ns;
    tensor_corsair_live_sink *sink=context;
    if (!sink) return -EINVAL;
    tensor_corsair_batch batch;
    int rc=tensor_corsair_encode_rgb(sink->model,pixels,count,&batch);
    if (rc) return rc;
    return tensor_corsair_transmit(sink->fd,&batch,
                                    sink->model,sink->timeout_ms);
}
void tensor_corsair_close(int fd)
{
    if(fd>=0) (void)close(fd);
}
