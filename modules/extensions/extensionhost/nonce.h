#ifndef ZED_V_EXTENSIONHOST_NONCE_H
#define ZED_V_EXTENSIONHOST_NONCE_H
#include <stdint.h>
#include <stdatomic.h>
static _Atomic uint64_t zed_v_extensionhost_upload_nonce = 0;
static uint64_t zed_v_extensionhost_next_upload_nonce(void) {
    return atomic_fetch_add_explicit(&zed_v_extensionhost_upload_nonce, 1, memory_order_relaxed);
}
#endif
