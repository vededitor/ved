// Allocation hooks use only fixed storage and never allocate themselves.
// Compile cleanup_test.v with -d track_heap to enable exact release checks.
#ifndef ZED_TRANSLATION_CLEANUP_HEAP_CHECKS_H
#define ZED_TRANSLATION_CLEANUP_HEAP_CHECKS_H
#ifdef CUSTOM_DEFINE_track_heap
static void *zed_cleanup_live[4096];
static int zed_cleanup_enabled;
static int zed_cleanup_count;
static int zed_cleanup_overflow;
void vheap_alloc(void *pointer, unsigned long long size) {
    (void)size;
    if (!zed_cleanup_enabled || !pointer) return;
    zed_cleanup_count++;
    for (int i = 0; i < 4096; ++i) {
        if (!zed_cleanup_live[i]) {
            zed_cleanup_live[i] = pointer;
            return;
        }
    }
    zed_cleanup_overflow = 1;
}
void vheap_free(void *pointer) {
    if (!zed_cleanup_enabled || !pointer) return;
    for (int i = 0; i < 4096; ++i) {
        if (zed_cleanup_live[i] == pointer) {
            zed_cleanup_live[i] = 0;
            return;
        }
    }
}
static void zed_cleanup_begin(void) {
    for (int i = 0; i < 4096; ++i) zed_cleanup_live[i] = 0;
    zed_cleanup_count = 0;
    zed_cleanup_overflow = 0;
    zed_cleanup_enabled = 1;
}
static int zed_cleanup_end(void) {
    zed_cleanup_enabled = 0;
    if (zed_cleanup_overflow) return -1;
    int live = 0;
    for (int i = 0; i < 4096; ++i) if (zed_cleanup_live[i]) live++;
    return live;
}
static int zed_cleanup_allocations(void) { return zed_cleanup_count; }
#endif
#endif

// Native resource release evidence is independent of heap instrumentation.
static int zed_visual_release_count;
static void zed_visual_reset_releases(void) { zed_visual_release_count = 0; }
static void zed_visual_release(void) { zed_visual_release_count++; }
static int zed_visual_releases(void) { return zed_visual_release_count; }
