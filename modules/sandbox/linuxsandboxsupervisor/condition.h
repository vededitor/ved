#ifndef ZED_V_SANDBOX_SUPERVISOR_CONDITION_H
#define ZED_V_SANDBOX_SUPERVISOR_CONDITION_H
#include <pthread.h>
#include <stdlib.h>
#include <time.h>
typedef struct lss_condition { pthread_mutex_t mutex; pthread_cond_t changed; } lss_condition;
static lss_condition *lss_new(void) { lss_condition *p=calloc(1,sizeof(*p)); if(!p)abort(); pthread_mutex_init(&p->mutex,0); pthread_cond_init(&p->changed,0); return p; }
static void lss_free(lss_condition *p) { pthread_cond_destroy(&p->changed);pthread_mutex_destroy(&p->mutex);free(p); }
static void lss_lock(lss_condition *p) { pthread_mutex_lock(&p->mutex); }
static void lss_unlock(lss_condition *p) { pthread_mutex_unlock(&p->mutex); }
static void lss_wait_second(lss_condition *p) { struct timespec t;clock_gettime(CLOCK_REALTIME,&t);t.tv_sec++;pthread_cond_timedwait(&p->changed,&p->mutex,&t); }
static void lss_broadcast(lss_condition *p) { pthread_cond_broadcast(&p->changed); }
#endif
