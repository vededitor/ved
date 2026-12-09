// SPDX-License-Identifier: Apache-2.0
// Atomic storage only; scheduling policy and task orchestration remain in V.
#include "process_state.h"
#include <stdatomic.h>
static atomic_bool scheduler_created = ATOMIC_VAR_INIT(false);
bool zed_v_test_scheduler_created(void) {
    return atomic_load_explicit(&scheduler_created, memory_order_relaxed);
}
void zed_v_mark_test_scheduler_created(void) {
    atomic_store_explicit(&scheduler_created, true, memory_order_relaxed);
}
