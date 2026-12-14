#ifndef ZED_SYNTHESIS_FIXTURE_H
#define ZED_SYNTHESIS_FIXTURE_H
static unsigned long long synthesis_releases[512];
static unsigned long long synthesis_progress_updates;
static void synthesis_reset(void) { for (int i=0;i<512;i++) synthesis_releases[i]=0; synthesis_progress_updates=0; }
static void synthesis_release(unsigned long long id) { if (id<512) synthesis_releases[id]++; }
static unsigned long long synthesis_count(unsigned long long id) { return id<512?synthesis_releases[id]:0; }
static void synthesis_update(void) { synthesis_progress_updates++; }
static unsigned long long synthesis_updates(void) { return synthesis_progress_updates; }
#endif
