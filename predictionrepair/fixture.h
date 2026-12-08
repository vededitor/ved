#ifndef ZED_V_PREDICTIONREPAIR_FIXTURE_H
#define ZED_V_PREDICTIONREPAIR_FIXTURE_H
#include <stdint.h>
static int pr_drops[3];
static void pr_reset(void) { for (int i = 0; i < 3; ++i) pr_drops[i] = 0; }
static void pr_release(uint64_t id, int kind) { (void)id; ++pr_drops[kind]; }
static int pr_drop_count(int kind) { return pr_drops[kind]; }
#endif
