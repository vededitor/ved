// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_COLLABCLIENT_FIXTURE_H
#define ZED_V_COLLABCLIENT_FIXTURE_H
#include <stdlib.h>
#include <stdint.h>
static int zct_releases[512],zct_calls[256],zct_flags[64],zct_ops;
static uint64_t zct_clock;
static void zct_reset(void){for(int i=0;i<512;i++)zct_releases[i]=0;for(int i=0;i<256;i++)zct_calls[i]=0;for(int i=0;i<64;i++)zct_flags[i]=0;zct_flags[1]=1;zct_flags[2]=1;zct_ops=0;zct_clock=0;}
static void *zct_alloc(void){return malloc(8);}
static void zct_release(uint64_t id,void*p){if(id<512)zct_releases[id]++;free(p);}
static int zct_released(int id){return zct_releases[id];}
static void zct_call(int id){zct_calls[id]++;}
static int zct_count(int id){return zct_calls[id];}
static void zct_set(int id,int value){zct_flags[id]=value;}
static int zct_get(int id){return zct_flags[id];}
static void zct_new_op(void){zct_ops++;}
static void zct_drop_op(void){zct_ops--;}
static int zct_active_ops(void){return zct_ops;}
static uint64_t zct_now(void){return zct_clock;}
static void zct_time(uint64_t value){zct_clock=value;}
#endif
