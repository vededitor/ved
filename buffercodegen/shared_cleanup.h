// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_BUFFERCODEGEN_SHARED_CLEANUP_H
#define ZED_BUFFERCODEGEN_SHARED_CLEANUP_H
// Called only by the last Arc<AlternativeCore> owner, after payload destruction.
// The V address names the payload, so recover the wrapper using real C layout.
#include <stddef.h>
#define zed_buffercodegen_release_state(payload) do { \
    __shared__buffercodegen__AlternativeState *_zed_buffercodegen_shared_allocation = \
        (__shared__buffercodegen__AlternativeState *)((unsigned char *)(payload) - \
        offsetof(__shared__buffercodegen__AlternativeState, val)); \
    buffercodegen__destroy_shared_lock(&_zed_buffercodegen_shared_allocation->mtx); \
    v_free(_zed_buffercodegen_shared_allocation); \
} while (0)
#endif
