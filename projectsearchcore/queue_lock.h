#ifndef ZED_PROJECT_SEARCH_QUEUE_LOCK
#define ZED_PROJECT_SEARCH_QUEUE_LOCK
#ifdef _WIN32
#include <windows.h>
static SRWLOCK zpsc_mutex = SRWLOCK_INIT;
static void zpsc_lock(void) { AcquireSRWLockExclusive(&zpsc_mutex); }
static void zpsc_unlock(void) { ReleaseSRWLockExclusive(&zpsc_mutex); }
#else
#include <pthread.h>
static pthread_mutex_t zpsc_mutex = PTHREAD_MUTEX_INITIALIZER;
static void zpsc_lock(void) { pthread_mutex_lock(&zpsc_mutex); }
static void zpsc_unlock(void) { pthread_mutex_unlock(&zpsc_mutex); }
#endif
#endif
