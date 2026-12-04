// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_COLLABCLIENT_NATIVE_H
#define ZED_V_COLLABCLIENT_NATIVE_H
#include <stdint.h>
#ifdef _WIN32
#include <windows.h>
static INIT_ONCE zcc_once=INIT_ONCE_STATIC_INIT;
static CRITICAL_SECTION zcc_mutex;
static BOOL CALLBACK zcc_init(PINIT_ONCE o,PVOID p,PVOID*c){(void)o;(void)p;(void)c;InitializeCriticalSection(&zcc_mutex);return TRUE;}
static void zcc_lock(void){InitOnceExecuteOnce(&zcc_once,zcc_init,NULL,NULL);EnterCriticalSection(&zcc_mutex);}
static void zcc_unlock(void){LeaveCriticalSection(&zcc_mutex);}
#else
#include <pthread.h>
static pthread_mutex_t zcc_mutex;
static pthread_once_t zcc_once=PTHREAD_ONCE_INIT;
static void zcc_init(void){pthread_mutexattr_t a;pthread_mutexattr_init(&a);pthread_mutexattr_settype(&a,PTHREAD_MUTEX_RECURSIVE);pthread_mutex_init(&zcc_mutex,&a);pthread_mutexattr_destroy(&a);}
static void zcc_lock(void){pthread_once(&zcc_once,zcc_init);pthread_mutex_lock(&zcc_mutex);}
static void zcc_unlock(void){pthread_mutex_unlock(&zcc_mutex);}
#endif
#endif
