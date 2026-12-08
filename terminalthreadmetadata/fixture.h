#ifndef ZED_V_TERMINAL_THREAD_METADATA_FIXTURE_H
#define ZED_V_TERMINAL_THREAD_METADATA_FIXTURE_H
#include <stdint.h>
static int ttm_releases[64];
static void ttm_record_release(uint64_t id) {
    if (id < 64) ttm_releases[id]++;
}
static int ttm_release_count(uint64_t id) {
    return id < 64 ? ttm_releases[id] : -1;
}
#endif
