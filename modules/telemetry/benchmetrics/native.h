// SPDX-License-Identifier: Apache-2.0
// ABI/storage primitives; counter selection, accounting, and reports are V.
#ifndef ZED_V_BENCH_METRICS_NATIVE_H
#define ZED_V_BENCH_METRICS_NATIVE_H
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <stdatomic.h>
#include <stddef.h>
#ifdef _WIN32
#include <windows.h>
#include <malloc.h>
#define BM_TLS __declspec(thread)
static SRWLOCK bm_pool_mutex = SRWLOCK_INIT;
static void bm_lock(void) { AcquireSRWLockExclusive(&bm_pool_mutex); }
static void bm_unlock(void) { ReleaseSRWLockExclusive(&bm_pool_mutex); }
#else
#include <pthread.h>
#include <unistd.h>
#include <sys/resource.h>
#define BM_TLS _Thread_local
static pthread_mutex_t bm_pool_mutex = PTHREAD_MUTEX_INITIALIZER;
static void bm_lock(void) { pthread_mutex_lock(&bm_pool_mutex); }
static void bm_unlock(void) { pthread_mutex_unlock(&bm_pool_mutex); }
#endif
static char **bm_texts[2];
static size_t bm_text_counts[2];
static size_t bm_text_len(int pool) { return bm_text_counts[pool]; }
static const char *bm_text_get(int pool, size_t index) { return bm_texts[pool][index]; }
static void bm_text_push(int pool, const char *text, size_t length) {
    char *copy = malloc(length + 1); if (!copy) abort();
    memcpy(copy, text, length); copy[length] = 0;
    char **next = realloc(bm_texts[pool], (bm_text_counts[pool] + 1) * sizeof(char *)); if (!next) abort();
    bm_texts[pool] = next; bm_texts[pool][bm_text_counts[pool]++] = copy;
}
typedef struct { _Alignas(128) _Atomic uint64_t values[3]; } bm_shard_t;
static bm_shard_t bm_shards[32];
static _Atomic uint64_t bm_next_shard;
static _Atomic int bm_allocator_installed;
static BM_TLS int bm_thread_shard = -1;
static BM_TLS uint64_t bm_thread_counts[2];
static int bm_shard_index(void) { return bm_thread_shard; }
static void bm_set_shard_index(int value) { bm_thread_shard = value; }
static uint64_t bm_next_shard_index(void) { return atomic_fetch_add_explicit(&bm_next_shard, 1, memory_order_relaxed); }
static uint64_t bm_shard_read(int index, int field) { return atomic_load_explicit(&bm_shards[index].values[field], memory_order_relaxed); }
static void bm_shard_add(int index, int field, uint64_t amount) { atomic_fetch_add_explicit(&bm_shards[index].values[field], amount, memory_order_relaxed); }
static int bm_installed(void) { return atomic_load_explicit(&bm_allocator_installed, memory_order_relaxed); }
static void bm_set_installed(void) { atomic_store_explicit(&bm_allocator_installed, 1, memory_order_relaxed); }
static uint64_t bm_thread_read(int field) { return bm_thread_counts[field]; }
static void bm_thread_add(int field, uint64_t value) { bm_thread_counts[field] += value; }
typedef void (*bm_destroy_fn)(void *);
typedef struct { void *value; bm_destroy_fn destroy; } bm_tls_box;
static void bm_destroy_box(void *raw) { bm_tls_box *box = raw; if (box) { box->destroy(box->value); free(box); } }
#ifdef _WIN32
static DWORD bm_active_key;
static INIT_ONCE bm_active_once = INIT_ONCE_STATIC_INIT;
static VOID CALLBACK bm_destroy_fls(PVOID raw) { bm_destroy_box(raw); }
static BOOL CALLBACK bm_init_active(PINIT_ONCE once, PVOID arg, PVOID *context) {
    (void)once; (void)arg; (void)context; bm_active_key = FlsAlloc(bm_destroy_fls); return bm_active_key != FLS_OUT_OF_INDEXES;
}
static bm_tls_box *bm_active_box(void) { InitOnceExecuteOnce(&bm_active_once, bm_init_active, NULL, NULL); return FlsGetValue(bm_active_key); }
static void bm_set_active_box(bm_tls_box *box) { InitOnceExecuteOnce(&bm_active_once, bm_init_active, NULL, NULL); if (!FlsSetValue(bm_active_key, box)) abort(); }
#else
static pthread_key_t bm_active_key;
static pthread_once_t bm_active_once = PTHREAD_ONCE_INIT;
static void bm_init_active(void) { if (pthread_key_create(&bm_active_key, bm_destroy_box)) abort(); }
static bm_tls_box *bm_active_box(void) { pthread_once(&bm_active_once, bm_init_active); return pthread_getspecific(bm_active_key); }
static void bm_set_active_box(bm_tls_box *box) { pthread_once(&bm_active_once, bm_init_active); if (pthread_setspecific(bm_active_key, box)) abort(); }
#endif
static void *bm_active_get(void) { bm_tls_box *box = bm_active_box(); return box ? box->value : NULL; }
static void bm_active_set(void *value, bm_destroy_fn destroy) {
    bm_tls_box *old = bm_active_box(), *box = NULL;
    if (value) { box = malloc(sizeof(*box)); if (!box) abort(); box->value = value; box->destroy = destroy; }
    bm_set_active_box(box); bm_destroy_box(old);
}
static void *bm_box_alloc(size_t size) { void *value = calloc(1, size); if (!value) abort(); return value; }
static void bm_box_free(void *value) { free(value); }
static uint64_t bm_float_bits(double value) { uint64_t bits; memcpy(&bits, &value, sizeof(bits)); return bits; }
static void bm_black_box(uint64_t value) { volatile uint64_t opaque = value; (void)opaque; }
static void *bm_system_alloc(size_t size, size_t alignment, int zeroed) {
    void *result = NULL;
    if (alignment <= _Alignof(max_align_t)) return zeroed ? calloc(1, size) : malloc(size);
#ifdef _WIN32
    result = _aligned_malloc(size, alignment);
#else
    if (posix_memalign(&result, alignment, size)) return NULL;
#endif
    if (result && zeroed) memset(result, 0, size); return result;
}
static void bm_system_free(void *pointer, size_t alignment) {
#ifdef _WIN32
    if (alignment > _Alignof(max_align_t)) { _aligned_free(pointer); return; }
#else
    (void)alignment;
#endif
    free(pointer);
}
static void *bm_system_realloc(void *pointer, size_t old_size, size_t alignment, size_t size) {
    if (alignment <= _Alignof(max_align_t)) return realloc(pointer, size);
    void *result = bm_system_alloc(size, alignment, 0);
    if (result) { memcpy(result, pointer, old_size < size ? old_size : size); bm_system_free(pointer, alignment); }
    return result;
}
typedef struct bm_counter_data { uint64_t count, time_enabled, time_running; } bm_counter_data;
static int bm_errno(void) { return errno; }
static const char *bm_error_text(int code) { return strerror(code); }
#ifdef __linux__
#include <linux/perf_event.h>
#include <sys/syscall.h>
#include <sys/ioctl.h>
static int bm_perf_open(uint32_t type, uint64_t config, int pid, int inherit) {
    struct perf_event_attr attr; memset(&attr, 0, sizeof(attr));
    attr.type = type; attr.size = sizeof(attr); attr.config = config;
    attr.disabled = 1; attr.inherit = inherit; attr.exclude_kernel = 1; attr.exclude_hv = 1;
    attr.read_format = PERF_FORMAT_TOTAL_TIME_ENABLED | PERF_FORMAT_TOTAL_TIME_RUNNING;
    return syscall(__NR_perf_event_open, &attr, pid, -1, -1, 0);
}
static int bm_perf_enable(int fd) { return ioctl(fd, PERF_EVENT_IOC_ENABLE, 0); }
static int bm_perf_read(int fd, bm_counter_data *data) { ssize_t n = read(fd, data, sizeof(*data)); if (n == sizeof(*data)) return 0; if (n >= 0) errno = EIO; return -1; }
#else
static int bm_perf_open(uint32_t type, uint64_t config, int pid, int inherit) { (void)type; (void)config; (void)pid; (void)inherit; errno = ENOSYS; return -1; }
static int bm_perf_enable(int fd) { (void)fd; errno = ENOSYS; return -1; }
static int bm_perf_read(int fd, bm_counter_data *data) { (void)fd; (void)data; errno = ENOSYS; return -1; }
#endif
static void bm_perf_close(int fd) {
#ifndef _WIN32
    close(fd);
#else
    (void)fd;
#endif
}
static int bm_rusage(int thread, int64_t *switches, int64_t *faults) {
#ifdef _WIN32
    (void)thread; (void)switches; (void)faults; errno = ENOSYS; return -1;
#else
    struct rusage usage; memset(&usage, 0, sizeof(usage));
#ifdef __linux__
    int who = thread ? RUSAGE_THREAD : RUSAGE_SELF;
#else
    if (thread) { errno = ENOSYS; return -1; } int who = RUSAGE_SELF;
#endif
    if (getrusage(who, &usage)) return -1;
    *switches = usage.ru_nvcsw; *faults = usage.ru_minflt; return 0;
#endif
}
#ifdef __APPLE__
#include <libproc.h>
extern int thread_selfcounts(int, void *, size_t);
static int bm_proc_pid_rusage(uint64_t *counts) { struct rusage_info_v4 info; memset(&info, 0, sizeof(info)); int result = proc_pid_rusage(getpid(), RUSAGE_INFO_V4, (rusage_info_t *)&info); if (!result) { counts[0] = info.ri_instructions; counts[1] = info.ri_cycles; } return result; }
static int bm_thread_selfcounts(uint64_t *counts) { return thread_selfcounts(1, counts, 2 * sizeof(uint64_t)); }
#else
static int bm_proc_pid_rusage(uint64_t *counts) { (void)counts; errno = ENOSYS; return -1; }
static int bm_thread_selfcounts(uint64_t *counts) { (void)counts; errno = ENOSYS; return -1; }
#endif
#endif
