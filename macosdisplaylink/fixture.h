#include <stdint.h>
#include <string.h>
#include <assert.h>
static int dl_stage, dl_links, dl_releases, dl_starts, dl_stops, dl_retains;
static int dl_dispatches, dl_dispatch_live, dl_cancelled_count, dl_merges;
static int dl_signal_count, dl_signal_live, dl_warnings, dl_capture = 1;
static int dl_refs[128], dl_resumed[128], dl_cancelled[128], dl_released[128], dl_signal_present[128];
static int64_t dl_signal_times[128];
static void dl_reset(void) {
 dl_stage=dl_links=dl_releases=dl_starts=dl_stops=dl_retains=0;
 dl_dispatches=dl_dispatch_live=dl_cancelled_count=dl_merges=0;
 dl_signal_count=dl_signal_live=dl_warnings=0;dl_capture=1;
 memset(dl_refs,0,sizeof dl_refs);memset(dl_resumed,0,sizeof dl_resumed);
 memset(dl_cancelled,0,sizeof dl_cancelled);memset(dl_released,0,sizeof dl_released);
 memset(dl_signal_present,0,sizeof dl_signal_present);
}
static void dl_fail(int stage) {dl_stage=stage;}
static int dl_code(int stage) {return dl_stage==stage?-42:0;}
static uint64_t dl_create(void) {assert(dl_links<127);dl_refs[++dl_links]=1;return dl_links;}
static void dl_release(uint64_t id) {assert(id<128 && dl_refs[id]>0);dl_refs[id]--;dl_releases++;}
static uint64_t dl_retain(uint64_t id) {assert(id<128 && dl_refs[id]>0);dl_refs[id]++;dl_retains++;return id;}
static int dl_start(void) {dl_starts++;return dl_code(4);}
static int dl_stop(void) {dl_stops++;return dl_code(5);}
static uint64_t dl_dispatch_new(void) {assert(dl_dispatches<127);dl_dispatch_live++;return ++dl_dispatches;}
static void dl_resume(uint64_t id) {assert(!dl_released[id]);dl_resumed[id]=1;}
static void dl_merge(uint64_t id,uint64_t count) {assert(dl_resumed[id] && !dl_cancelled[id] && !dl_released[id]);dl_merges+=(int)count;}
static void dl_cancel(uint64_t id) {assert(dl_resumed[id] && !dl_released[id]);if(!dl_cancelled[id])dl_cancelled_count++;dl_cancelled[id]=1;}
static void dl_dispatch_release(uint64_t id) {assert(dl_resumed[id] && dl_cancelled[id] && !dl_released[id]);dl_released[id]=1;dl_dispatch_live--;}
static uint64_t dl_signal_new(void) {assert(dl_signal_count<127);dl_signal_live++;return ++dl_signal_count;}
static void dl_signal_release(uint64_t id) {assert(id>0 && id<128);dl_signal_live--;}
static void dl_record(uint64_t id,int64_t at) {dl_signal_times[id]=at;dl_signal_present[id]=1;}
static int dl_has_signal(uint64_t id) {return dl_signal_present[id];}
static int64_t dl_take(uint64_t id) {dl_signal_present[id]=0;return dl_signal_times[id];}
static int dl_stat(int key) {
 switch(key){case 0:return dl_links;case 1:return dl_releases;case 2:return dl_starts;case 3:return dl_stops;
 case 4:return dl_retains;case 5:return dl_dispatch_live;case 6:return dl_cancelled_count;case 7:return dl_merges;
 case 8:return dl_signal_live;case 9:return dl_warnings;default:return -1;}
}
static void dl_warn(void) {dl_warnings++;}
static int dl_capture_enabled(void) {return dl_capture;}
static void dl_set_capture(int value) {dl_capture=value;}
