/* SPDX-License-Identifier: GPL-3.0-or-later
 * Tensor native ENE GPU backend (ASUS TUF RTX 5070, SMBus 11 / 0x67).
 * No OpenRGB SDK/daemon, no REST, no OpenLinkHub, no network.
 * Uses only Linux i2c-dev. Do not run while OpenRGB owns the bus.
 * Protocol source: OpenRGB ENESMBusInterface_i2c_smbus.cpp and
 * ENESMBusController.cpp (facts independently reimplemented).
 */
#define _POSIX_C_SOURCE 200809L
#include "rgb_native_gpu.h"
#include <errno.h>
#include <fcntl.h>
#include <linux/i2c-dev.h>
#include <linux/i2c.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>

#define BUS_PATH "/dev/i2c-11"
#define BUS_ID 11u
#define ENE_ADDR 0x67u
#define ENE_NAME 0x1000u
#define ENE_CONFIG 0x1c03u
#define ENE_DIRECT 0x8020u
#define ENE_APPLY 0x80a0u
#define ENE_DIRECT_COLORS 0x8100u

static int transfer(int fd, char direction, uint8_t command, int type,
                    union i2c_smbus_data *payload)
{
    struct i2c_smbus_ioctl_data req = {
        .read_write = direction == 'r' ? I2C_SMBUS_READ : I2C_SMBUS_WRITE,
        .command = command, .size = type, .data = payload
    };
    if (ioctl(fd, I2C_SMBUS, &req)) return -errno;
    return 0;
}
static int pointer_reg(int fd, uint16_t reg)
{
    union i2c_smbus_data d = {0};
    d.word = (uint16_t)((reg << 8) | (reg >> 8));
    return transfer(fd, 'w', 0x00u, I2C_SMBUS_WORD_DATA, &d);
}
static int reg_read(int fd, uint16_t reg, uint8_t *out)
{
    union i2c_smbus_data d = {0};
    int rc = pointer_reg(fd, reg);
    if (rc) return rc;
    rc = transfer(fd, 'r', 0x81u, I2C_SMBUS_BYTE_DATA, &d);
    if (!rc && out) *out = (uint8_t)d.byte;
    return rc;
}
static int reg_write(int fd, uint16_t reg, uint8_t val)
{
    int rc = pointer_reg(fd, reg);
    if (rc) return rc;
    union i2c_smbus_data d = {0};
    d.byte = val;
    return transfer(fd, 'w', 0x01u, I2C_SMBUS_BYTE_DATA, &d);
}
static int reg_write3(int fd, uint16_t reg, rgb_pixel p)
{
    int rc = pointer_reg(fd, reg);
    if (rc) return rc;
    union i2c_smbus_data d = {0};
    d.block[0] = 3;
    d.block[1] = p.red;
    d.block[2] = p.blue;
    d.block[3] = p.green;
    return transfer(fd, 'w', 0x03u, I2C_SMBUS_BLOCK_DATA, &d);
}
static int version_allowed(const char *name)
{
    static const char * const v[] = {
        "AUMA0-E6K5-0107", "AUMA0-E6K5-1107",
        "AUMA0-E6K5-1110", "AUMA0-E6K5-1111",
        "AUMA0-E6K5-1113"
    };
    for (size_t i = 0; i < sizeof(v)/sizeof(v[0]); ++i)
        if (!strcmp(name, v[i])) return 1;
    return 0;
}
int tensor_gpu_open(tensor_gpu *dev)
{
    if (!dev) return -EINVAL;
    memset(dev, 0, sizeof(*dev));
    dev->fd = -1;
    int fd = open(BUS_PATH, O_RDWR | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0) return -errno;
    struct stat st;
    if (fstat(fd, &st) || !S_ISCHR(st.st_mode) ||
        major(st.st_rdev) != 89 || minor(st.st_rdev) != BUS_ID) {
        close(fd); return -EPERM;
    }
    unsigned long funcs = 0;
    if (ioctl(fd, I2C_FUNCS, &funcs)) {
        int rc = -errno; close(fd); return rc;
    }
    if (!(funcs & I2C_FUNC_SMBUS_WRITE_WORD_DATA) ||
        !(funcs & I2C_FUNC_SMBUS_READ_BYTE_DATA) ||
        !(funcs & I2C_FUNC_SMBUS_WRITE_BYTE_DATA) ||
        !(funcs & I2C_FUNC_SMBUS_WRITE_BLOCK_DATA)) {
        close(fd); return -EOPNOTSUPP;
    }
    if (ioctl(fd, I2C_SLAVE, (unsigned long)ENE_ADDR)) {
        int rc = -errno; close(fd); return rc;
    }
    dev->fd = fd;
    return 0;
}
int tensor_gpu_identify(tensor_gpu *dev)
{
    if (!dev || dev->fd < 0) return -EINVAL;
    memset(dev->version, 0, sizeof(dev->version));
    for (unsigned int i = 0; i < 15; ++i) {
        uint8_t c;
        int rc = reg_read(dev->fd, (uint16_t)(ENE_NAME+i), &c);
        if (rc) return rc;
        if (c == 0) break;
        if (c < 0x20 || c > 0x7e) return -ENODEV;
        dev->version[i] = (char)c;
    }
    int rc = reg_read(dev->fd, ENE_CONFIG, &dev->leds);
    if (rc) return rc;
    if (dev->leds != 4 || !version_allowed(dev->version))
        return -ENODEV;
    return 0;
}
int tensor_gpu_begin(tensor_gpu *dev)
{
    if (!dev || dev->fd < 0 || dev->leds != 4 ||
        !version_allowed(dev->version)) return -EPERM;
    /* Previous mode and direct flag are read, never written to flash. */
    int rc = reg_read(dev->fd, ENE_DIRECT, &dev->previous_direct);
    if (rc) return rc;
    if (dev->previous_direct == 1) {
        for (unsigned i = 0; i < 4; ++i) {
            uint8_t r,b,g;
            if ((rc=reg_read(dev->fd, (uint16_t)(ENE_DIRECT_COLORS+3*i), &r)) ||
                (rc=reg_read(dev->fd, (uint16_t)(ENE_DIRECT_COLORS+3*i+1), &b)) ||
                (rc=reg_read(dev->fd, (uint16_t)(ENE_DIRECT_COLORS+3*i+2), &g)))
                return rc;
            dev->old_colors[i]=(rgb_pixel){r,g,b};
        }
    }
    /* Mark active first: even interrupted mode changes should be reverted. */
    dev->active = 1;
    rc = reg_write(dev->fd, ENE_DIRECT, 1);
    if (!rc) rc = reg_write(dev->fd, ENE_APPLY, 1);
    return rc;
}
int tensor_gpu_frame(tensor_gpu *dev, const rgb_pixel pixels[4])
{
    if (!dev || !pixels || dev->fd < 0 || !dev->active)
        return -EPERM;
    for (unsigned int i=0;i<4;i++) {
        int rc=reg_write3(dev->fd, (uint16_t)(ENE_DIRECT_COLORS+3*i),
                           pixels[i]);
        if (rc) return rc;
    }
    return 0;
}
/* Read actual ENE state from the GPU controller, not socket/SDK
 * acknowledgement. The SMBus register pointer writes are read selectors,
 * not LED colour writes. R-B-G is ENE's native byte order. */
