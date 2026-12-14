#ifndef ZED_FILE_DIFF_VIEW_LEASE_PROBE_H
#define ZED_FILE_DIFF_VIEW_LEASE_PROBE_H
#include <stdint.h>
#include <stdlib.h>
#include <assert.h>
static uint64_t zed_file_diff_view_live_count;
static uint64_t zed_file_diff_view_allocate(void) {
    void *value = malloc(1);
    assert(value);
    zed_file_diff_view_live_count++;
    return (uint64_t)(uintptr_t)value;
}
static void zed_file_diff_view_release(uint64_t id) {
    assert(id && zed_file_diff_view_live_count);
    zed_file_diff_view_live_count--;
    free((void *)(uintptr_t)id);
}
static uint64_t zed_file_diff_view_live(void) { return zed_file_diff_view_live_count; }
#endif
