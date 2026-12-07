// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZP_NATIVE_TEXT_H
#define ZP_NATIVE_TEXT_H
#include <stdint.h>

typedef struct zp_text_color {
    int start;
    int end;
    uint32_t rgb;
} zp_text_color;
#endif
