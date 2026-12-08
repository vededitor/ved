#ifndef ZED_V_BATCH3_GLOBAL_SKILLS_COUNTERS_H
#define ZED_V_BATCH3_GLOBAL_SKILLS_COUNTERS_H
#include <stdatomic.h>
static _Atomic int zed_b3_skills_counts[1024];
static void zed_b3_skills_reset(void) { for (int i = 0; i < 1024; ++i) atomic_store(&zed_b3_skills_counts[i], 0); }
static void zed_b3_skills_inc(int i) { atomic_fetch_add(&zed_b3_skills_counts[i], 1); }
static int zed_b3_skills_count(int i) { return atomic_load(&zed_b3_skills_counts[i]); }
#endif
