#ifndef ZED_EDITOR_COLORS_LEASE_PROBE
#define ZED_EDITOR_COLORS_LEASE_PROBE
#include <stdint.h>
static unsigned int editor_colors_released[1024];
static void editor_colors_probe_reset(void) { for (unsigned int i = 0; i < 1024; ++i) editor_colors_released[i] = 0; }
static void editor_colors_probe_release(uint64_t id) { if (id < 1024) ++editor_colors_released[id]; }
static unsigned int editor_colors_probe_count(uint64_t id) { return id < 1024 ? editor_colors_released[id] : 0; }
#endif