int tensor_gpu_read_status(tensor_gpu *dev, unsigned char *direct,
                           rgb_pixel *first_led)
{
    if (!dev || dev->fd < 0 || !direct || !first_led)
        return -EINVAL;
    int rc = reg_read(dev->fd, ENE_DIRECT, direct);
    if (rc) return rc;
    uint8_t r = 0, b = 0, g = 0;
    rc = reg_read(dev->fd, ENE_DIRECT_COLORS, &r);
    if (rc) return rc;
    rc = reg_read(dev->fd, ENE_DIRECT_COLORS + 1u, &b);
    if (rc) return rc;
    rc = reg_read(dev->fd, ENE_DIRECT_COLORS + 2u, &g);
    if (rc) return rc;
    *first_led = (rgb_pixel){r, g, b};
    return 0;
}
int tensor_gpu_end(tensor_gpu *dev)
{
    if (!dev || dev->fd < 0) return -EINVAL;
    if (!dev->active) return 0;
    int rc = 0;
    if (dev->previous_direct == 1) {
        for (unsigned i = 0; i < 4; ++i) {
            int attempt = reg_write3(dev->fd,
                        (uint16_t)(ENE_DIRECT_COLORS+3*i),dev->old_colors[i]);
            if (attempt && !rc) rc = attempt;
        }
    }
    int attempt = reg_write(dev->fd, ENE_DIRECT,dev->previous_direct);
    if (attempt && !rc) rc = attempt;
    attempt = reg_write(dev->fd, ENE_APPLY,1);
    if (attempt && !rc) rc = attempt;
    if (!rc) dev->active = 0;
    return rc;
}
void tensor_gpu_close(tensor_gpu *dev)
{
    if (!dev) return;
    if (dev->fd >= 0) close(dev->fd);
    dev->fd = -1;
}
