#ifndef ZED_V_AGENT_TEMPLATES_NATIVE_FIXTURE_H
#define ZED_V_AGENT_TEMPLATES_NATIVE_FIXTURE_H
#include <assert.h>
#include <stdint.h>
#include <stdlib.h>

/* Test-only native storage: no globals, V captures, or borrowed V objects. */
typedef struct {
    int acquisitions;
    int releases;
} zed_v_template_counter;

typedef struct {
    zed_v_template_counter *counter;
    int live;
} zed_v_template_handle;

static void *zed_v_template_counter_new(void) {
    zed_v_template_counter *counter = calloc(1, sizeof(*counter));
    assert(counter);
    return counter;
}

static uint64_t zed_v_template_acquire(void *opaque_counter) {
    zed_v_template_counter *counter = opaque_counter;
    zed_v_template_handle *handle = malloc(sizeof(*handle));
    assert(handle);
    handle->counter = counter;
    handle->live = 1;
    counter->acquisitions++;
    return (uint64_t)(uintptr_t)handle;
}

static int zed_v_template_is_live(uint64_t id) {
    return ((zed_v_template_handle *)(uintptr_t)id)->live;
}

static void zed_v_template_release(uint64_t id) {
    zed_v_template_handle *handle = (zed_v_template_handle *)(uintptr_t)id;
    assert(handle->live == 1);
    handle->live = 0;
    handle->counter->releases++;
    free(handle);
}

static int zed_v_template_acquisitions(void *counter) {
    return ((zed_v_template_counter *)counter)->acquisitions;
}

static int zed_v_template_releases(void *counter) {
    return ((zed_v_template_counter *)counter)->releases;
}

static void zed_v_template_counter_free(void *opaque_counter) {
    zed_v_template_counter *counter = opaque_counter;
    assert(counter->acquisitions == counter->releases);
    free(counter);
}
#endif
