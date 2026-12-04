#ifndef ZED_V_VIMCORE_FIXTURE_COUNTS
#define ZED_V_VIMCORE_FIXTURE_COUNTS
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
static int zed_v_vc_counts[2048];
static void zed_v_vc_reset(void) { memset(zed_v_vc_counts, 0, sizeof zed_v_vc_counts); }
static int zed_v_vc_count(int id) { return zed_v_vc_counts[id]; }
static int zed_v_vc_hit(int id) { return ++zed_v_vc_counts[id]; }
static void *zed_v_vc_alloc(size_t size) { return calloc(1, size); }
static void zed_v_vc_free(void *value) { free(value); }
#endif
