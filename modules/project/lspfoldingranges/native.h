#ifndef ZED_V_LSP_FOLDING_NATIVE_H
#define ZED_V_LSP_FOLDING_NATIVE_H
#include <stdatomic.h>
#include <stdint.h>
static _Atomic(uint64_t) zed_folding_fetch_sequence = 1;
static uint64_t zed_folding_next_fetch_id(void) {
    return atomic_fetch_add_explicit(&zed_folding_fetch_sequence, 1, memory_order_relaxed);
}
#endif
