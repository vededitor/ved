#ifndef ZED_V_LIVEKIT_COUNTERS_H
#define ZED_V_LIVEKIT_COUNTERS_H
#include <stdint.h>
static int lk_counters[256];
static void lk_reset(void) { for (int i = 0; i < 256; ++i) lk_counters[i] = 0; }
static void lk_inc(int index) { if (index >= 0 && index < 256) ++lk_counters[index]; }
static int lk_get(int index) { return index >= 0 && index < 256 ? lk_counters[index] : -1; }
#endif
