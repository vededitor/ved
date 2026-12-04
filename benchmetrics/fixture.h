// SPDX-License-Identifier: Apache-2.0
#ifndef ZED_V_BENCH_METRICS_FIXTURE_H
#define ZED_V_BENCH_METRICS_FIXTURE_H
#include <stdlib.h>
#include <stdint.h>
#include <assert.h>
typedef struct { uint64_t magic; } bm_test_resource;
static int bm_test_created, bm_test_released, bm_test_events[1024], bm_test_event_count;
static uint64_t bm_test_ticks[4], bm_test_clock;
static int bm_test_emitted, bm_test_open_count, bm_test_open_pids[64], bm_test_open_inherits[64];
static uint32_t bm_test_open_types[64];
static uint64_t bm_test_open_configs[64];
static void *bm_test_create(void) { bm_test_resource *r = calloc(1, sizeof(*r)); r->magic = 0xfeedbabe; bm_test_created++; return r; }
static void bm_test_release(void *raw) { bm_test_resource *r = raw; assert(r && r->magic == 0xfeedbabe); r->magic = 0; free(r); bm_test_released++; }
static int bm_test_live(void) { return bm_test_created - bm_test_released; }
static void bm_test_reset_events(void) { bm_test_event_count = bm_test_emitted = bm_test_open_count = 0; }
static void bm_test_event(int value) { assert(bm_test_event_count < 1024); bm_test_events[bm_test_event_count++] = value; }
static int bm_test_event_at(int index) { return bm_test_events[index]; }
static int bm_test_event_len(void) { return bm_test_event_count; }
static void bm_test_add(int index, uint64_t value) { bm_test_ticks[index] += value; }
static uint64_t bm_test_tick(int index) { return bm_test_ticks[index]; }
static uint64_t bm_test_now(void) { return ++bm_test_clock; }
static void bm_test_emit(void) { bm_test_emitted++; }
static int bm_test_emit_count(void) { return bm_test_emitted; }
static void bm_test_open(int pid, int inherit, uint32_t type, uint64_t config) { int n = bm_test_open_count++; assert(n < 64); bm_test_open_pids[n] = pid; bm_test_open_inherits[n] = inherit; bm_test_open_types[n] = type; bm_test_open_configs[n] = config; }
static int bm_test_opens(void) { return bm_test_open_count; }
static int bm_test_pid(int i) { return bm_test_open_pids[i]; }
static int bm_test_inherit(int i) { return bm_test_open_inherits[i]; }
static uint32_t bm_test_type(int i) { return bm_test_open_types[i]; }
static uint64_t bm_test_config(int i) { return bm_test_open_configs[i]; }
static double bm_test_float(uint64_t bits) { double value; memcpy(&value, &bits, sizeof(value)); return value; }
#endif
