// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef WORKSPACE_NOTIFICATIONS_FIXTURE_H
#define WORKSPACE_NOTIFICATIONS_FIXTURE_H
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static int wn_created,wn_released,wn_alive[8192],wn_events[8192],wn_events_len;
static uint64_t wn_targets[8192],wn_clock_value,wn_duration_value;
static char wn_names[8192][64],wn_text[8192][1024];
static int wn_status_value,wn_prompt_status_value,wn_timeout_value,wn_fail_prompt,wn_response_index;
static int wn_responses,wn_scheduled_response,wn_scheduled_task,wn_scheduled_defer;
static void wn_reset(void){wn_created=wn_released=wn_events_len=wn_status_value=wn_prompt_status_value=wn_timeout_value=wn_fail_prompt=wn_response_index=wn_responses=wn_scheduled_response=wn_scheduled_task=wn_scheduled_defer=0;wn_clock_value=wn_duration_value=0;memset(wn_alive,0,sizeof(wn_alive));}
static uint64_t wn_create(const char *name){uint64_t id=++wn_created;wn_alive[id]=1;snprintf(wn_names[id],64,"%s",name);return id;}
static void wn_release(uint64_t id){if(id){if(!wn_alive[id])abort();wn_alive[id]=0;wn_released++;}}
static int wn_created_count(void){return wn_created;}static int wn_released_count(void){return wn_released;}
static void wn_dump(void){for(int i=1;i<=wn_created;i++)if(wn_alive[i])fprintf(stderr,"LIVE %d %s\n",i,wn_names[i]);}
static void wn_event(int kind,uint64_t target,const char *text){wn_events[wn_events_len]=kind;wn_targets[wn_events_len]=target;snprintf(wn_text[wn_events_len],1024,"%s",text);wn_events_len++;}
static int wn_event_count(int kind){int n=0;for(int i=0;i<wn_events_len;i++)n+=wn_events[i]==kind;return n;}
static const char *wn_last_text(void){return wn_events_len?wn_text[wn_events_len-1]:"";}
static uint64_t wn_last_target(void){return wn_events_len?wn_targets[wn_events_len-1]:0;}
static void wn_set_clock(uint64_t n){wn_clock_value=n;}static uint64_t wn_clock(void){return wn_clock_value;}
static void wn_duration(uint64_t n){wn_duration_value=n;}static uint64_t wn_last_duration(void){return wn_duration_value;}
static void wn_set_status(int n){wn_status_value=n;}static int wn_status(void){return wn_status_value;}
static void wn_set_prompt_status(int n){wn_prompt_status_value=n;}static int wn_prompt_status(void){return wn_prompt_status_value;}
static void wn_set_timeout(int n){wn_timeout_value=n;}static int wn_timeout(void){return wn_timeout_value;}
static void wn_set_fail_prompt(int n){wn_fail_prompt=n;}static int wn_prompt_fails(void){return wn_fail_prompt;}
static void wn_response(int i){wn_responses++;wn_response_index=i;}static int wn_response_count(void){return wn_responses;}static int wn_selected_index(void){return wn_response_index;}
static void wn_schedule(int kind){if(kind==1)wn_scheduled_response++;if(kind==2)wn_scheduled_task++;if(kind==3)wn_scheduled_defer++;}
static int wn_schedule_count(int kind){return kind==1?wn_scheduled_response:kind==2?wn_scheduled_task:wn_scheduled_defer;}
#endif
