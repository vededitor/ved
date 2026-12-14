#ifndef SQLEZ_THREAD_CAPTURE_COUNTERS_H
#define SQLEZ_THREAD_CAPTURE_COUNTERS_H
#include <stdint.h>
static int sqlez_thread_counters[16];
static void sqlez_thread_reset(void) { for (int i = 0; i < 16; ++i) sqlez_thread_counters[i] = 0; }
static void sqlez_thread_release(uint64_t id) { if (id < 16) ++sqlez_thread_counters[id]; }
static int sqlez_thread_count(int id) { return sqlez_thread_counters[id]; }
#endif
