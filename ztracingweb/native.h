#ifndef ZED_V_ZTRACING_WEB_NATIVE_H
#define ZED_V_ZTRACING_WEB_NATIVE_H
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#if defined(_WIN32)
#include <windows.h>
typedef struct { CRITICAL_SECTION mutex; CONDITION_VARIABLE condition; int waiters; } ZedTraceLock;
#else
#include <pthread.h>
typedef struct { pthread_mutex_t mutex; pthread_cond_t condition; int waiters; } ZedTraceLock;
#endif
static void *zed_trace_lock_new(void) {
    ZedTraceLock *lock = (ZedTraceLock *)calloc(1, sizeof(ZedTraceLock));
    if (!lock) abort();
#if defined(_WIN32)
    InitializeCriticalSection(&lock->mutex);
    InitializeConditionVariable(&lock->condition);
#else
    if (pthread_mutex_init(&lock->mutex, NULL) != 0) abort();
    if (pthread_cond_init(&lock->condition, NULL) != 0) abort();
#endif
    return lock;
}
static void zed_trace_lock(void *raw) {
    ZedTraceLock *lock = (ZedTraceLock *)raw;
#if defined(_WIN32)
    EnterCriticalSection(&lock->mutex);
#else
    if (pthread_mutex_lock(&lock->mutex) != 0) abort();
#endif
}
static void zed_trace_unlock(void *raw) {
    ZedTraceLock *lock = (ZedTraceLock *)raw;
#if defined(_WIN32)
    LeaveCriticalSection(&lock->mutex);
#else
    if (pthread_mutex_unlock(&lock->mutex) != 0) abort();
#endif
}
static void zed_trace_notify(void *raw) {
    ZedTraceLock *lock = (ZedTraceLock *)raw;
#if defined(_WIN32)
    WakeAllConditionVariable(&lock->condition);
#else
    if (pthread_cond_broadcast(&lock->condition) != 0) abort();
#endif
}
static void zed_trace_wait_raw(ZedTraceLock *lock) {
#if defined(_WIN32)
    if (!SleepConditionVariableCS(&lock->condition, &lock->mutex, INFINITE)) abort();
#else
    if (pthread_cond_wait(&lock->condition, &lock->mutex) != 0) abort();
#endif
}
static void zed_trace_wait(void *raw) {
    ZedTraceLock *lock = (ZedTraceLock *)raw;
    lock->waiters++;
    zed_trace_notify(raw);
    zed_trace_wait_raw(lock);
    lock->waiters--;
}
/* Deterministic test/executor rendezvous; it does not poll or sleep. */
static void zed_trace_await_receiver(void *raw) {
    ZedTraceLock *lock = (ZedTraceLock *)raw;
    zed_trace_lock(raw);
    while (!lock->waiters) zed_trace_wait_raw(lock);
    zed_trace_unlock(raw);
}
static void zed_trace_lock_free(void *raw) {
    ZedTraceLock *lock = (ZedTraceLock *)raw;
#if defined(_WIN32)
    DeleteCriticalSection(&lock->mutex);
#else
    if (pthread_cond_destroy(&lock->condition) != 0) abort();
    if (pthread_mutex_destroy(&lock->mutex) != 0) abort();
#endif
    free(raw);
}
static _Atomic(uint32_t) zed_trace_next_thread_id;
static _Thread_local uint32_t zed_trace_thread_id;
static _Thread_local int zed_trace_thread_id_initialized;
static uint32_t zed_trace_source_thread_id(void) {
    if (!zed_trace_thread_id_initialized) {
        zed_trace_thread_id = atomic_fetch_add_explicit(&zed_trace_next_thread_id, 1, memory_order_relaxed);
        zed_trace_thread_id_initialized = 1;
    }
    return zed_trace_thread_id;
}
#endif
