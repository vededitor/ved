#ifndef ZED_V_FOLDING_FIXTURE_H
#define ZED_V_FOLDING_FIXTURE_H
static int zed_folding_releases[8192];
static void zed_folding_reset(void) { for (int i=0;i<8192;++i) zed_folding_releases[i]=0; }
static void zed_folding_release(unsigned long long id) { if(id<8192) zed_folding_releases[id]++; }
static int zed_folding_count(int id) { return zed_folding_releases[id]; }
#endif
