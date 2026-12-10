#ifndef ZED_REMOTE_MOCK_LOCK_H
#define ZED_REMOTE_MOCK_LOCK_H
#include <stdint.h>
#ifdef _WIN32
#include <windows.h>
static SRWLOCK zrm_mutex = SRWLOCK_INIT;
static void zrm_lock(void) { AcquireSRWLockExclusive(&zrm_mutex); }
static void zrm_unlock(void) { ReleaseSRWLockExclusive(&zrm_mutex); }
#else
#include <pthread.h>
static pthread_mutex_t zrm_mutex = PTHREAD_MUTEX_INITIALIZER;
static void zrm_lock(void) { pthread_mutex_lock(&zrm_mutex); }
static void zrm_unlock(void) { pthread_mutex_unlock(&zrm_mutex); }
#endif
static uint64_t zrm_id = 0;
static uint64_t zrm_next_id(void) { zrm_lock(); uint64_t id = zrm_id++; zrm_unlock(); return id; }
#endif
