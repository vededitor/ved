#ifndef ZED_BOOTSTRAP_FIXTURE_H
#define ZED_BOOTSTRAP_FIXTURE_H
#include <stdint.h>
#include <stdio.h>
#include <string.h>
static int zb_counts[4096];
static int zb_mode_value;
static int zb_pending_value=-1;
static int zb_ready_value;
static uint64_t zb_time_value;
static int zb_event_count;
static char zb_events[4096][256];
static char zb_other_values[4096][256];
static int zb_flags[4096];
static uint64_t zb_numbers[4096];
static void zb_reset(int mode){memset(zb_counts,0,sizeof zb_counts);memset(zb_events,0,sizeof zb_events);zb_event_count=0;zb_mode_value=mode;zb_pending_value=-1;zb_ready_value=0;zb_time_value=0;}
static int zb_mode(void){return zb_mode_value;}
static void zb_record(int op,const char *text,const char *other,int flag,uint64_t number){zb_counts[op]++;zb_flags[op]=flag;zb_numbers[op]=number;snprintf(zb_other_values[op],256,"%s",other);if(zb_event_count<4096){snprintf(zb_events[zb_event_count++],256,"%d:%s",op,text);}}
static int zb_count(int i){return zb_counts[i];}
static void zb_hit(int i){zb_counts[i]++;}
static int zb_flag(int i){return zb_flags[i];}
static uint64_t zb_number(int i){return zb_numbers[i];}
static int zb_find(const char *text){for(int i=0;i<zb_event_count;i++)if(strstr(zb_events[i],text))return i;return -1;}
static void zb_pending(int op){zb_pending_value=op;}
static int zb_pending_op(void){return zb_pending_value;}
static void zb_ready(int value){zb_ready_value=value;}
static int zb_is_ready(void){return zb_ready_value;}
static void zb_time(uint64_t value){zb_time_value=value;}
static uint64_t zb_now(void){return zb_time_value;}
#endif
