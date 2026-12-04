// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_EXTENSIONHOST_FIXTURE_COUNTS_H
#define ZED_V_EXTENSIONHOST_FIXTURE_COUNTS_H
#include <stdint.h>
static int zed_v_eh_counts[4096];
static int zed_v_eh_mode_value;
static uint64_t zed_v_eh_now_value;
static void zed_v_eh_reset(void) { for (int i=0;i<4096;i++) zed_v_eh_counts[i]=0; zed_v_eh_mode_value=0; zed_v_eh_now_value=0; }
static int zed_v_eh_increment(int i) { return ++zed_v_eh_counts[i]; }
static int zed_v_eh_count(int i) { return zed_v_eh_counts[i]; }
static void zed_v_eh_set_mode(int mode) { zed_v_eh_mode_value=mode; }
static int zed_v_eh_mode(void) { return zed_v_eh_mode_value; }
static uint64_t zed_v_eh_now(void) { return zed_v_eh_now_value; }
static void zed_v_eh_set_now(uint64_t now) { zed_v_eh_now_value=now; }
#endif
