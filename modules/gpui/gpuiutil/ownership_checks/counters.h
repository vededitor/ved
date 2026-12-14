#ifndef GPUIUTIL_COUNTERS_H
#define GPUIUTIL_COUNTERS_H
static int gpuiutil_drops[32];
static int gpuiutil_calls[32];
static void gpuiutil_reset(void) { for(int i=0;i<32;i++){gpuiutil_drops[i]=0;gpuiutil_calls[i]=0;} }
static void gpuiutil_release(int id) { gpuiutil_drops[id]++; }
static void gpuiutil_called(int id) { gpuiutil_calls[id]++; }
static int gpuiutil_drop_count(int id) { return gpuiutil_drops[id]; }
static int gpuiutil_call_count(int id) { return gpuiutil_calls[id]; }
#endif
