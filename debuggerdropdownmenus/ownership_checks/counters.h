#ifndef ZED_V_DEBUG_DROPDOWN_COUNTERS_H
#define ZED_V_DEBUG_DROPDOWN_COUNTERS_H
#include <stdint.h>
#include <string.h>
static int dropdown_releases[1024];
static int dropdown_activated, dropdown_closed, dropdown_cancelled, dropdown_threads;
static int64_t dropdown_thread_id;
static void dropdown_reset(void) { memset(dropdown_releases,0,sizeof(dropdown_releases)); dropdown_activated=dropdown_closed=dropdown_cancelled=dropdown_threads=0; dropdown_thread_id=0; }
static void dropdown_release(uint64_t id) { if(id<1024)++dropdown_releases[id]; }
static int dropdown_released(uint64_t id) { return id<1024?dropdown_releases[id]:0; }
static void dropdown_action(int kind,int64_t id) { if(kind==0)++dropdown_activated; else if(kind==1)++dropdown_closed; else if(kind==2)++dropdown_cancelled; else { ++dropdown_threads; dropdown_thread_id=id; } }
static int dropdown_count(int kind) { return kind==0?dropdown_activated:kind==1?dropdown_closed:kind==2?dropdown_cancelled:dropdown_threads; }
static int64_t dropdown_selected_thread(void) { return dropdown_thread_id; }
#endif
