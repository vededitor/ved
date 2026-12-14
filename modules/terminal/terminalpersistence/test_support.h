#ifndef ZED_TERMINAL_PERSISTENCE_TEST_SUPPORT_H
#define ZED_TERMINAL_PERSISTENCE_TEST_SUPPORT_H
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
static int tp_release_counts[4096][2];
static int tp_runtime_release_count;
static void tp_reset(void) { memset(tp_release_counts, 0, sizeof(tp_release_counts)); tp_runtime_release_count = 0; }
static void tp_release(uint64_t id, bool weak) { if (id < 4096) ++tp_release_counts[id][weak ? 1 : 0]; }
static int tp_released(uint64_t id, bool weak) { return id < 4096 ? tp_release_counts[id][weak ? 1 : 0] : -1; }
static void tp_runtime_release(void) { ++tp_runtime_release_count; }
static int tp_runtime_released(void) { return tp_runtime_release_count; }
#endif
