#ifndef ZED_V_WRAPMAP_TEST_COUNTERS_H
#define ZED_V_WRAPMAP_TEST_COUNTERS_H
static int zed_wrap_counts[32];
static void zed_wrap_reset(void) { for(int i=0;i<32;i++) zed_wrap_counts[i]=0; }
static void zed_wrap_hit(int slot) { if(slot>=0&&slot<32) zed_wrap_counts[slot]++; }
static int zed_wrap_count(int slot) { return slot>=0&&slot<32 ? zed_wrap_counts[slot] : -1; }
static void zed_wrap_set(int slot,int value) { if(slot>=0&&slot<32) zed_wrap_counts[slot]=value; }
#endif
