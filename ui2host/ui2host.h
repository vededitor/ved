// SPDX-License-Identifier: GPL-3.0-or-later
// C ABI of libzed-ui2, the UI2 window host of the desktop editor. The library
// owns UI2, Sokol and its own V runtime; the editor owns everything it draws.
#ifndef ZED_UI2_HOST_H
#define ZED_UI2_HOST_H
#include <stddef.h>
#include <stdint.h>

#define ZED_UI2_ABI_VERSION 1u

enum zed_ui2_event_kind {
    ZED_UI2_NONE, ZED_UI2_KEY_DOWN, ZED_UI2_CHAR, ZED_UI2_MOUSE_DOWN, ZED_UI2_MOUSE_UP,
    ZED_UI2_MOUSE_MOVE, ZED_UI2_MOUSE_ENTER, ZED_UI2_MOUSE_LEAVE, ZED_UI2_SCROLL,
    ZED_UI2_FOCUS, ZED_UI2_BLUR, ZED_UI2_CLOSE, ZED_UI2_RESIZE
};

// Coordinates are window points. Key codes and modifiers are Sokol's.
typedef struct zed_ui2_event {
    int kind;
    int key_code;
    uint32_t char_code;
    uint32_t modifiers;
    int button;
    int repeat;
    double x, y;
    double scroll_x, scroll_y;
} zed_ui2_event;

typedef struct zed_ui2_callbacks {
    void *user_data;
    // The window exists. native_window is the NSWindow on macOS, otherwise NULL.
    void (*ready)(void *user_data, void *native_window);
    // Input, focus, size and close requests. Close requests are cancelled first.
    void (*event)(void *user_data, const zed_ui2_event *event);
    // Called while UI2 builds a frame, before its render pass.
    void (*frame)(void *user_data);
    void (*cleanup)(void *user_data);
} zed_ui2_callbacks;

typedef struct zed_ui2_options {
    const char *title;
    int width, height, min_width, min_height;
    uint32_t background;
} zed_ui2_options;

unsigned int zed_ui2_abi_version(void);
// Run the window until it closes. Returns 0 on success.
int zed_ui2_run(const zed_ui2_options *options, const zed_ui2_callbacks *callbacks);
// From the frame callback: present premultiplied RGBA rows covering the window.
int zed_ui2_present(const uint8_t *rgba, int width, int height);
void zed_ui2_set_background(uint32_t rgb);
void zed_ui2_refresh(void);
void zed_ui2_quit(void);
// Window size in points and its backing scale.
void zed_ui2_bounds(double *width, double *height, double *scale);
void zed_ui2_set_title(const char *title);
int zed_ui2_set_clipboard(const char *text, size_t len);
// Returns malloc'd UTF-8 text or NULL. Release it with zed_ui2_free.
char *zed_ui2_clipboard(size_t *len);
void zed_ui2_free(void *pointer);
// Run callback on the UI thread at the start of the next frame.
int zed_ui2_post(void (*callback)(void *), void *context);
#endif
