#ifndef DIAGNOSTICSET_SNAPSHOT_TEST_H
#define DIAGNOSTICSET_SNAPSHOT_TEST_H
#include <stdint.h>
static int diagnosticset_comparisons[64];
static uint64_t diagnosticset_deltas[64];
static int diagnosticset_releases[64];
static void diagnosticset_compare(int id) { diagnosticset_comparisons[id]++; }
static int diagnosticset_compare_count(int id) { return diagnosticset_comparisons[id]; }
static void diagnosticset_reset_comparisons(int id) { diagnosticset_comparisons[id]=0; }
static uint64_t diagnosticset_delta(int id) { return diagnosticset_deltas[id]; }
static void diagnosticset_set_delta(int id,uint64_t value) { diagnosticset_deltas[id]=value; }
static void diagnosticset_release(int id) { diagnosticset_releases[id]++; }
static int diagnosticset_release_count(int id) { return diagnosticset_releases[id]; }
#endif
