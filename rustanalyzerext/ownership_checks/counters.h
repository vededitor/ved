#ifndef ZED_V_RA_EXT_COUNTERS_H
#define ZED_V_RA_EXT_COUNTERS_H
static int ra_ext_releases[32];
static void ra_ext_reset(void) { for(int i=0;i<32;i++) ra_ext_releases[i]=0; }
static void ra_ext_release(unsigned long long id) { if(id<32) ra_ext_releases[id]++; }
static int ra_ext_count(int id) { return ra_ext_releases[id]; }
#endif
