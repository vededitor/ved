#ifndef ZED_V_UIICON_COUNTERS_H
#define ZED_V_UIICON_COUNTERS_H
#include <stdint.h>
static int uiicon_fetches;
static int uiicon_animation_releases;
static int uiicon_asset_releases;
static void uiicon_reset_counts(void) {
    uiicon_fetches = 0;
    uiicon_animation_releases = 0;
    uiicon_asset_releases = 0;
}
static void uiicon_fetch(void) { ++uiicon_fetches; }
static void uiicon_release(uint64_t token) {
    if (token == 17) ++uiicon_animation_releases;
    if (token == 23) ++uiicon_asset_releases;
}
static int uiicon_release_count(uint64_t token) {
    return token == 17 ? uiicon_animation_releases : uiicon_asset_releases;
}
static int uiicon_fetch_count(void) { return uiicon_fetches; }
#endif
