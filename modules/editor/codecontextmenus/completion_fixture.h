#ifndef CCM_COMPLETION_FIXTURE_H
#define CCM_COMPLETION_FIXTURE_H
#include <stdint.h>
#include <stdio.h>
#include <string.h>
static char ccm_names[4096][80];static int ccm_alive[4096];
static void ccm_name(uint64_t id,const char *s){strncpy(ccm_names[id],s,79);ccm_alive[id]=1;}
static void ccm_dump(void){for(int i=0;i<4096;i++)if(ccm_alive[i])fprintf(stderr,"ALIVE %d %s\n",i,ccm_names[i]);}
static int ccm_created,ccm_released,ccm_events[512],ccm_event_count;
static uint64_t ccm_ids[1024];static int ccm_id_count;
static int ccm_fuzzy_count,ccm_smart[64],ccm_limits[64],ccm_pending;
static int ccm_parsing,ccm_focused,ccm_resets,ccm_new_markdown;
static int ccm_syntax_deprecated,ccm_syntax_bold,ccm_match_highlights;
static void ccm_reset(void){memset(ccm_alive,0,sizeof(ccm_alive));ccm_created=ccm_released=ccm_event_count=ccm_id_count=ccm_fuzzy_count=ccm_pending=ccm_parsing=ccm_focused=ccm_resets=ccm_new_markdown=ccm_syntax_deprecated=ccm_syntax_bold=ccm_match_highlights=0;}
static uint64_t ccm_create(void){return ++ccm_created;}
static void ccm_release(uint64_t id){if(id){ccm_released++;ccm_alive[id]=0;}}
static int ccm_count_created(void){return ccm_created;}static int ccm_count_released(void){return ccm_released;}
static void ccm_event(int e){ccm_events[ccm_event_count++]=e;}
static int ccm_event_at(int i){return ccm_events[i];}static int ccm_event_len(void){return ccm_event_count;}
static void ccm_ids_clear(void){ccm_id_count=0;}static void ccm_id_add(uint64_t id){ccm_ids[ccm_id_count++]=id;}
static int ccm_ids_len(void){return ccm_id_count;}static uint64_t ccm_id_at(int i){return ccm_ids[i];}
static void ccm_fuzzy(int smart,int limit){ccm_smart[ccm_fuzzy_count]=smart;ccm_limits[ccm_fuzzy_count++]=limit;}
static int ccm_fuzzy_len(void){return ccm_fuzzy_count;}static int ccm_smart_at(int i){return ccm_smart[i];}static int ccm_limit_at(int i){return ccm_limits[i];}
static void ccm_set_pending(int n){ccm_pending=n;}static int ccm_poll_pending(void){if(ccm_pending){ccm_pending--;return 1;}return 0;}
static void ccm_set_parsing(int n){ccm_parsing=n;}static int ccm_is_parsing(void){return ccm_parsing;}
static void ccm_set_focused(int n){ccm_focused=n;}static int ccm_is_focused(void){return ccm_focused;}
static void ccm_markdown_created(void){ccm_new_markdown++;}static int ccm_markdown_count(void){return ccm_new_markdown;}
static void ccm_reset_markdown(void){ccm_resets++;}static int ccm_reset_count(void){return ccm_resets;}
static void ccm_highlights(int bold,int deprecated,int count){ccm_syntax_bold=bold;ccm_syntax_deprecated=deprecated;ccm_match_highlights=count;}
static int ccm_bold(void){return ccm_syntax_bold;}static int ccm_deprecated(void){return ccm_syntax_deprecated;}static int ccm_matches(void){return ccm_match_highlights;}
#endif
