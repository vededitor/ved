#ifndef ZED_BM25_NATIVE_COUNTER_H
#define ZED_BM25_NATIVE_COUNTER_H
#include <stdint.h>
static int bm25_native_calls;
static uint64_t bm25_native_sum;
static void bm25_counter_reset(void) { bm25_native_calls=0; bm25_native_sum=0; }
static void bm25_counter_release(uint64_t id) { bm25_native_calls++; bm25_native_sum+=id; }
static int bm25_counter_calls(void) { return bm25_native_calls; }
static uint64_t bm25_counter_sum(void) { return bm25_native_sum; }
#endif
