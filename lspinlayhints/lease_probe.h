#ifndef ZED_INLAY_HINTS_LEASE_PROBE
#define ZED_INLAY_HINTS_LEASE_PROBE
#include <stdint.h>
static unsigned int inlay_released[1024];
static void inlay_probe_reset(void) { for (unsigned int i = 0; i < 1024; ++i) inlay_released[i] = 0; }
static void inlay_probe_release(uint64_t id) { if (id < 1024) ++inlay_released[id]; }
static unsigned int inlay_probe_count(uint64_t id) { return id < 1024 ? inlay_released[id] : 0; }
#endif
