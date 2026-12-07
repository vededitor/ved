#ifndef ZED_MULTIBUFFERANCHOR_NATIVE_RELEASE_H
#define ZED_MULTIBUFFERANCHOR_NATIVE_RELEASE_H
static int zed_anchor_native_releases;
static void zed_anchor_native_reset(void) { zed_anchor_native_releases = 0; }
static void zed_anchor_native_release(void) { ++zed_anchor_native_releases; }
static int zed_anchor_native_count(void) { return zed_anchor_native_releases; }
#endif
