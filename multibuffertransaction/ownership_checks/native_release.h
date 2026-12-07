#ifndef ZED_MULTIBUFFERTRANSACTION_NATIVE_RELEASE_H
#define ZED_MULTIBUFFERTRANSACTION_NATIVE_RELEASE_H
static int zed_transaction_native_releases;
static void zed_transaction_native_reset(void) { zed_transaction_native_releases = 0; }
static void zed_transaction_native_release(void) { ++zed_transaction_native_releases; }
static int zed_transaction_native_count(void) { return zed_transaction_native_releases; }
#endif
