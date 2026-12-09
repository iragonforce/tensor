/* All tests use only an in-memory sink. No device FDs are opened. */
#include "rgb_ddr5_transport.h"

#include <assert.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>

typedef struct {
    unsigned int writes;
    unsigned int bus;
    unsigned int address;
    unsigned int register_id;
    uint8_t packet[TENSOR_DDR5_PACKET_BYTES];
    size_t length;
    int result;
} fake_device;

static int fake_block_write(void *context, unsigned int bus,
                            unsigned int address, unsigned int reg,
                            const uint8_t *data, size_t length)
{
    fake_device *fake = context;
    assert(fake != NULL && data != NULL);
    assert(length == sizeof(fake->packet));
    ++fake->writes;
    fake->bus = bus;
    fake->address = address;
    fake->register_id = reg;
    fake->length = length;
    memcpy(fake->packet, data, length);
    return fake->result;
}

int main(void)
{
    fake_device mock = {0};
    tensor_smbus_sink sink = {fake_block_write, &mock};
    rgb_pixel colours[TENSOR_DDR5_LED_COUNT];
    for (size_t i = 0; i < TENSOR_DDR5_LED_COUNT; ++i)
        colours[i] = (rgb_pixel){(uint8_t)(i + 1), (uint8_t)(i + 30), (uint8_t)(i + 80)};

    /* Exact per-device allowlist, no probing, exactly one block each. */
    assert(tensor_ddr5_submit(&sink, 8, 0x19, colours, 10) == 0);
    assert(mock.writes == 1 && mock.bus == 8 && mock.address == 0x19);
    assert(mock.register_id == 0x31 && mock.length == 32);
    assert(mock.packet[0] == 10);
    assert(mock.packet[1] == 1 && mock.packet[2] == 30 && mock.packet[3] == 80);
    assert(mock.packet[31] == tensor_ddr5_crc8(mock.packet, 31));
    assert(tensor_ddr5_submit(&sink, 8, 0x1B, colours, 10) == 0);
    assert(mock.writes == 2 && mock.address == 0x1B);

    /* All disallowed destinations must fail without invoking the callback. */
    assert(tensor_ddr5_submit(&sink, 8, 0x51, colours, 10) == -EPERM);
    assert(tensor_ddr5_submit(&sink, 8, 0x53, colours, 10) == -EPERM);
    assert(tensor_ddr5_submit(&sink, 8, 0x18, colours, 10) == -EPERM);
    assert(tensor_ddr5_submit(&sink, 11, 0x67, colours, 10) == -EPERM);
    assert(tensor_ddr5_submit(&sink, 8, 0x19, colours, 9) == -EINVAL);
    assert(tensor_ddr5_submit(&sink, 8, 0x19, NULL, 10) == -EINVAL);
    assert(tensor_ddr5_submit(NULL, 8, 0x19, colours, 10) == -EINVAL);
    tensor_smbus_sink missing = {0};
    assert(tensor_ddr5_submit(&missing, 8, 0x19, colours, 10) == -EINVAL);
    assert(mock.writes == 2);

    /* Do not retry after a transaction error, including a transient error. */
    mock.result = -ETIMEDOUT;
    assert(tensor_ddr5_submit(&sink, 8, 0x19, colours, 10) == -ETIMEDOUT);
    assert(mock.writes == 3);
    mock.result = -EIO;
    assert(tensor_ddr5_submit(&sink, 8, 0x1B, colours, 10) == -EIO);
    assert(mock.writes == 4);

    /* A default-compiled Linux backend must be inert even for valid frames. */
    assert(tensor_ddr5_linux_write_fd(-1, 8, 0x19, 0x31, mock.packet, 32) == -EPERM);
    assert(tensor_ddr5_linux_write_fd(-1, 8, 0x51, 0x31, mock.packet, 32) == -EPERM);
    assert(tensor_ddr5_linux_write_fd(-1, 8, 0x19, 0x31, mock.packet, 31) == -EINVAL);
    assert(tensor_ddr5_linux_sink(NULL, 8, 0x19, 0x31, mock.packet, 32) == -EINVAL);

    puts("PASS: DDR5 SMBus mock sends one 32-byte block per address with CRC");
    puts("PASS: rejects SPD/wrong-bus, bad frames and missing sinks; no retries");
    puts("PASS: native Linux write backend remains disabled by default");
    return 0;
}
