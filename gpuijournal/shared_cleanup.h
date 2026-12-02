/* SPDX-License-Identifier: Apache-2.0
 * Resource teardown for the pinned V compiler's shared-value ABI. No journal
 * algorithm lives here. The last enclosing Arc destroys the V payload first,
 * then these macros destroy the unlocked wrapper mutex and its allocation.
 * offsetof handles padding; no guessed pointer offset or layout size is used.
 */
#ifndef ZED_V_JOURNAL_SHARED_CLEANUP_H
#define ZED_V_JOURNAL_SHARED_CLEANUP_H
#include <stddef.h>
#define ZED_JOURNAL_RELEASE_SHARED(payload, type) do { \
    type *zed_journal_shared_allocation = (type *)((unsigned char *)(payload) - offsetof(type, val)); \
    gpuijournal__destroy_shared_lock(&zed_journal_shared_allocation->mtx); \
    v_free(zed_journal_shared_allocation); \
} while (0)
#define zed_journal_release_slot(payload) \
    ZED_JOURNAL_RELEASE_SHARED(payload, __shared__gpuijournal__SlotPayload)
#define zed_journal_release_writer(payload) \
    ZED_JOURNAL_RELEASE_SHARED(payload, __shared__gpuijournal__WriterState)
#define zed_journal_release_timebase(payload) \
    ZED_JOURNAL_RELEASE_SHARED(payload, __shared__gpuijournal__TimebaseCache)
#endif
