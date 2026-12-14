// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZP_NATIVE_MACOS_H
#define ZP_NATIVE_MACOS_H
#include "native_event.h"
#include "native_text.h"

void *zp_open(const char *title, int width, int height, int headless);
const char *zp_error(void *handle);
void zp_close(void *handle);
int zp_poll(void *handle, int wait_ms, zp_event *event);
void zp_event_clear(zp_event *event);
int zp_resize(void *handle, int width, int height);
int zp_resize_scaled(void *handle, int width, int height, double scale);
int zp_attach_window(void *handle, void *window);
int zp_pixel_size(void *handle, int *width, int *height);
int zp_copy_rgba(void *handle, uint8_t *pixels, size_t len);
int zp_current_click_count(void);
int zp_current_scroll(double *dx, double *dy);
void zp_main_async(void (*callback)(void *), void *context);
int zp_set_editor_fonts(void *handle, const uint8_t *mono, int mono_len,
                        const uint8_t *sans, int sans_len, const uint8_t *italic, int italic_len);
int zp_set_editor_font_styles(void *handle, const uint8_t *bold, int bold_len, const uint8_t *italic, int italic_len,
                              const uint8_t *bold_italic, int bold_italic_len);
int zp_dark_appearance(void *handle);
int zp_overlay_scrollers(void);
void zp_set_titlebar_background(void *handle, double r, double g, double b);
int zp_begin_frame(void *handle, double r, double g, double b, double a);
int zp_fill_rect(void *handle, double x, double y, double w, double h,
                 double r, double g, double b, double a);
int zp_fill_ellipse(void *handle, double x, double y, double w, double h,
                    double r, double g, double b, double a);
int zp_fill_selection(void *handle, double start_y, double line_height, double radius, int count,
                      const double *starts, const double *ends, double r, double g, double b, double a);
int zp_stroke_rounded_rect(void *handle, double x, double y, double w, double h, double radius,
                           double r, double g, double b, double a);
int zp_draw_shadowed_surface(void *handle, double x, double y, double w, double h, double radius,
                             double br, double bg, double bb, double ba,
                             double er, double eg, double eb, double ea, const double shadows[][3], int count,
                             int device_space);
int zp_draw_modal_surface(void *handle, double x, double y, double w, double h, double radius,
                          double br, double bg, double bb, double ba,
                          double er, double eg, double eb, double ea, int dark);
int zp_draw_header_surface(void *handle, double x, double y, double w, double h, double radius,
                           double br, double bg, double bb, double ba,
                           double er, double eg, double eb, double ea, int sticky);
int zp_draw_elevated_surface(void *handle, double x, double y, double w, double h, double radius,
                             double br, double bg, double bb, double ba,
                             double er, double eg, double eb, double ea, double near_alpha);
int zp_draw_icon(void *handle, const char *name, const uint8_t *svg, int len,
                 double x, double y, double size, double r, double g, double b, double a);
int zp_draw_sidebar_icon(void *handle, const char *name, const uint8_t *svg, int len,
                         double x, double y, double r, double g, double b, double a);
int zp_draw_text(void *handle, const char *text, int len, double x, double y,
                 double size, double r, double g, double b, double a);
int zp_draw_ui_text(void *handle, const char *text, int len, double x, double y,
                    double size, double r, double g, double b, double a);
int zp_draw_ui_italic_text(void *handle, const char *text, int len, double x, double y,
                           double size, double r, double g, double b, double a);
int zp_draw_colored_text(void *handle, const char *text, int len, double x, double y,
                        double size, double r, double g, double b, double a,
                        const zp_text_color *colors, int count);
int zp_measure(void *handle, const char *text, int len, double size,
               double *width, double *height, double *ascent);
int zp_measure_ui_text(void *handle, const char *text, int len, double size,
                       double *width, double *height, double *ascent);
int zp_measure_ui_italic_text(void *handle, const char *text, int len, double size,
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
int zp_editor_digit_metrics(void *handle, double size, double *width, double *advance, double *descent,
                            double *em_width);
int zp_present(void *handle);
int zp_title(void *handle, const char *title);
int zp_reveal_in_finder(const char *path);
int zp_open_in_default_app(const char *path);
int zp_trash_file(const char *path, char **trashed_path);
int zp_choose_open_paths(void *handle, const char *directory, void **selection);
char *zp_copy_open_path(void *selection, int index);
void zp_release_open_paths(void *selection);
int zp_choose_save_path(void *handle, const char *directory, const char *filename, char **selection);
int zp_confirm_file_action(void *handle, const char *message, const char *detail,
                           const char *primary, const char *alternate, int destructive_primary);
int zp_clipboard_set(void *handle, const char *text, int len);
int zp_clipboard_request(void *handle);
int zp_write_png(void *handle, const char *path);
uint64_t zp_ink_pixels(void *handle);
uint64_t zp_pixel_checksum(void *handle);
#endif
