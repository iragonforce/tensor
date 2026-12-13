/* SPDX-License-Identifier: GPL-3.0-or-later
 * Read-only CLI for native Corsair HID driver identification/packet decoding.
 * Deliberately no --live command until independent cooling is validated.
 */
#include "rgb_corsair_native_hid.h"
#include <stdio.h>
#include <string.h>

static int usage(void)
{
    puts("rgb-corsair-native --devices");
    puts("rgb-corsair-native --packet link|commander");
    puts("Native HID frame implementation: no SDK, TCP or OpenLinkHub.");
    puts("Read-only CLI; direct USB writes require a verified cooling owner.");
    return 2;
}
int main(int argc, char **argv)
{
    if (argc==2 && !strcmp(argv[1],"--devices")) {
        int result=tensor_corsair_list_devices();
        if (result<0) {fprintf(stderr,"HID discovery error: %d\n",result);return 1;}
        printf("Corsair matching native HID interfaces: %d\n",result);
        return 0;
    }
    if (argc!=3 || strcmp(argv[1],"--packet")) return usage();
    tensor_corsair_model model;
    size_t led_count;
    if (!strcmp(argv[2],"link")) {
        model=TENSOR_CORSAIR_LINK;led_count=32;
    } else if (!strcmp(argv[2],"commander")) {
        model=TENSOR_CORSAIR_COMMANDER;led_count=77;
    } else return usage();
    rgb_pixel leds[77];
    for(size_t i=0;i<led_count;i++)
        leds[i]=(rgb_pixel){255,255,0};
    tensor_corsair_batch batch,init;
    if (tensor_corsair_encode_rgb(model,leds,led_count,&batch) ||
        tensor_corsair_encode_init(model,&init)) return 1;
    printf("Protocol: %s, %zu RGB LEDs, %zu colour reports, %zu init reports\n",
           model==TENSOR_CORSAIR_LINK?"iCUE LINK":"Commander Core",
           led_count,batch.count,init.count);
    for(size_t i=0;i<batch.count;i++){
        const tensor_corsair_report *p=&batch.report[i];
        printf("RGB report %zu: length=%zu first 24 bytes: ",i,p->length);
        for(size_t j=0;j<24 && j<p->length;j++)
            printf("%02x%s",p->data[j],j==23?"":" ");
        putchar('\n');
    }
    puts("Packets encoded only. No HID or cooling device opened.");
    return 0;
}
