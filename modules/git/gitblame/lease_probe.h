#ifndef ZED_V_GITBLAME_LEASE_PROBE_H
#define ZED_V_GITBLAME_LEASE_PROBE_H
static int gitblame_releases[8];
static void gitblame_reset(void) { for (int i=0;i<8;i++) gitblame_releases[i]=0; }
static void gitblame_release(unsigned long long id) { if(id<8) gitblame_releases[id]++; }
static int gitblame_release_count(int id) { return gitblame_releases[id]; }
#endif
