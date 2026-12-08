// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZP_NATIVE_EVENT_H
#define ZP_NATIVE_EVENT_H
#include <stddef.h>
#include <stdint.h>

#define ZP_CLIP_LIMIT (16u * 1024u * 1024u)

// Corresponds to editorplatform.EventKind.
enum zp_event_kind {
    ZP_NONE, ZP_CLOSE, ZP_RESIZE, ZP_FOCUS, ZP_KEY, ZP_MOUSE_DOWN,
    ZP_MOUSE_UP, ZP_MOUSE_MOVE, ZP_SCROLL, ZP_CLIPBOARD, ZP_EXPOSE, ZP_INPUT_ERROR,
    ZP_MOUSE_LEAVE
};

typedef struct zp_event {
    int kind;
    uint64_t key;
    unsigned int modifiers;
    double x, y;
    int width, height, button, click_count;
    double dx, dy;
    int focused, clipboard_reply, direct_text;
    char *text;
    size_t text_len;
} zp_event;
#endif
