#ifndef ZED_V_LLAMACPP_LIFETIME_COUNTERS_H
#define ZED_V_LLAMACPP_LIFETIME_COUNTERS_H
#include <stdatomic.h>
static _Atomic int zed_v_llamacpp_releases[4];
static void zed_v_llamacpp_count_reset(void) { for (int i=0;i<4;i++) atomic_store(&zed_v_llamacpp_releases[i],0); }
static void zed_v_llamacpp_count_release(int kind) { atomic_fetch_add(&zed_v_llamacpp_releases[kind],1); }
static int zed_v_llamacpp_count_get(int kind) { return atomic_load(&zed_v_llamacpp_releases[kind]); }
#endif
