// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <unicode/uchar.h>
#include <unicode/uidna.h>

static inline const char *zed_script_name(int32_t codepoint) {
    int32_t script = u_getIntPropertyValue(codepoint, UCHAR_SCRIPT);
    const char *name = u_getPropertyValueName(UCHAR_SCRIPT, script, U_LONG_PROPERTY_NAME);
    return name ? name : "Unknown";
}

// Return the required byte count even when the destination is too small.
// IDNA validation errors still yield text suitable for display and scanning.
static inline int32_t zed_unicode_host(const char *src, int32_t len, char *dst, int32_t capacity) {
    UErrorCode status = U_ZERO_ERROR;
    UIDNA *idna = uidna_openUTS46(UIDNA_NONTRANSITIONAL_TO_UNICODE |
                                UIDNA_CHECK_BIDI | UIDNA_CHECK_CONTEXTJ, &status);
    if (U_FAILURE(status)) return -1;
    UIDNAInfo info = UIDNA_INFO_INITIALIZER;
    int32_t count = uidna_nameToUnicodeUTF8(idna, src, len, dst, capacity, &info, &status);
    uidna_close(idna);
    return U_SUCCESS(status) || status == U_BUFFER_OVERFLOW_ERROR ? count : -1;
}
