/* SPDX-License-Identifier: GPL-3.0-or-later
 * HID parser synthetic tests; never opens a HID device.
 */
#include "rgb_corsair_report_descriptor.h"
#include <assert.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>

int main(void)
{
    size_t width=0;
    /* HID globals: Report Size 8 bits, Report Count 512 or 64.
     * Main Output adds the complete report bits. Linux hidraw always
     * prefixes a zero report ID when no numbered Report IDs exist. */
    const uint8_t link[]={0x75,0x08,0x96,0x00,0x02,0x91,0x02};
    const uint8_t cc[]={0x75,0x08,0x95,0x40,0x91,0x02};
    assert(tensor_hid_output_wire_size(link,sizeof(link),&width)==0);
    assert(width==513);
    assert(tensor_hid_output_wire_size(cc,sizeof(cc),&width)==0);
    assert(width==65);
    /* Multiple output items aggregate their bit totals. */
    const uint8_t split[]={0x75,0x08,0x95,0x20,0x91,0x02,
                           0x95,0x20,0x91,0x02};
    assert(tensor_hid_output_wire_size(split,sizeof(split),&width)==0);
    assert(width==65);
    /* Push/pop of global state, two 32-byte output items. */
    const uint8_t pushed[]={0x75,0x08,0x95,0x20,0xa4,
                            0x75,0x01,0x95,0x08,0x91,0x02,
                            0xb4,0x91,0x02};
    assert(tensor_hid_output_wire_size(pushed,sizeof(pushed),&width)==0);
    assert(width==34);
    /* Nonzero Report ID conflicts with OpenLinkHub's report ID 0. */
    const uint8_t named[]={0x85,0x01,0x75,0x08,0x95,0x40,0x91,0x02};
    assert(tensor_hid_output_wire_size(named,sizeof(named),&width)
           ==-ENODATA);
    /* Overflow, malformed short/long HID items, invalid input. */
    const uint8_t overflow[]={0x75,0xff,0x97,0xff,0xff,0xff,0xff,
                              0x91,0x02};
    assert(tensor_hid_output_wire_size(overflow,sizeof(overflow),&width)
           ==-EOVERFLOW);
    const uint8_t bad[]={0x96,0x00};
    assert(tensor_hid_output_wire_size(bad,sizeof(bad),&width)==-EINVAL);
    const uint8_t badlong[]={0xfe,0x03,0x00,0x01};
    assert(tensor_hid_output_wire_size(badlong,sizeof(badlong),&width)
           ==-EINVAL);
    assert(tensor_hid_output_wire_size(NULL,0,&width)==-EINVAL);
    puts("PASS: HID descriptor distinguishes LINK 513-byte vs Commander 65-byte output reports");
    puts("PASS: short/long tags, report IDs, push/pop, malformed data handled");
    return 0;
}
