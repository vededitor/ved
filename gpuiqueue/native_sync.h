#ifndef ZED_V_GPUIQUEUE_NATIVE_SYNC_H
#define ZED_V_GPUIQUEUE_NATIVE_SYNC_H
#include <stdlib.h>
#include <stdint.h>
#include <stdatomic.h>
#if defined(_WIN32)
#include <windows.h>
#else
#include <pthread.h>
#include <errno.h>
#endif

typedef struct gpui_queue_native {
#if defined(_WIN32)
    SRWLOCK mutex;
    CONDITION_VARIABLE condition;
#else
    pthread_mutex_t mutex;
    pthread_cond_t condition;
#endif
    _Atomic size_t receivers;
    _Atomic size_t senders;
    _Atomic size_t waiters;
} gpui_queue_native;

static _Atomic uint64_t gpq_live_native_states = 0;
static uint64_t gpq_native_count(void) { return atomic_load(&gpq_live_native_states); }

static gpui_queue_native *gpq_new(void) {
    gpui_queue_native *state = calloc(1, sizeof(*state));
    if (!state) abort();
#if defined(_WIN32)
    InitializeSRWLock(&state->mutex);
    InitializeConditionVariable(&state->condition);
#else
    if (pthread_mutex_init(&state->mutex, NULL) != 0) abort();
    if (pthread_cond_init(&state->condition, NULL) != 0) abort();
#endif
    atomic_init(&state->receivers, 1);
    atomic_init(&state->senders, 1);
    atomic_init(&state->waiters, 0);
    atomic_fetch_add(&gpq_live_native_states, 1);
    return state;
}
static void gpq_free(gpui_queue_native *state) {
#if !defined(_WIN32)
    if (pthread_cond_destroy(&state->condition) != 0) abort();
    if (pthread_mutex_destroy(&state->mutex) != 0) abort();
#endif
    free(state);
    atomic_fetch_sub(&gpq_live_native_states, 1);
}
static void gpq_lock(gpui_queue_native *state) {
#if defined(_WIN32)
    AcquireSRWLockExclusive(&state->mutex);
#else
    if (pthread_mutex_lock(&state->mutex) != 0) abort();
#endif
}
static int gpq_try_lock(gpui_queue_native *state) {
#if defined(_WIN32)
    return TryAcquireSRWLockExclusive(&state->mutex) != 0;
#else
    int status = pthread_mutex_trylock(&state->mutex);
    if (status == 0) return 1;
    if (status != EBUSY) abort();
    return 0;
#endif
}
static void gpq_unlock(gpui_queue_native *state) {
#if defined(_WIN32)
    ReleaseSRWLockExclusive(&state->mutex);
#else
    if (pthread_mutex_unlock(&state->mutex) != 0) abort();
#endif
}
static size_t gpq_waiters(gpui_queue_native *state) { return atomic_load_explicit(&state->waiters, memory_order_acquire); }
static void gpq_wait(gpui_queue_native *state) {
    atomic_fetch_add_explicit(&state->waiters, 1, memory_order_release);
#if defined(_WIN32)
    if (!SleepConditionVariableSRW(&state->condition, &state->mutex, INFINITE, 0)) abort();
#else
    if (pthread_cond_wait(&state->condition, &state->mutex) != 0) abort();
#endif
    atomic_fetch_sub_explicit(&state->waiters, 1, memory_order_acq_rel);
}
static void gpq_notify_one(gpui_queue_native *state) {
#if defined(_WIN32)
    WakeConditionVariable(&state->condition);
#else
    if (pthread_cond_signal(&state->condition) != 0) abort();
#endif
}
static void gpq_notify_all(gpui_queue_native *state) {
#if defined(_WIN32)
    WakeAllConditionVariable(&state->condition);
#else
    if (pthread_cond_broadcast(&state->condition) != 0) abort();
#endif
}
static void gpq_spin_hint(void) {
#if defined(_MSC_VER)
    YieldProcessor();
#elif defined(__i386__) || defined(__x86_64__)
    __asm__ __volatile__("pause");
#elif defined(__aarch64__)
    __asm__ __volatile__("yield");
#else
    atomic_signal_fence(memory_order_seq_cst);
#endif
}
static size_t gpq_receivers(gpui_queue_native *state) {
    return atomic_load_explicit(&state->receivers, memory_order_relaxed);
}
static size_t gpq_senders(gpui_queue_native *state, int acquire) {
    return atomic_load_explicit(&state->senders, acquire ? memory_order_acquire : memory_order_relaxed);
}
static size_t gpq_drop_sender(gpui_queue_native *state) {
    return atomic_fetch_sub_explicit(&state->senders, 1, memory_order_acq_rel);
}
static void gpq_add_receiver(gpui_queue_native *state) {
    atomic_fetch_add_explicit(&state->receivers, 1, memory_order_acq_rel);
}
static void gpq_drop_receiver(gpui_queue_native *state) {
    atomic_fetch_sub_explicit(&state->receivers, 1, memory_order_acq_rel);
}
#endif
