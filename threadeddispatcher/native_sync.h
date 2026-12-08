#ifndef ZED_V_THREADED_DISPATCHER_SYNC_H
#define ZED_V_THREADED_DISPATCHER_SYNC_H
#include <pthread.h>
#include <stdlib.h>
#include <stdint.h>
#include <time.h>
typedef struct td_sync { pthread_mutex_t mutex; pthread_cond_t cond; size_t inflight; } td_sync;
static td_sync *td_sync_new(void) { td_sync *p=calloc(1,sizeof(*p)); if(!p) abort(); pthread_mutex_init(&p->mutex,0); pthread_condattr_t a; pthread_condattr_init(&a); pthread_condattr_setclock(&a,CLOCK_MONOTONIC); pthread_cond_init(&p->cond,&a); pthread_condattr_destroy(&a); return p; }
static void td_sync_free(td_sync *p) { pthread_cond_destroy(&p->cond); pthread_mutex_destroy(&p->mutex); free(p); }
static void td_lock(td_sync *p) { pthread_mutex_lock(&p->mutex); }
static void td_unlock(td_sync *p) { pthread_mutex_unlock(&p->mutex); }
static void td_wait(td_sync *p) { pthread_cond_wait(&p->cond,&p->mutex); }
static void td_wait_until(td_sync *p,uint64_t ns) { struct timespec ts={(time_t)(ns/1000000000),(long)(ns%1000000000)}; pthread_cond_timedwait(&p->cond,&p->mutex,&ts); }
static void td_notify_one(td_sync *p) { pthread_cond_signal(&p->cond); }
static void td_notify_all(td_sync *p) { pthread_cond_broadcast(&p->cond); }
static size_t td_count(td_sync *p) { return p->inflight; }
static void td_increment(td_sync *p) { p->inflight++; }
static void td_decrement(td_sync *p) { if(!p->inflight) abort(); p->inflight--; }
static uint64_t td_thread_id(void) { return (uint64_t)(uintptr_t)pthread_self(); }
#endif
