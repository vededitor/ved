#ifndef PROJECTTERMINALS_CLEANUP_PROBE_H
#define PROJECTTERMINALS_CLEANUP_PROBE_H
#include <stdint.h>
#if defined(__SANITIZE_ADDRESS__)
#include <sanitizer/asan_interface.h>
#endif
static int projectterminals_storage_released(uintptr_t address) {
#if defined(__SANITIZE_ADDRESS__)
    return __asan_address_is_poisoned((void *)address);
#else
    (void)address;
    return 1;
#endif
}
#endif
