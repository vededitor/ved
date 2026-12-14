#ifndef ZED_ETW_WPR_COUNTERS_H
#define ZED_ETW_WPR_COUNTERS_H
#include <stdint.h>
#include <stdatomic.h>
static _Atomic int zed_wpr_counts[32];
static _Atomic int zed_wpr_released[2048];
static void zed_wpr_reset(void) {
  for (int i=0;i<32;i++) atomic_store(&zed_wpr_counts[i],0);
  for (int i=0;i<2048;i++) atomic_store(&zed_wpr_released[i],0);
}
static int zed_wpr_bump(int slot) { return atomic_fetch_add(&zed_wpr_counts[slot],1)+1; }
static int zed_wpr_count(int slot) { return atomic_load(&zed_wpr_counts[slot]); }
static void zed_wpr_release(uint64_t id) {
  if (id < 2048) atomic_fetch_add(&zed_wpr_released[id],1);
}
static int zed_wpr_release_count(uint64_t id) {
  return id < 2048 ? atomic_load(&zed_wpr_released[id]) : -1;
}
#endif
