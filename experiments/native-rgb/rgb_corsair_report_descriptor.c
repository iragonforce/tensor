/* SPDX-License-Identifier: GPL-3.0-or-later
 * HID report-descriptor output-length inspector.
 * No device open, no reports transmitted. HID short item parser sufficient
 * for Global Report Size/Count/ID, Push/Pop and Main Output items.
 */
#include "rgb_corsair_report_descriptor.h"
#include <errno.h>
#include <stdint.h>
#include <string.h>

typedef struct {
    uint32_t size;
    uint32_t count;
    uint8_t id;
} hid_global;

int tensor_hid_output_wire_size(const uint8_t *data, size_t length,
                                size_t *size_bytes)
{
    if (!data || !length || !size_bytes) return -EINVAL;
    *size_bytes=0;
    hid_global globals={0}, stack[8]={0};
    size_t depth=0, pos=0;
    uint64_t bits[256]={0};
    int has_report_ids=0;
    while (pos<length) {
        uint8_t prefix=data[pos++];
        if (prefix==0xfe) {
            if (pos+2>length) return -EINVAL;
            size_t n=data[pos++];
            pos++; /* long-item tag */
            if (n>length-pos) return -EINVAL;
            pos+=n;
            continue;
        }
        static const size_t sizes[4]={0,1,2,4};
        size_t n=sizes[prefix&3];
        if (n>length-pos) return -EINVAL;
        uint32_t value=0;
        for(size_t i=0;i<n;i++)
            value|=((uint32_t)data[pos+i])<<(8*i);
        pos+=n;
        uint8_t type=(prefix>>2)&3;
        uint8_t tag=(prefix>>4)&15;
        if (type==1) {
            if (tag==7) globals.size=value;
            else if (tag==8) {
                if (!value || value>255) return -EINVAL;
                has_report_ids=1;
                globals.id=(uint8_t)value;
            } else if (tag==9) globals.count=value;
            else if (tag==10) {
                if (depth>=8) return -EOVERFLOW;
                stack[depth++]=globals;
            } else if (tag==11) {
                if (!depth) return -EINVAL;
                globals=stack[--depth];
            }
        } else if (type==0 && tag==9) {
            uint64_t piece=(uint64_t)globals.size*globals.count;
            if (piece>65536 || bits[globals.id]>65536-piece)
                return -EOVERFLOW;
            bits[globals.id]+=piece;
        }
    }
    /* OpenLinkHub sends report ID 0x00, which is only valid in a
     * descriptor without explicit Report ID items. */
    if (has_report_ids || !bits[0]) return -ENODATA;
    *size_bytes=(size_t)((bits[0]+7)/8)+1;
    return 0;
}
