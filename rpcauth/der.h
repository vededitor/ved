// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <openssl/evp.h>
#include <openssl/rsa.h>
#include <openssl/err.h>

// The DER routines advance their input/output pointers. Keep those cursors
// local so the owning V arrays always retain their original base addresses.
static int zed_rpc_write_der(EVP_PKEY *key, unsigned char *out) {
    return i2d_PublicKey(key, out ? &out : NULL);
}

static EVP_PKEY *zed_rpc_read_der(const unsigned char *bytes, int len) {
    const unsigned char *cursor = bytes;
    EVP_PKEY *key = d2i_PublicKey(EVP_PKEY_RSA, NULL, &cursor, len);
    if (!key) return NULL;
    EVP_PKEY_CTX *ctx = EVP_PKEY_CTX_new(key, NULL);
    int valid = cursor == bytes + len && ctx && EVP_PKEY_public_check(ctx) == 1;
    EVP_PKEY_CTX_free(ctx);
    if (!valid) {
        EVP_PKEY_free(key);
        return NULL;
    }
    return key;
}
