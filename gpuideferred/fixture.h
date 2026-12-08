#ifndef ZED_V_GPUI_DEFERRED_FIXTURE_H
#define ZED_V_GPUI_DEFERRED_FIXTURE_H
static int zed_deferred_releases[16];
static void zed_deferred_reset(void) {
    for (int i = 0; i < 16; ++i) zed_deferred_releases[i] = 0;
}
static void zed_deferred_release(unsigned long long id) { zed_deferred_releases[id]++; }
static int zed_deferred_count(int id) { return zed_deferred_releases[id]; }
#endif
