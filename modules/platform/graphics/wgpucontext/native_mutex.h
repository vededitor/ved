#ifndef ZED_V_WGPU_CONTEXT_MUTEX_H
#define ZED_V_WGPU_CONTEXT_MUTEX_H
#include <stdlib.h>
#ifdef _WIN32
#include <windows.h>
typedef CRITICAL_SECTION zed_v_wgpu_mutex;
static void *zed_v_wgpu_mutex_new(void) { zed_v_wgpu_mutex *p = malloc(sizeof(*p)); if(p) InitializeCriticalSection(p); return p; }
static void zed_v_wgpu_mutex_lock(void *p) { EnterCriticalSection(p); }
static void zed_v_wgpu_mutex_unlock(void *p) { LeaveCriticalSection(p); }
static void zed_v_wgpu_mutex_free(void *p) { if(p) { DeleteCriticalSection(p); free(p); } }
#else
#include <pthread.h>
typedef pthread_mutex_t zed_v_wgpu_mutex;
static void *zed_v_wgpu_mutex_new(void) { zed_v_wgpu_mutex *p = malloc(sizeof(*p)); if(p && pthread_mutex_init(p, NULL)) { free(p); return NULL; } return p; }
static void zed_v_wgpu_mutex_lock(void *p) { pthread_mutex_lock(p); }
static void zed_v_wgpu_mutex_unlock(void *p) { pthread_mutex_unlock(p); }
static void zed_v_wgpu_mutex_free(void *p) { if(p) { pthread_mutex_destroy(p); free(p); } }
#endif
#endif
