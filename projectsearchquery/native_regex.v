module projectsearchquery

import sync.arc

// PCRE2 is the native adapter for the external fancy_regex engine. Each compiled
// program has one destructor; query clones share it through Arc.
#flag -lpcre2-8
#define PCRE2_CODE_UNIT_WIDTH 8
#include <pcre2.h>

fn C.pcre2_compile_8(&u8, uint, u32, &int, &uint, voidptr) voidptr
fn C.pcre2_code_free_8(voidptr)
fn C.pcre2_compile_context_create_8(voidptr) voidptr
fn C.pcre2_compile_context_free_8(voidptr)
fn C.pcre2_set_newline_8(voidptr, u32) int
fn C.pcre2_match_data_create_from_pattern_8(voidptr, voidptr) voidptr
fn C.pcre2_match_data_free_8(voidptr)
fn C.pcre2_match_8(voidptr, &u8, uint, uint, u32, voidptr, voidptr) int
fn C.pcre2_get_ovector_pointer_8(voidptr) &uint
fn C.pcre2_get_ovector_count_8(voidptr) u32
fn C.pcre2_get_error_message_8(int, &u8, uint) int
fn C.pcre2_substring_number_from_name_8(voidptr, &u8) int
fn C.pcre2_pattern_info_8(voidptr, u32, voidptr) int

// Keep the raw native resource in its own Drop value. NativeRegex itself uses
// derived ownership cleanup, which also destroys the capture-name map.
struct NativeCode implements Drop {
mut:
	handle voidptr
}

fn (mut code NativeCode) drop() {
	if code.handle != unsafe { nil } {
		C.pcre2_code_free_8(code.handle)
		code.handle = unsafe { nil }
	}
}

struct NativeRegex {
	code  NativeCode
	names map[string]string
}

fn compile_regex(pattern &string, case_sensitive bool) !arc.Arc[NativeRegex] {
	rewritten, names := rewrite_capture_names(pattern)
	mut error_code := 0
	mut error_offset := uint(0)
	context := unsafe { C.pcre2_compile_context_create_8(nil) }
	if context == unsafe { nil } { return error('unable to allocate regex context') }
	defer { C.pcre2_compile_context_free_8(context) }
	C.pcre2_set_newline_8(context, u32(C.PCRE2_NEWLINE_ANYCRLF))
	mut flags := u32(C.PCRE2_UTF | C.PCRE2_UCP | C.PCRE2_MULTILINE)
	if !case_sensitive { flags |= u32(C.PCRE2_CASELESS) }
	code := unsafe { C.pcre2_compile_8(rewritten.str, uint(rewritten.len), flags, &error_code, &error_offset, context) }
	if code == unsafe { nil } {
		return regex_diagnostic(error_code, error_offset)
	}
	return arc.new(NativeRegex{ code: NativeCode{ handle: code }, names: names })
}

fn regex_diagnostic(error_code int, error_offset uint) IError {
	mut buffer := [256]u8{}
	length := unsafe { C.pcre2_get_error_message_8(error_code, &buffer[0], uint(buffer.len)) }
	mut message := 'invalid regular expression'.to_owned()
	if length > 0 { message = buffer[..length].bytestr() }
	return error('regex at byte ${error_offset}: ${message}')
}

// fancy_regex accepts Unicode and numeric capture names. PCRE2 requires a
// restricted identifier, so rename declarations and backreferences while
// retaining the original names for replacement expansion.
fn rewrite_capture_names(pattern &string) (string, map[string]string) {
	mut result := ''.to_owned()
	mut names := map[string]string{}
	mut index := 0
	mut in_class := false
	for index < pattern.len {
		if (*pattern)[index] == `\\` && index + 1 < pattern.len {
			result += (*pattern)[index..index + 2]
			index += 2
		} else {
			if (*pattern)[index] == `[` {
				in_class = true
			} else if (*pattern)[index] == `]` {
				in_class = false
			}
			rest := (*pattern)[index..]
			prefix := if !in_class && rest.starts_with('(?P<') {
				4
			} else if !in_class && rest.starts_with('(?<') && !rest.starts_with('(?<=') && !rest.starts_with('(?<!') {
				3
			} else {
				0
			}
			mut handled := false
			if prefix > 0 {
				if relative_end := (*pattern)[index + prefix..].index('>') {
					end := index + prefix + relative_end
					safe := add_capture_name(mut names, (*pattern)[index + prefix..end])
					result += '(?<' + safe + '>'
					index = end + 1
					handled = true
				}
			}
			if !handled {
				result += (*pattern)[index].ascii_str()
				index++
			}
		}
	}
	for original, safe in names {
		result = result.replace(r'\k<' + original + '>', r'\k<' + safe + '>')
		result = result.replace('(?P=' + original + ')', '(?P=' + safe + ')')
	}
	return result, names
}

fn add_capture_name(mut names map[string]string, name string) string {
	safe := 'zedcapture${names.len}'
	names[name] = safe.clone()
	return safe
}

struct CaptureSet {
pub:
	ranges []?ByteRange
}

struct CaptureResult {
pub:
	value ?CaptureSet
}

fn (expression &NativeRegex) captures(input &string, offset int) !CaptureResult {
	if offset < 0 || offset > input.len { return CaptureResult{} }
	data := unsafe { C.pcre2_match_data_create_from_pattern_8(expression.code.handle, nil) }
	if data == unsafe { nil } { return error('unable to allocate regex match data') }
	defer { C.pcre2_match_data_free_8(data) }
	count := unsafe { C.pcre2_match_8(expression.code.handle, input.str, uint(input.len), uint(offset), 0, data, nil) }
	if count == int(C.PCRE2_ERROR_NOMATCH) { return CaptureResult{} }
	if count < 0 { return error('regex execution failed (${count})') }
	length := int(C.pcre2_get_ovector_count_8(data))
	vector := C.pcre2_get_ovector_pointer_8(data)
	mut ranges := []?ByteRange{cap: length}
	for i in 0 .. length {
		start := unsafe { vector[2 * i] }
		end := unsafe { vector[2 * i + 1] }
		if start == uint(C.PCRE2_UNSET) {
			ranges << none
		} else {
			ranges << ByteRange{int(start), int(end)}
		}
	}
	return CaptureResult{ value: CaptureSet{ ranges: ranges } }
}

fn (expression &NativeRegex) capture_number(name &string) ?int {
	if safe := expression.names[*name] {
		number := unsafe { C.pcre2_substring_number_from_name_8(expression.code.handle, safe.str) }
		if number >= 0 { return number }
	}
	mut all_digits := name.len > 0
	for byte in name.bytes() {
		if byte < `0` || byte > `9` {
			all_digits = false
			break
		}
	}
	if all_digits {
		mut count := u32(0)
		C.pcre2_pattern_info_8(expression.code.handle, u32(C.PCRE2_INFO_CAPTURECOUNT), &count)
		index := name.int()
		if index <= int(count) { return index }
		return none
	}
	number := unsafe { C.pcre2_substring_number_from_name_8(expression.code.handle, name.str) }
	return if number >= 0 { ?int(number) } else { none }
}

fn regex_escape(text &string) string {
	mut result := ''.to_owned()
	for character in text.runes() {
		if character in [`\\`, `.`, `+`, `*`, `?`, `(`, `)`, `|`, `[`, `]`, `{`, `}`, `^`, `$`,
			`#`, `&`, `-`, `~`] {
			result += '\\'
		}
		result += character.str()
	}
	return result
}
