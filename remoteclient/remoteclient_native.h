// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_REMOTECLIENT_NATIVE_H
#define ZED_V_REMOTECLIENT_NATIVE_H
#include <stdint.h>
#include <stdatomic.h>
#ifdef _WIN32
#include <windows.h>
static INIT_ONCE zrc_once = INIT_ONCE_STATIC_INIT;
static CRITICAL_SECTION zrc_mutex;
static BOOL CALLBACK zrc_init(PINIT_ONCE once, PVOID p, PVOID *c) { (void)once; (void)p; (void)c; InitializeCriticalSection(&zrc_mutex); return TRUE; }
static void zrc_lock(void) { InitOnceExecuteOnce(&zrc_once, zrc_init, NULL, NULL); EnterCriticalSection(&zrc_mutex); }
static void zrc_unlock(void) { LeaveCriticalSection(&zrc_mutex); }
#else
#include <pthread.h>
static pthread_mutex_t zrc_mutex;
static pthread_once_t zrc_once = PTHREAD_ONCE_INIT;
static void zrc_init(void) { pthread_mutexattr_t a; pthread_mutexattr_init(&a); pthread_mutexattr_settype(&a, PTHREAD_MUTEX_RECURSIVE); pthread_mutex_init(&zrc_mutex, &a); pthread_mutexattr_destroy(&a); }
static void zrc_lock(void) { pthread_once(&zrc_once, zrc_init); pthread_mutex_lock(&zrc_mutex); }
static void zrc_unlock(void) { pthread_mutex_unlock(&zrc_mutex); }
#endif
static _Atomic uint64_t zrc_identifier = 1;
static uint64_t zrc_next_identifier(void) { return atomic_fetch_add_explicit(&zrc_identifier, 1, memory_order_seq_cst); }
#endif
