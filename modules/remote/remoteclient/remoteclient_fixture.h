// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_REMOTECLIENT_FIXTURE_H
#define ZED_V_REMOTECLIENT_FIXTURE_H
#include <stdlib.h>
#include <stdint.h>
static int zrt_releases[4096], zrt_connects, zrt_operations, zrt_notifications, zrt_events[2], zrt_telemetry;
static int zrt_mode, zrt_next_connection, zrt_killed[4096];
static uint64_t zrt_clock;
static void zrt_reset(void) { for(int i=0;i<4096;i++){zrt_releases[i]=0;zrt_killed[i]=0;} zrt_connects=0;zrt_operations=0;zrt_notifications=0;zrt_events[0]=zrt_events[1]=0;zrt_telemetry=0;zrt_mode=0;zrt_next_connection=100;zrt_clock=0; }
static void *zrt_alloc(void) { return malloc(8); }
static void zrt_release(uint64_t id, void *p) { if(id<4096) zrt_releases[id]++; free(p); }
static int zrt_released(int id) { return zrt_releases[id]; }
static int zrt_next(void) { zrt_connects++; return zrt_next_connection++; }
static int zrt_connections(void) { return zrt_connects; }
static void zrt_op_release(void) { zrt_operations++; }
static int zrt_ops(void) { return zrt_operations; }
static uint64_t zrt_now(void) { return zrt_clock; }
static void zrt_time(uint64_t v) { zrt_clock=v; }
static void zrt_set_mode(int v) { zrt_mode=v; }
static int zrt_get_mode(void) { return zrt_mode; }
static void zrt_kill(int id) { zrt_killed[id]=1; }
static int zrt_is_killed(int id) { return zrt_killed[id]; }
static void zrt_notify(void) { zrt_notifications++; }
static void zrt_event(int kind) { zrt_events[kind]++; }
static int zrt_event_count(int kind) { return zrt_events[kind]; }
static void zrt_report(void) { zrt_telemetry++; }
static int zrt_reports(void) { return zrt_telemetry; }
#endif
