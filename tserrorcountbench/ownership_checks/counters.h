#ifndef ZED_V_TSEC_COUNTERS_H
#define ZED_V_TSEC_COUNTERS_H
static int tsec_ready = 0;
static int tsec_releases[256];
static void tsec_reset(void) { tsec_ready = 0; for (int i=0;i<256;i++) tsec_releases[i]=0; }
static void tsec_set_ready(int value) { tsec_ready = value; }
static int tsec_is_ready(void) { return tsec_ready; }
static void tsec_release(unsigned long long id) { if(id<256) tsec_releases[id]++; }
static int tsec_released(int id) { return tsec_releases[id]; }
#endif
