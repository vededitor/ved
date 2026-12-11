// SPDX-License-Identifier: GPL-3.0-or-later
// C ABI shared between the V editor host and the C++ Windows attachment.
// Keep this header C-compatible: V's generated C includes it directly.
#ifndef ZP_NATIVE_WINDOWS_H
#define ZP_NATIVE_WINDOWS_H
#include <stddef.h>
#include <stdint.h>
#include "native_event.h"
#include "native_text.h"

#ifdef __cplusplus
extern "C" {
#endif

void *zp_open(const char *title, int width, int height, int headless);
const char *zp_error(void *handle);
void zp_close(void *handle);
void zp_event_clear(zp_event *event);
int zp_poll(void *handle, int wait_ms, zp_event *event);
int zp_resize(void *handle, int width, int height);
int zp_resize_scaled(void *handle, int width, int height, double scale);
int zp_pixel_size(void *handle, int *width, int *height);
int zp_copy_rgba(void *handle, uint8_t *pixels, size_t len);
int zp_begin_frame(void *handle, double r, double g, double b, double a);
int zp_fill_rect(void *handle, double x, double y, double w, double h,
	double r, double g, double b, double a);
int zp_draw_text(void *handle, const char *text, int len, double x, double y,
	double size, double r, double g, double b, double a);
int zp_draw_colored_text(void *handle, const char *text, int len, double x, double y,
	double size, double r, double g, double b, double a, const zp_text_color *colors, int count);
int zp_measure(void *handle, const char *text, int len, double size,
	double *width, double *height, double *ascent);
int zp_hit_test(void *handle, const char *text, int len, double size, double x);
double zp_caret_x(void *handle, const char *text, int len, double size, int offset);
int zp_cluster_boundary(void *handle, const char *text, int len, int offset, int direction);
int zp_grapheme_boundaries(void *handle, const char *text, int len, int32_t *offsets);
int zp_wrap_starts(void *handle, const char *text, int len, double size, double width,
	int32_t *offsets, int capacity, int ui_font);
int zp_clip(void *handle, double x, double y, double width, double height);
int zp_unclip(void *handle);
int zp_push_origin(void *handle, double x, double y);
int zp_present(void *handle);
int zp_title(void *handle, const char *title);
int zp_clipboard_set(void *handle, const char *text, int len);
int zp_clipboard_request(void *handle);
int zp_write_png(void *handle, const char *path);
uint64_t zp_ink_pixels(void *handle);
uint64_t zp_pixel_checksum(void *handle);

#ifdef __cplusplus
}
#endif
#endif
