// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZP_LIVE_APPKIT_H
#define ZP_LIVE_APPKIT_H

int zp_test_png_region_matches(const char *first, const char *second, int windowWidth, int windowHeight,
                               int x, int y, int width, int height);
int zp_test_post_key(const char *characters, unsigned int virtual_key, int flags);
int zp_test_post_click(double x, double y, int count, int pressed);
int zp_test_post_drag(double x, double y);
int zp_test_post_mouse_move(double x, double y);
int zp_test_send_primary_click(double x, double y, int pressed, int option);
int zp_test_send_primary_drag(double x, double y, int option);
int zp_test_send_scroll(int horizontal, int vertical, double x, double y);
int zp_test_send_trackpad_scroll(int horizontal, int vertical, int began, double x, double y);
int zp_test_end_touch(void);
int zp_test_begin_momentum(int horizontal, int vertical, double x, double y);
int zp_test_continue_momentum(int vertical, double x, double y);
int zp_test_cancel_scroll(void);
int zp_test_end_momentum(int vertical);
int zp_test_cycle_window_focus(void);
int zp_test_post_right_click(double x, double y);
int zp_test_post_middle_click(double x, double y, int pressed);
int zp_test_request_close(void);
int zp_test_set_dark_appearance(int dark);
void zp_test_use_private_clipboard(void);
int zp_test_clipboard_matches(const char *text);
char *zp_test_clipboard_text(void);
void zp_test_release_private_clipboard(void);
void zp_test_capture_finder_selection(void);
int zp_test_finish_finder_selection(const char *path);
void zp_test_capture_default_app_open(int accepted);
int zp_test_finish_default_app_open(const char *path);
void zp_test_schedule_open_cancel(void);
int zp_test_did_cancel_open_panel(void);
void zp_test_select_open_paths(const char *folder, const char *first, const char *last);
int zp_test_finish_open_selection(const char *directory);
void zp_test_schedule_save_cancel(void);
int zp_test_did_cancel_save_panel(void);
void zp_test_select_save_paths(const char *first, const char *second, int count);
int zp_test_finish_save_selection(const char *directory, const char *filename, int count);
void zp_test_schedule_alert_cancel(void);
int zp_test_did_cancel_alert(void);
void zp_test_answer_alerts(int first, int second);
int zp_test_finish_alerts(const char *primary, const char *alternate, int count, int destructive_primary);
int zp_test_restore_trashed_fixture(const char *path);

#endif
