// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZP_NATIVE_TEXT_H
#define ZP_NATIVE_TEXT_H
#include <stdint.h>

/* Matches indent_width in editorapp/indentation.v. */
#define ZP_TAB_COLUMNS 4

/* Font styles for zp_text_color.style, as bits. */
#define ZP_TEXT_BOLD 1
#define ZP_TEXT_ITALIC 2

typedef struct zp_text_color {
    int start;
    int end;
    uint32_t rgb;
    int style;
} zp_text_color;
#endif
