/* SPDX-License-Identifier: GPL-3.0-or-later
 * Test-only allocation accounting; no production linkage or behavior. */
#include <stddef.h>
static size_t policy_allocation_count;
static int policy_allocation_enabled;
void *__real_malloc(size_t);
void *__real_calloc(size_t, size_t);
void *__real_realloc(void *, size_t);
void *__wrap_malloc(size_t size) {
    if (policy_allocation_enabled) ++policy_allocation_count;
    return __real_malloc(size);
}
void *__wrap_calloc(size_t count, size_t size) {
    if (policy_allocation_enabled) ++policy_allocation_count;
    return __real_calloc(count, size);
}
void *__wrap_realloc(void *pointer, size_t size) {
    if (policy_allocation_enabled) ++policy_allocation_count;
    return __real_realloc(pointer, size);
}
static void policy_allocation_begin(void) {
    policy_allocation_count = 0;
    policy_allocation_enabled = 1;
}
static size_t policy_allocation_end(void) {
    policy_allocation_enabled = 0;
    return policy_allocation_count;
}
