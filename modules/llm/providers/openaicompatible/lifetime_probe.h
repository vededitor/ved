#ifndef ZED_V_OPENAI_COMPATIBLE_LIFETIME_PROBE_H
#define ZED_V_OPENAI_COMPATIBLE_LIFETIME_PROBE_H
#include <stdint.h>
#include <stdlib.h>
#include <assert.h>
static uint64_t zed_openai_compatible_live_count;
static uint64_t zed_openai_compatible_alloc(void) {
    void *value = malloc(1);
    assert(value);
    zed_openai_compatible_live_count++;
    return (uint64_t)(uintptr_t)value;
}
static void zed_openai_compatible_release(uint64_t id) {
    assert(id && zed_openai_compatible_live_count > 0);
    zed_openai_compatible_live_count--;
    free((void *)(uintptr_t)id);
}
static uint64_t zed_openai_compatible_live(void) { return zed_openai_compatible_live_count; }
#endif
