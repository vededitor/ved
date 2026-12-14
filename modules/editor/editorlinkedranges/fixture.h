#ifndef ZED_V_LINKED_RANGES_FIXTURE_H
#define ZED_V_LINKED_RANGES_FIXTURE_H
static int zed_linked_releases[512];
static void zed_linked_reset(void) { for (int i = 0; i < 512; ++i) zed_linked_releases[i] = 0; }
static void zed_linked_release(unsigned long long id) { zed_linked_releases[id]++; }
static int zed_linked_count(int id) { return zed_linked_releases[id]; }
#endif
