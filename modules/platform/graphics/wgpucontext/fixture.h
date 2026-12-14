#ifndef WGPUCONTEXT_FIXTURE_H
#define WGPUCONTEXT_FIXTURE_H
#include <stdlib.h>
typedef struct { int id; } wgc_fixture_handle;
static int wgc_releases[512];
static void wgc_reset(void) { for(int i=0;i<512;i++) wgc_releases[i]=0; }
static void *wgc_new(int id) { wgc_fixture_handle *p=malloc(sizeof(*p));p->id=id;return p; }
static void wgc_release(void *value) { wgc_fixture_handle *p=value;wgc_releases[p->id]++;free(p); }
static int wgc_released(int id) { return wgc_releases[id]; }
#endif
