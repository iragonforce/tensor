/* SPDX-License-Identifier: GPL-3.0-or-later
 * Exact Corsair source-protocol regression; no real HID files are opened.
 */
#include "rgb_corsair_native_hid.h"
#include <assert.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>

static void verify_link(void)
{
    rgb_pixel pixels[32];
    for (size_t i=0;i<32;i++)
        pixels[i]=(rgb_pixel){(uint8_t)i,(uint8_t)(i+1),(uint8_t)(i+2)};
    tensor_corsair_batch batch;
    assert(tensor_corsair_encode_rgb(TENSOR_CORSAIR_LINK,pixels,32,&batch)==0);
    assert(batch.count==1);
    const tensor_corsair_report *r=&batch.report[0];
    assert(r->length==513);
    /* HID report ID 0, LINK header 00 01, write RGB opcode 06 00.
     * 32 LEDs x 3 + 2 => 0x0062 LE; type 12 00; first RGB 00 01 02. */
    const uint8_t prefix[]={0,0,1,6,0,0x62,0,0,0,0x12,0,0,1,2};
    assert(!memcmp(r->data,prefix,sizeof(prefix)));
    assert(r->data[11+31*3]==31);
    assert(r->data[12+31*3]==32);
    assert(r->data[13+31*3]==33);
    for(size_t i=11+32*3;i<513;i++) assert(r->data[i]==0);
    assert(tensor_corsair_encode_rgb(TENSOR_CORSAIR_LINK,pixels,31,&batch)
           ==-EINVAL);
}
static void verify_commander(void)
{
    rgb_pixel pixels[77];
    for(size_t i=0;i<77;i++)
        pixels[i]=(rgb_pixel){0xff,0xa5,(uint8_t)i};
    tensor_corsair_batch batch;
    assert(tensor_corsair_encode_rgb(TENSOR_CORSAIR_COMMANDER,pixels,77,
                                     &batch)==0);
    assert(batch.count==4);
    /* Wire body = 2 length + 2 reserved + 2 type + 231 RGB = 237.
     * Four reports: 61 + 61 + 61 + 54 bytes of body data. */
    const tensor_corsair_report *r=&batch.report[0];
    assert(r->length==65);
    const uint8_t first[]={0,8,6,0,0xe9,0,0,0,0x12,0,0xff,0xa5,0};
    assert(!memcmp(r->data,first,sizeof(first)));
    for(size_t i=1;i<batch.count;i++){
        const tensor_corsair_report *cont=&batch.report[i];
        assert(cont->length==65);
        assert(cont->data[0]==0 && cont->data[1]==8 &&
               cont->data[2]==7 && cont->data[3]==0);
    }
    /* No bytes lost or repeated when switching 61-byte chunks. */
    uint8_t reassembled[237];
    size_t offset=0;
    for(size_t i=0;i<4;i++){
        size_t chunk=i==3?54:61;
        memcpy(reassembled+offset,batch.report[i].data+4,chunk);
        offset+=chunk;
    }
    assert(offset==237);
    assert(reassembled[0]==0xe9 && reassembled[4]==0x12);
    for(size_t i=0;i<77;i++){
        assert(reassembled[6+i*3]==0xff);
        assert(reassembled[7+i*3]==0xa5);
        assert(reassembled[8+i*3]==(uint8_t)i);
    }
    for(size_t j=58;j<65;j++) assert(batch.report[3].data[j]==0);
    assert(tensor_corsair_encode_rgb(TENSOR_CORSAIR_COMMANDER,pixels,76,
                                    &batch)==-EINVAL);
}
static void verify_init(void)
{
    tensor_corsair_batch b;
    assert(tensor_corsair_encode_init(TENSOR_CORSAIR_LINK,&b)==0);
    assert(b.count==3);
    const uint8_t link_software[]={0,0,1,1,3,0,2};
    const uint8_t link_close[]={0,0,1,5,1,1,0x22};
    const uint8_t link_open[]={0,0,1,0x0d,0,0x22};
    assert(!memcmp(b.report[0].data,link_software,sizeof(link_software)));
    assert(!memcmp(b.report[1].data,link_close,sizeof(link_close)));
    assert(!memcmp(b.report[2].data,link_open,sizeof(link_open)));
    assert(tensor_corsair_encode_init(TENSOR_CORSAIR_COMMANDER,&b)==0);
    assert(b.count==3);
    const uint8_t cc_software[]={0,8,1,3,0,2};
    const uint8_t cc_close[]={0,8,5,1,1,0x22};
    const uint8_t cc_open[]={0,8,0x0d,0,0x22};
    assert(!memcmp(b.report[0].data,cc_software,sizeof(cc_software)));
    assert(!memcmp(b.report[1].data,cc_close,sizeof(cc_close)));
    assert(!memcmp(b.report[2].data,cc_open,sizeof(cc_open)));
}
int main(void)
{
    verify_link();
    verify_commander();
    verify_init();
    assert(tensor_corsair_encode_rgb((tensor_corsair_model)99,
                                    NULL,0,NULL)==-EINVAL);
    puts("PASS: Corsair LINK 513-byte HID report, 32 RGB LEDs");
    puts("PASS: Commander 4x65-byte HID reports, 77 RGB LEDs");
    puts("PASS: software-mode and RGB-endpoint setup frames");
    puts("NO USB devices opened; fan/pump control untouched.");
    return 0;
}
