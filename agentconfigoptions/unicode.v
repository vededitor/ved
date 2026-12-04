module agentconfigoptions

// UnicodeSegmentation is external. PCRE2's extended grapheme matcher supplies
// the same grapheme-boundary operation while leaving the local 32-cluster
// truncation/ellipsis policy here. No character/byte slicing approximation.
#flag -lpcre2-8
#define PCRE2_CODE_UNIT_WIDTH 8
#include <pcre2.h>

fn C.pcre2_compile_8(&u8, uint, u32, &int, &uint, voidptr) voidptr
fn C.pcre2_code_free_8(voidptr)
fn C.pcre2_match_data_create_from_pattern_8(voidptr, voidptr) voidptr
fn C.pcre2_match_data_free_8(voidptr)
fn C.pcre2_match_8(voidptr, &u8, uint, uint, u32, voidptr, voidptr) int
fn C.pcre2_get_ovector_pointer_8(voidptr) &uint

pub fn truncate_value_name(value_name &string) string {
	pattern := r'\X'
	mut error_code := 0
	mut error_offset := uint(0)
	code := unsafe { C.pcre2_compile_8(pattern.str, uint(pattern.len), u32(C.PCRE2_UTF | C.PCRE2_UCP), &error_code, &error_offset, nil) }
	if code == unsafe { nil } { panic('PCRE2 extended grapheme adapter unavailable') }
	defer { C.pcre2_code_free_8(code) }
	data := unsafe { C.pcre2_match_data_create_from_pattern_8(code, nil) }
	if data == unsafe { nil } { panic('PCRE2 grapheme match allocation failed') }
	defer { C.pcre2_match_data_free_8(data) }
	mut offset := uint(0)
	for _ in 0 .. 32 {
		if offset >= uint(value_name.len) { return value_name.clone() }
		result := unsafe { C.pcre2_match_8(code, value_name.str, uint(value_name.len), offset, 0, data, nil) }
		if result < 0 { panic('invalid UTF-8 configuration option label') }
		ranges := C.pcre2_get_ovector_pointer_8(data)
		offset = unsafe { ranges[1] }
	}
	if offset < uint(value_name.len) { return value_name[..int(offset)] + '…' }
	return value_name.clone()
}
