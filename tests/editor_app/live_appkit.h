// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZP_LIVE_APPKIT_H
#define ZP_LIVE_APPKIT_H

int zp_test_post_key(const char *characters, unsigned int virtual_key, int flags);
int zp_test_post_click(double x, double y, int count, int pressed);
int zp_test_post_drag(double x, double y);
int zp_test_send_primary_click(double x, double y, int pressed, int option);
int zp_test_send_primary_drag(double x, double y, int option);
int zp_test_send_scroll(int horizontal, int vertical);
int zp_test_post_right_click(double x, double y);
int zp_test_post_middle_click(double x, double y, int pressed);
int zp_test_request_close(void);
int zp_test_set_dark_appearance(int dark);

#endif
