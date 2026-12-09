/* SPDX-License-Identifier: GPL-3.0-or-later
 * Linux i2c-dev SMBus BLOCK_DATA backend for Tensor DDR5 RGB.
 *
 * Compilation defaults to DENY. Even in an opt-in build, this file has
 * no open(), no session manager and no CLI: a separate, future owner must
 * provide a verified exclusive /dev/i2c-8 descriptor and recovery strategy.
 * NEVER use I2C_SLAVE_FORCE; never access SPD hubs 0x51/0x53.
 */
#include "rgb_ddr5_transport.h"

#include <errno.h>

#if defined(TENSOR_NATIVE_ENABLE_HARDWARE_WRITES)
#include <linux/i2c-dev.h>
#include <linux/i2c.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>
#endif

int tensor_ddr5_linux_write_fd(int fd, unsigned int bus, unsigned int address,
                               unsigned int register_id,
                               const uint8_t *data, size_t length)
{
    /* Refuse any unknown endpoint before attempting ioctls. */
    if (!tensor_ddr5_target_allowed(bus, address))
        return -EPERM;
    if (!data || length != TENSOR_DDR5_PACKET_BYTES ||
        register_id != TENSOR_DDR5_SMBUS_REG ||
        data[0] != TENSOR_DDR5_LED_COUNT ||
        data[length - 1] != tensor_ddr5_crc8(data, length - 1))
        return -EINVAL;

#if !defined(TENSOR_NATIVE_ENABLE_HARDWARE_WRITES)
    (void)fd;
    return -EPERM;
#else
    if (fd < 0)
        return -EBADF;

    /* Kernel i2c-dev uses char major 89, minor == bus number. A caller
     * cannot accidentally hand us the GPU adapter or an unrelated FD. */
    struct stat info;
    if (fstat(fd, &info) != 0)
        return -errno;
    if (!S_ISCHR(info.st_mode) || major(info.st_rdev) != 89u ||
        minor(info.st_rdev) != TENSOR_DDR5_SMBUS_BUS)
        return -EPERM;

    unsigned long funcs = 0;
    if (ioctl(fd, I2C_FUNCS, &funcs) == -1)
        return -errno;
    if (!(funcs & I2C_FUNC_SMBUS_WRITE_BLOCK_DATA))
        return -EOPNOTSUPP;

    if (ioctl(fd, I2C_SLAVE, (unsigned long)address) == -1)
        return -errno;

    union i2c_smbus_data smbus_data = {0};
    smbus_data.block[0] = (uint8_t)length;
    memcpy(&smbus_data.block[1], data, length);
    struct i2c_smbus_ioctl_data transaction = {
        .read_write = I2C_SMBUS_WRITE,
        .command = (uint8_t)register_id,
        .size = I2C_SMBUS_BLOCK_DATA,
        .data = &smbus_data
    };

    if (ioctl(fd, I2C_SMBUS, &transaction) == -1)
        return -errno;
    return 0;
#endif
}

int tensor_ddr5_linux_sink(void *context, unsigned int bus,
                           unsigned int address, unsigned int register_id,
                           const uint8_t *data, size_t length)
{
    if (!context)
        return -EINVAL;
    return tensor_ddr5_linux_write_fd(*(const int *)context, bus, address,
                                      register_id, data, length);
}
