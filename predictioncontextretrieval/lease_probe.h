#ifndef PREDICTION_CONTEXT_RETRIEVAL_LEASE_PROBE_H
#define PREDICTION_CONTEXT_RETRIEVAL_LEASE_PROBE_H
#include <stdint.h>
/* Test-only native release callbacks. No V owners are stored in C. */
static unsigned retrieval_release_counts[32];
static void retrieval_probe_reset(void) {
    for (unsigned i = 0; i < 32; ++i) retrieval_release_counts[i] = 0;
}
static void retrieval_probe_release(uint64_t id) {
    if (id < 32) ++retrieval_release_counts[id];
}
static unsigned retrieval_probe_count(uint64_t id) {
    return id < 32 ? retrieval_release_counts[id] : 0;
}
#endif
