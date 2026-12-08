#ifndef ZED_V_CURSOR_COUNTERS_H
#define ZED_V_CURSOR_COUNTERS_H
#include <stdint.h>
#include <string.h>
static int cursor_releases[512];
static int cursor_notifications, cursor_cancellations, cursor_timers, cursor_modals;
static uint64_t cursor_last_task, cursor_timer_seconds;
static uint32_t cursor_timer_nanos;
static void cursor_reset(void) { memset(cursor_releases,0,sizeof(cursor_releases)); cursor_notifications=cursor_cancellations=cursor_timers=cursor_modals=0; }
static void cursor_release(uint64_t token) { if(token<512) ++cursor_releases[token]; }
static int cursor_released(uint64_t token) { return token<512?cursor_releases[token]:0; }
static void cursor_notify(void) { ++cursor_notifications; }
static void cursor_cancel(uint64_t task) { (void)task; ++cursor_cancellations; }
static void cursor_spawn(uint64_t task) { cursor_last_task=task; }
static void cursor_timer(uint64_t task,uint64_t seconds,uint32_t nanos) { cursor_last_task=task; cursor_timer_seconds=seconds; cursor_timer_nanos=nanos; ++cursor_timers; }
static void cursor_modal(void) { ++cursor_modals; }
static int cursor_count(int kind) { return kind==0?cursor_notifications:kind==1?cursor_cancellations:kind==2?cursor_timers:cursor_modals; }
static uint32_t cursor_nanos(void) { return cursor_timer_nanos; }
#endif
