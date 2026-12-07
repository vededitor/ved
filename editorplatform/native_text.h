// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZP_NATIVE_TEXT_H
#define ZP_NATIVE_TEXT_H
#include <stdint.h>

/* Matches indent_width in editorapp/indentation.v. */
#define ZP_TAB_COLUMNS 4

typedef struct zp_text_color {
    int start;
    int end;
    uint32_t rgb;
} zp_text_color;
#endif
