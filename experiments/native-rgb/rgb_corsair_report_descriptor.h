/* SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef TENSOR_RGB_CORSAIR_REPORT_DESCRIPTOR_H
#define TENSOR_RGB_CORSAIR_REPORT_DESCRIPTOR_H
#include <stddef.h>
#include <stdint.h>
/* Report bytes required by Linux hidraw write(), including leading ID 0x00.
 * Accept only descriptors WITHOUT explicit numbered Report IDs: that is
 * the framing used by the verified OpenLinkHub source.
 */
int tensor_hid_output_wire_size(const uint8_t *data, size_t length,
                                size_t *size_bytes);
#endif
