#ifndef WASMHOSTV080_RUNTIME_TEST_FIXTURE_H
#define WASMHOSTV080_RUNTIME_TEST_FIXTURE_H

#include <assert.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

typedef struct RuntimeTestNative {
    uint64_t magic;
    unsigned int polls;
    int future;
    int outcome;
    int complete;
    max_align_t context_alignment;
} RuntimeTestNative;

static unsigned int runtime_test_allocated_count;
static unsigned int runtime_test_released_count;
static unsigned int runtime_test_cancelled_count;
static unsigned int runtime_test_polled_count;

static void runtime_test_reset(void) {
    assert(runtime_test_allocated_count == runtime_test_released_count);
    runtime_test_allocated_count = 0;
    runtime_test_released_count = 0;
    runtime_test_cancelled_count = 0;
    runtime_test_polled_count = 0;
}

static uint64_t runtime_test_allocate(int future, int outcome, size_t context_size) {
    RuntimeTestNative *native = calloc(1, sizeof(*native) + context_size);
    assert(native != NULL);
    native->magic = UINT64_C(0x5741534d56303830);
    native->future = future;
    native->outcome = outcome;
    runtime_test_allocated_count++;
    return (uint64_t)(uintptr_t)native;
}

static RuntimeTestNative *runtime_test_native(uint64_t id) {
    RuntimeTestNative *native = (RuntimeTestNative *)(uintptr_t)id;
    assert(native != NULL && native->magic == UINT64_C(0x5741534d56303830));
    return native;
}

static void *runtime_test_context(uint64_t id) {
    return (void *)(runtime_test_native(id) + 1);
}

static int runtime_test_touch(uint64_t id) {
    return runtime_test_native(id)->future;
}

static int runtime_test_poll(uint64_t id) {
    RuntimeTestNative *native = runtime_test_native(id);
    assert(native->future && !native->complete);
    native->polls++;
    runtime_test_polled_count++;
    if (native->polls == 1 || native->outcome == 0) return 0;
    native->complete = 1;
    return native->outcome;
}

static void runtime_test_release(uint64_t id) {
    RuntimeTestNative *native = runtime_test_native(id);
    if (native->future && !native->complete) runtime_test_cancelled_count++;
    native->magic = 0;
    runtime_test_released_count++;
    free(native);
}

static unsigned int runtime_test_allocated(void) { return runtime_test_allocated_count; }
static unsigned int runtime_test_released(void) { return runtime_test_released_count; }
static unsigned int runtime_test_cancelled(void) { return runtime_test_cancelled_count; }
static unsigned int runtime_test_polled(void) { return runtime_test_polled_count; }
static unsigned int runtime_test_live(void) { return runtime_test_allocated_count - runtime_test_released_count; }

#endif
