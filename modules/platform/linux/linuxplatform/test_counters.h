// SPDX-License-Identifier: Apache-2.0
#ifndef LINUXPLATFORM_TEST_COUNTERS_H
#define LINUXPLATFORM_TEST_COUNTERS_H
#include <stdint.h>
#include <stdlib.h>
#include <assert.h>
static int lp_open[128],lp_closed[128],lp_calls[128];
static void lp_opened(int k){assert(k>=0&&k<128);lp_open[k]++;}
static void lp_close(int k){assert(k>=0&&k<128);lp_closed[k]++;assert(lp_closed[k]<=lp_open[k]);}
static int lp_open_count(int k){return lp_open[k];}
static int lp_close_count(int k){return lp_closed[k];}
static void lp_called(int k){lp_calls[k]++;}
static int lp_call_count(int k){return lp_calls[k];}
static int lp_outstanding(void){int n=0;for(int i=0;i<128;i++)n+=lp_open[i]-lp_closed[i];return n;}
typedef struct {int kind;uint32_t magic;} lp_handle;
static uint64_t lp_native_new(int k){lp_handle*h=malloc(sizeof(*h));assert(h);h->kind=k;h->magic=0x4c505f31;lp_opened(k);return (uint64_t)(uintptr_t)h;}
static void lp_native_release(uint64_t id){lp_handle*h=(lp_handle*)(uintptr_t)id;assert(h&&h->magic==0x4c505f31);h->magic=0;lp_close(h->kind);free(h);}
static void lp_native_call(uint64_t id){lp_handle*h=(lp_handle*)(uintptr_t)id;assert(h&&h->magic==0x4c505f31);lp_called(h->kind);}
#endif
