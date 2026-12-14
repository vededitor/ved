// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef MULTIWORKSPACE_FIXTURE_H
#define MULTIWORKSPACE_FIXTURE_H
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
static int mw_created,mw_released,mw_alive[131072];static char mw_names[131072][64];
static int mw_flags[32],mw_events[32768],mw_event_ids[32768],mw_n_events,mw_last_count,mw_last_side,mw_last_flag;
static char mw_last_text[2048],mw_last_paths[2048];static float mw_sidebar_width=240;
static int mw_ws_local[128],mw_ws_visible[128],mw_ws_remote[128],mw_ws_disconnected[128],mw_ws_title[128],mw_ws_status[128];
static int64_t mw_ws_db[128];static char mw_ws_keys[128][512],mw_ws_roots[128][512];
static void*mw_ptrs[8192];static int mw_ptr_types[8192],mw_ptr_tag[8192],mw_n_ptrs;
struct mw_q {int kind,wid,wait,status,present,flag,result,used,integrate,integrated;char error[256];};
static struct mw_q mw_scripts[1024],mw_queries[8192];static int mw_n_scripts,mw_n_queries;
static void mw_reset(void){mw_created=mw_released=mw_n_events=mw_n_ptrs=mw_n_scripts=mw_n_queries=0;memset(mw_alive,0,sizeof mw_alive);memset(mw_flags,0,sizeof mw_flags);mw_flags[0]=mw_flags[2]=mw_flags[3]=mw_flags[4]=mw_flags[6]=1;mw_flags[10]=20;memset(mw_ptrs,0,sizeof mw_ptrs);memset(mw_ptr_types,0,sizeof mw_ptr_types);memset(mw_ptr_tag,0,sizeof mw_ptr_tag);memset(mw_ws_local,0,sizeof mw_ws_local);memset(mw_ws_visible,0,sizeof mw_ws_visible);memset(mw_ws_remote,0,sizeof mw_ws_remote);memset(mw_ws_disconnected,0,sizeof mw_ws_disconnected);memset(mw_ws_title,0,sizeof mw_ws_title);memset(mw_ws_status,0,sizeof mw_ws_status);memset(mw_ws_keys,0,sizeof mw_ws_keys);memset(mw_ws_roots,0,sizeof mw_ws_roots);for(int i=0;i<128;i++)mw_ws_db[i]=-1;mw_last_text[0]=mw_last_paths[0]=0;mw_sidebar_width=240;}
static int mw_create(const char*name){int id=++mw_created;if(id>=131072)abort();mw_alive[id]=1;snprintf(mw_names[id],64,"%s",name);return id;}
static void mw_release(int id){if(id){if(!mw_alive[id]){fprintf(stderr,"DOUBLE RELEASE %d %s\n",id,mw_names[id]);abort();}mw_alive[id]=0;mw_released++;}}
static int mw_created_count(void){return mw_created;}static int mw_released_count(void){return mw_released;}
static void mw_dump(void){for(int i=1;i<=mw_created;i++)if(mw_alive[i])fprintf(stderr,"LIVE %d %s\n",i,mw_names[i]);}
static void mw_flag_set(int i,int v){mw_flags[i]=v;}static int mw_flag(int i){return mw_flags[i];}
static void mw_record(int k,int id,int count,int side,int flag,const char*t){mw_events[mw_n_events]=k;mw_event_ids[mw_n_events++]=id;mw_last_count=count;mw_last_side=side;mw_last_flag=flag;snprintf(mw_last_text,2048,"%s",t);}
static int mw_event_count(int k){int n=0;for(int i=0;i<mw_n_events;i++)n+=mw_events[i]==k;return n;}
static int mw_event_first(int k){for(int i=0;i<mw_n_events;i++)if(mw_events[i]==k)return i;return -1;}
static int mw_event_id(int k){for(int i=mw_n_events-1;i>=0;i--)if(mw_events[i]==k)return mw_event_ids[i];return -1;}
static const char*mw_text(void){return mw_last_text;}static int mw_count(void){return mw_last_count;}static int mw_side(void){return mw_last_side;}
static void mw_paths(const char*t){snprintf(mw_last_paths,2048,"%s",t);}static const char*mw_paths_get(void){return mw_last_paths;}
static void mw_width_set(float x){mw_sidebar_width=x;}static float mw_width(void){return mw_sidebar_width;}
static void mw_workspace(int id,const char*key,const char*roots,int local,int visible,int remote){snprintf(mw_ws_keys[id],512,"%s",key);snprintf(mw_ws_roots[id],512,"%s",roots);mw_ws_local[id]=local;mw_ws_visible[id]=visible;mw_ws_remote[id]=remote;}
static const char*mw_key(int id){return mw_ws_keys[id];}static const char*mw_roots(int id){return mw_ws_roots[id];}
static int mw_local(int id){return mw_ws_local[id];}static int mw_visible(int id){return mw_ws_visible[id];}static int mw_remote(int id){return mw_ws_remote[id];}
static void mw_disconnect_set(int id,int x){mw_ws_disconnected[id]=x;}static int mw_disconnect(int id){return mw_ws_disconnected[id];}
static void mw_db_set(int id,int64_t x){mw_ws_db[id]=x;}static int64_t mw_db(int id){return mw_ws_db[id];}
static void mw_chrome(int id,int title,int status){mw_ws_title[id]=title;mw_ws_status[id]=status;}static int mw_title(int id){return mw_ws_title[id];}static int mw_statusbar(int id){return mw_ws_status[id];}
static int mw_put_ptr(void*p,int type,int tag){int n=++mw_n_ptrs;if(n>=8192)abort();mw_ptrs[n]=p;mw_ptr_types[n]=type;mw_ptr_tag[n]=tag;return n;}
static void*mw_ptr(int id){return mw_ptrs[id];}static void*mw_take_ptr(int id){void*p=mw_ptrs[id];mw_ptrs[id]=NULL;return p;}
static int mw_find_ptr(int type,int tag){for(int i=1;i<=mw_n_ptrs;i++)if(mw_ptrs[i]&&mw_ptr_types[i]==type&&(tag<0||mw_ptr_tag[i]==tag))return i;return 0;}
static int mw_ptr_count(void){int n=0;for(int i=1;i<=mw_n_ptrs;i++)n+=mw_ptrs[i]!=NULL;return n;}
static void mw_script(int kind,int wid,int wait,int status,int present,int flag,int result,const char*error){struct mw_q*q=&mw_scripts[mw_n_scripts++];*q=(struct mw_q){.kind=kind,.wid=wid,.wait=wait,.status=status,.present=present,.flag=flag,.result=result};snprintf(q->error,256,"%s",error);}
static int mw_query_new(int kind,int wid,int status,int present,int flag,int result,int integrate){struct mw_q q={.kind=kind,.wid=wid,.status=status,.present=present,.flag=flag,.result=result,.integrate=integrate};for(int i=0;i<mw_n_scripts;i++){if(!mw_scripts[i].used&&mw_scripts[i].kind==kind&&(mw_scripts[i].wid<0||mw_scripts[i].wid==wid)){q=mw_scripts[i];mw_scripts[i].used=1;q.integrate=integrate;break;}}mw_queries[++mw_n_queries]=q;return mw_n_queries;}
static int mw_query_tick(int id){struct mw_q*q=&mw_queries[id];if(q->wait>0){q->wait--;return 0;}return q->status;}
static int mw_query_ready(int id){return mw_queries[id].wait==0&&mw_queries[id].status!=0;}
static int mw_query_present(int id){return mw_queries[id].present;}static int mw_query_flag(int id){return mw_queries[id].flag;}static int mw_query_result(int id){return mw_queries[id].result;}static int mw_query_kind(int id){return mw_queries[id].kind;}
static const char*mw_query_error(int id){return mw_queries[id].error;}
static int mw_query_integrate(int id){struct mw_q*q=&mw_queries[id];if(q->integrate&&!q->integrated){q->integrated=1;return 1;}return 0;}
#endif
