#ifndef ETW_FLOW_COUNTERS_H
#define ETW_FLOW_COUNTERS_H
#include <pthread.h>
#include <time.h>
#include <string.h>
static pthread_mutex_t etwf_mutex=PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t etwf_condition=PTHREAD_COND_INITIALIZER;
static int etwf_events[4096],etwf_arguments[4096],etwf_event_count;
static int etwf_drops[1024],etwf_stage,etwf_read_index,etwf_entered,etwf_written_count;
static char etwf_writes[32][4096];
static void etwf_reset(void) { pthread_mutex_lock(&etwf_mutex);memset(etwf_drops,0,sizeof(etwf_drops));etwf_event_count=etwf_stage=etwf_read_index=etwf_entered=etwf_written_count=0;pthread_mutex_unlock(&etwf_mutex); }
static void etwf_event(int code,int argument) { pthread_mutex_lock(&etwf_mutex);if(etwf_event_count<4096){etwf_events[etwf_event_count]=code;etwf_arguments[etwf_event_count++]=argument;}pthread_mutex_unlock(&etwf_mutex); }
static int etwf_count(void){pthread_mutex_lock(&etwf_mutex);int n=etwf_event_count;pthread_mutex_unlock(&etwf_mutex);return n;}
static int etwf_code(int i){pthread_mutex_lock(&etwf_mutex);int n=etwf_events[i];pthread_mutex_unlock(&etwf_mutex);return n;}
static int etwf_arg(int i){pthread_mutex_lock(&etwf_mutex);int n=etwf_arguments[i];pthread_mutex_unlock(&etwf_mutex);return n;}
static void etwf_drop(int id){pthread_mutex_lock(&etwf_mutex);etwf_drops[id]++;pthread_mutex_unlock(&etwf_mutex);etwf_event(90,id);}
static int etwf_drop_count(int id){pthread_mutex_lock(&etwf_mutex);int n=etwf_drops[id];pthread_mutex_unlock(&etwf_mutex);return n;}
static void etwf_fail(int stage){pthread_mutex_lock(&etwf_mutex);etwf_stage=stage;pthread_mutex_unlock(&etwf_mutex);}
static int etwf_failure(void){pthread_mutex_lock(&etwf_mutex);int n=etwf_stage;pthread_mutex_unlock(&etwf_mutex);return n;}
static int etwf_read(void){pthread_mutex_lock(&etwf_mutex);int n=etwf_read_index++;etwf_entered=1;pthread_cond_broadcast(&etwf_condition);pthread_mutex_unlock(&etwf_mutex);etwf_event(30,n);return n;}
static int etwf_write(const unsigned char *data,int length){pthread_mutex_lock(&etwf_mutex);if(length>=4096||etwf_written_count>=32){pthread_mutex_unlock(&etwf_mutex);return 0;}memcpy(etwf_writes[etwf_written_count],data,length);etwf_writes[etwf_written_count][length]=0;etwf_written_count++;pthread_cond_broadcast(&etwf_condition);pthread_mutex_unlock(&etwf_mutex);return 1;}
static const char *etwf_written(int index){return etwf_writes[index];}
static int etwf_writes_count(void){pthread_mutex_lock(&etwf_mutex);int n=etwf_written_count;pthread_mutex_unlock(&etwf_mutex);return n;}
static int etwf_wait(int written){struct timespec until;clock_gettime(CLOCK_REALTIME,&until);until.tv_sec+=2;pthread_mutex_lock(&etwf_mutex);int code=0;while(!(written?etwf_written_count:etwf_entered)&&!code)code=pthread_cond_timedwait(&etwf_condition,&etwf_mutex,&until);int ok=written?etwf_written_count:etwf_entered;pthread_mutex_unlock(&etwf_mutex);return ok!=0;}
#endif
