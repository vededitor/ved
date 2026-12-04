#ifndef ZED_SYNTAXMAP_FIXTURE_H
#define ZED_SYNTAXMAP_FIXTURE_H
#include <stdint.h>
#include <stdlib.h>
#include <assert.h>
typedef struct { int kind, tag, pos; uint64_t start, end; void *held; } sm_resource;
static int sm_live_value, sm_made_value, sm_freed_value, sm_flags[32], sm_events[16384], sm_events_len;
static uint64_t sm_clock_value, sm_clock_step;
static int sm_kind_values[16];
static int sm_kind_live(int kind) {return sm_kind_values[kind];}
static uint64_t sm_make(int kind, int tag) { sm_resource *r=calloc(1,sizeof(*r)); assert(r);r->kind=kind;r->tag=tag;r->end=UINT64_MAX;sm_live_value++;sm_made_value++;sm_kind_values[kind]++;return (uint64_t)(uintptr_t)r; }
static sm_resource *sm_ptr(uint64_t id) { assert(id);return (sm_resource *)(uintptr_t)id; }
static int sm_kind(uint64_t id) { return sm_ptr(id)->kind; }
static int sm_tag(uint64_t id) { return sm_ptr(id)->tag; }
static int sm_next(uint64_t id) { return sm_ptr(id)->pos++; }
static void sm_rewind(uint64_t id,int tag) { sm_ptr(id)->pos=0;sm_ptr(id)->tag=tag; }
static void sm_range(uint64_t id,uint64_t start,uint64_t end) { sm_ptr(id)->start=start;sm_ptr(id)->end=end; }
static uint64_t sm_start(uint64_t id) { return sm_ptr(id)->start; }
static uint64_t sm_end(uint64_t id) { return sm_ptr(id)->end; }
static void *sm_held(uint64_t id) { return sm_ptr(id)->held; }
static void sm_set_held(uint64_t id,void *held) { sm_ptr(id)->held=held; }
static void sm_free(uint64_t id) { sm_resource *r=sm_ptr(id);assert(r->held==0);sm_kind_values[r->kind]--;free(r);sm_live_value--;sm_freed_value++; }
static int sm_live(void) { return sm_live_value; }
static int sm_made(void) { return sm_made_value; }
static int sm_freed(void) { return sm_freed_value; }
static void sm_flag_set(int key,int value) { assert(key>=0&&key<32);sm_flags[key]=value; }
static int sm_flag(int key) { assert(key>=0&&key<32);return sm_flags[key]; }
static void sm_event(int value) { assert(sm_events_len<16384);sm_events[sm_events_len++]=value; }
static int sm_event_count(int value) { int n=0;for(int i=0;i<sm_events_len;i++)if(sm_events[i]==value)n++;return n; }
static uint64_t sm_now(void) { uint64_t value=sm_clock_value;sm_clock_value+=sm_clock_step;return value; }
static void sm_clock(uint64_t value,uint64_t step) { sm_clock_value=value;sm_clock_step=step; }
static void sm_reset(void) { assert(sm_live_value==0);sm_made_value=sm_freed_value=sm_events_len=0;sm_clock_value=sm_clock_step=0;for(int i=0;i<32;i++)sm_flags[i]=0; }
#endif
