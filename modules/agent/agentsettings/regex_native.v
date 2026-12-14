module agentsettings

// Rust's regex crate is an external dependency. This native backend keeps one
// immutable compiled allocation with an explicit destructor. Cloned matchers
// share the allocation through Arc, never through an owning raw V aggregate.
#flag -lpcre2-8
#define PCRE2_CODE_UNIT_WIDTH 8
#include <pcre2.h>

fn C.pcre2_compile_8(&u8, uint, u32, &int, &uint, voidptr) voidptr
fn C.pcre2_code_free_8(voidptr)
fn C.pcre2_match_data_create_from_pattern_8(voidptr, voidptr) voidptr
fn C.pcre2_match_data_free_8(voidptr)
fn C.pcre2_match_8(voidptr, &u8, uint, uint, u32, voidptr, voidptr) int
fn C.pcre2_get_error_message_8(int, &u8, uint) int

pub struct RegexCode implements Drop {
mut:
	code voidptr
}

fn (mut regex RegexCode) drop() {
	if regex.code != unsafe { nil } {
		C.pcre2_code_free_8(regex.code)
		regex.code = unsafe { nil }
	}
}

fn compile_native_regex(pattern &string, case_sensitive bool) !RegexCode {
	mut error_code := 0
	mut error_offset := uint(0)
	mut flags := u32(C.PCRE2_UTF | C.PCRE2_UCP | C.PCRE2_DOLLAR_ENDONLY)
	if !case_sensitive { flags |= u32(C.PCRE2_CASELESS) }
	code := unsafe { C.pcre2_compile_8(pattern.str, uint(pattern.len), flags, &error_code, &error_offset, nil) }
	if code == unsafe { nil } {
		mut buffer := [256]u8{}
		length := unsafe { C.pcre2_get_error_message_8(error_code, &buffer[0], uint(buffer.len)) }
		message := if length > 0 {
			buffer[..length].bytestr()
		} else {
			'invalid regular expression'
		}
		return error('regex error at byte ${error_offset}: ${message}')
	}
	return RegexCode{ code: code }
}

fn (regex &RegexCode) is_match(input &string) bool {
	data := unsafe { C.pcre2_match_data_create_from_pattern_8(regex.code, nil) }
	if data == unsafe { nil } { return false }
	defer { C.pcre2_match_data_free_8(data) }
	return unsafe { C.pcre2_match_8(regex.code, input.str, uint(input.len), 0, 0, data, nil) } >= 0
}
