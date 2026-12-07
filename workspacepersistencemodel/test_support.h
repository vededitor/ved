#ifndef ZED_WORKSPACE_MODEL_TEST_SUPPORT_H
#define ZED_WORKSPACE_MODEL_TEST_SUPPORT_H
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
static int wm_release_counts[4096][2];
static int wm_runtime_release_count;
static void wm_reset(void) { memset(wm_release_counts, 0, sizeof(wm_release_counts)); wm_runtime_release_count = 0; }
static void wm_release(uint64_t id, bool weak) { if (id < 4096) ++wm_release_counts[id][weak ? 1 : 0]; }
static int wm_released(uint64_t id, bool weak) { return id < 4096 ? wm_release_counts[id][weak ? 1 : 0] : -1; }
static void wm_runtime_release(void) { ++wm_runtime_release_count; }
static int wm_runtime_released(void) { return wm_runtime_release_count; }
#endif
