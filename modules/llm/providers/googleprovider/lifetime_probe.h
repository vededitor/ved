#ifndef ZED_GOOGLE_PROVIDER_LIFETIME_PROBE_H
#define ZED_GOOGLE_PROVIDER_LIFETIME_PROBE_H
#include <stdint.h>
#include <stdlib.h>
static uint64_t zed_google_provider_allocation_count = 0;
static uint64_t zed_google_provider_alloc(void) {
    void *value = malloc(1);
    if (!value) abort();
    zed_google_provider_allocation_count++;
    return (uint64_t)(uintptr_t)value;
}
static void zed_google_provider_release(uint64_t value) {
    if (!value) abort();
    free((void *)(uintptr_t)value);
    zed_google_provider_allocation_count--;
}
static uint64_t zed_google_provider_live(void) { return zed_google_provider_allocation_count; }
#endif
