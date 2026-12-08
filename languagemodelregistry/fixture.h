#ifndef ZED_V_LANGUAGE_MODEL_REGISTRY_FIXTURE_H
#define ZED_V_LANGUAGE_MODEL_REGISTRY_FIXTURE_H
#include <stdint.h>
static int lmr_releases[64];
static void lmr_record_release(uint64_t id) {
    if (id < 64) lmr_releases[id]++;
}
static int lmr_release_count(uint64_t id) {
    return id < 64 ? lmr_releases[id] : -1;
}
#endif
