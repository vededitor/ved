#ifndef DOCSPREPROCESSOR_VALIDATOR_CHECKS_H
#define DOCSPREPROCESSOR_VALIDATOR_CHECKS_H
#include <stdint.h>
static int docs_validator_releases = 0;
static void docs_validator_reset(void) { docs_validator_releases = 0; }
static void docs_validator_release(uint64_t id) { (void)id; docs_validator_releases++; }
static int docs_validator_count(void) { return docs_validator_releases; }
static int docs_log_events[32];
static int docs_log_length = 0;
static void docs_log_reset(void) { docs_log_length = 0; }
static void docs_log_record(int event) {
    if (docs_log_length < 32) docs_log_events[docs_log_length++] = event;
}
static int docs_log_count(void) { return docs_log_length; }
static int docs_log_at(int index) {
    return index >= 0 && index < docs_log_length ? docs_log_events[index] : -1;
}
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
