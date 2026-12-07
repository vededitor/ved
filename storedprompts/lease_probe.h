#ifndef ZED_V_STOREDPROMPTS_LEASE_PROBE_H
#define ZED_V_STOREDPROMPTS_LEASE_PROBE_H
#include <string.h>
static int prompts_release_counts[128], prompts_locks, prompts_detaches, prompts_register_count;
static char prompts_names[32][128], prompts_texts[32][256];
static void prompts_reset(void) {
 memset(prompts_release_counts,0,sizeof(prompts_release_counts));
 prompts_locks=prompts_detaches=prompts_register_count=0;
 memset(prompts_names,0,sizeof(prompts_names));memset(prompts_texts,0,sizeof(prompts_texts));
}
static void prompts_release(unsigned long long id) {if(id<128)prompts_release_counts[id]++;}
static int prompts_releases(int id) {return prompts_release_counts[id];}
static void prompts_lock(void) {prompts_locks++;}
static int prompts_lock_count(void) {return prompts_locks;}
static void prompts_detach(unsigned long long id) {(void)id;prompts_detaches++;}
static int prompts_detach_count(void) {return prompts_detaches;}
static void prompts_register(const char *name,int nl,const char *text,int tl) {
 int i=prompts_register_count++; if(i>=32)return;
 if(nl>127)nl=127;if(tl>255)tl=255;
 memcpy(prompts_names[i],name,nl);memcpy(prompts_texts[i],text,tl);
}
static int prompts_registered(void) {return prompts_register_count;}
static const char *prompts_name(int i) {return prompts_names[i];}
static const char *prompts_text(int i) {return prompts_texts[i];}
#endif
