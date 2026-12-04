// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef EDITOR_NAVIGATION_FIXTURE_H
#define EDITOR_NAVIGATION_FIXTURE_H
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
static int nv_created,nv_released,nv_alive[65536];static char nv_names[65536][64];
static int nv_events[4096],nv_n_events,nv_move_kind,nv_move_goal,nv_move_rows,nv_move_indent,nv_move_wrap,nv_flags[32];
static uint64_t nv_start[2],nv_end[2],nv_native_last_id,nv_last_anchor,nv_move_point,nv_location_start[32],nv_location_end[32],nv_location_buffer[32];
static int nv_reversed[2],nv_mode,nv_visible,nv_status,nv_n_locations,nv_existing,nv_last_scroll,nv_last_nav,nv_last_unfold,nv_last_space,nv_deferred,nv_detached;
static uint64_t nv_last_count,nv_last_rows;static double nv_last_scroll_x,nv_last_scroll_y;static char nv_last_text[2048];
static void nv_reset(void){nv_created=nv_released=nv_n_events=nv_move_kind=nv_move_goal=nv_move_rows=nv_move_indent=nv_move_wrap=nv_mode=nv_n_locations=nv_existing=nv_deferred=nv_detached=0;nv_visible=10;nv_status=1;memset(nv_alive,0,sizeof(nv_alive));memset(nv_flags,0,sizeof(nv_flags));nv_flags[0]=nv_flags[1]=nv_flags[2]=nv_flags[9]=1;nv_start[0]=nv_end[0]=500;nv_start[1]=nv_end[1]=0;nv_reversed[0]=nv_reversed[1]=0;nv_last_text[0]=0;}
static uint64_t nv_create(const char*n){uint64_t id=++nv_created;nv_alive[id]=1;snprintf(nv_names[id],64,"%s",n);return id;}
static void nv_release(uint64_t id){if(id){if(!nv_alive[id])abort();nv_alive[id]=0;nv_released++;}}
static int nv_created_count(void){return nv_created;}static int nv_released_count(void){return nv_released;}
static void nv_dump(void){for(int i=1;i<=nv_created;i++)if(nv_alive[i])fprintf(stderr,"LIVE %d %s\n",i,nv_names[i]);}
static void nv_event(int kind,uint64_t id,uint64_t count,uint64_t rows,const char*text){nv_events[nv_n_events++]=kind;nv_native_last_id=id;nv_last_count=count;nv_last_rows=rows;snprintf(nv_last_text,2048,"%s",text);}
static int nv_event_count(int kind){int n=0;for(int i=0;i<nv_n_events;i++)n+=nv_events[i]==kind;return n;}
static int nv_event_at(int i){return nv_events[i];}static int nv_event_len(void){return nv_n_events;}
static const char*nv_text(void){return nv_last_text;}
static uint64_t nv_last_id(void){return nv_native_last_id;}static uint64_t nv_count(void){return nv_last_count;}static uint64_t nv_rows(void){return nv_last_rows;}
static void nv_flag_set(int i,int v){nv_flags[i]=v;}static int nv_flag(int i){return nv_flags[i];}
static void nv_mode_set(int i){nv_mode=i;}static int nv_mode_get(void){return nv_mode;}
static void nv_visible_set(int i){nv_visible=i;}static int nv_visible_get(void){return nv_visible;}
static void nv_selection(int target,uint64_t start,uint64_t end,int reversed){nv_start[target]=start;nv_end[target]=end;nv_reversed[target]=reversed;}
static uint64_t nv_selection_start(int target){return nv_start[target];}static uint64_t nv_selection_end(int target){return nv_end[target];}static int nv_selection_reversed(int target){return nv_reversed[target];}
static void nv_movement(int kind,uint64_t p,int goal,int rows,int indent,int wrap){nv_move_kind=kind;nv_move_point=p;nv_move_goal=goal;nv_move_rows=rows;nv_move_indent=indent;nv_move_wrap=wrap;}
static int nv_movement_kind(void){return nv_move_kind;}static uint64_t nv_movement_point(void){return nv_move_point;}static int nv_movement_goal(void){return nv_move_goal;}static int nv_movement_rows(void){return nv_move_rows;}static int nv_movement_indent(void){return nv_move_indent;}static int nv_movement_wrap(void){return nv_move_wrap;}
static void nv_effects(int scroll,int nav,int unfold,int space){nv_last_scroll=scroll;nv_last_nav=nav;nv_last_unfold=unfold;nv_last_space=space;}
static int nv_scroll(void){return nv_last_scroll;}static int nv_nav(void){return nv_last_nav;}static int nv_unfold(void){return nv_last_unfold;}static int nv_space(void){return nv_last_space;}
static void nv_scroll_position(double x,double y){nv_last_scroll_x=x;nv_last_scroll_y=y;}static double nv_scroll_y(void){return nv_last_scroll_y;}
static void nv_status_set(int s){nv_status=s;}static int nv_status_get(void){return nv_status;}
static void nv_location_add(uint64_t buffer,uint64_t start,uint64_t end){nv_location_buffer[nv_n_locations]=buffer;nv_location_start[nv_n_locations]=start;nv_location_end[nv_n_locations++]=end;}
static int nv_location_count(void){return nv_n_locations;}static uint64_t nv_location_buffer_at(int i){return nv_location_buffer[i];}static uint64_t nv_location_start_at(int i){return nv_location_start[i];}static uint64_t nv_location_end_at(int i){return nv_location_end[i];}
static void nv_existing_set(int n){nv_existing=n;}static int nv_existing_get(void){return nv_existing;}
static void nv_schedule(int n){if(n==1)nv_deferred++;else nv_detached++;}static int nv_schedule_count(int n){return n==1?nv_deferred:nv_detached;}
#endif
