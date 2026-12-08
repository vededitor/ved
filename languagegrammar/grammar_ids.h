#ifndef LANGUAGEGRAMMAR_IDS_H
#define LANGUAGEGRAMMAR_IDS_H
#include <stdint.h>
#include <stddef.h>
#include <stdatomic.h>
static atomic_size_t languagegrammar_id_counter = ATOMIC_VAR_INIT(0);
static uint64_t languagegrammar_next_id(void) {
    return (uint64_t)atomic_fetch_add_explicit(&languagegrammar_id_counter, 1, memory_order_seq_cst);
}
#endif
