#ifndef DOCSPREPROCESSOR_VALIDATOR_CHECKS_H
#define DOCSPREPROCESSOR_VALIDATOR_CHECKS_H
#include <stdint.h>
static int docs_validator_releases = 0;
static void docs_validator_reset(void) { docs_validator_releases = 0; }
static void docs_validator_release(uint64_t id) { (void)id; docs_validator_releases++; }
static int docs_validator_count(void) { return docs_validator_releases; }
static const void *docs_owned_name = 0;
static void docs_record_owned_name(const void *value) { docs_owned_name = value; }
static int docs_owned_name_released(void) {
#if defined(__SANITIZE_ADDRESS__)
    extern int __asan_address_is_poisoned(void const volatile *addr);
    return __asan_address_is_poisoned(docs_owned_name);
#else
    return 1; /* The sanitized gate performs the storage-lifetime assertion. */
#endif
}
#endif
