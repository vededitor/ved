// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/agent_ui/src/unicode_confusables.rs.
module unicodeconfusables

#flag darwin -licucore
#flag linux -licuuc
#flag freebsd -licuuc
#flag windows -licuuc
#include "@VMODROOT/modules/agent/unicodeconfusables/icu.h"

fn C.zed_script_name(codepoint int) &char
fn C.zed_unicode_host(src &u8, len int, dst &u8, capacity int) int

pub enum SuspiciousKind {
	bidi_control
	invisible
	confusable
}

pub struct SuspiciousChar implements Copy {
pub:
	character rune
	kind SuspiciousKind
}

pub fn (finding SuspiciousChar) description() string {
	codepoint := 'U+${u32(finding.character):04X}'
	if finding.kind == .confusable {
		script := unsafe { cstring_to_vstring(C.zed_script_name(int(finding.character))) }
		return '‘${finding.character}’ (${codepoint} ${script})'
	}
	if name := well_known_name(finding.character) {
		return '${codepoint} ${name}'
	}
	return codepoint
}

pub fn scan(text &string) []SuspiciousChar {
	mut result := []SuspiciousChar{}
	mut seen := map[rune]bool{}
	for character in text.runes() {
		if character < 128 || character in seen { continue }
		seen[character] = true
		result << SuspiciousChar{character, classify(character)}
	}
	return result
}

pub fn scan_host(host &string) !(string, []SuspiciousChar) {
	if host.len == 0 { return '', []SuspiciousChar{} }
	// UTS #46 can expand a label. Retry with the exact byte count requested by ICU.
	mut bytes := []u8{len: host.len}
	mut count := C.zed_unicode_host(host.str, host.len, bytes.data, bytes.len)
	if count > bytes.len {
		bytes = []u8{len: count}
		count = C.zed_unicode_host(host.str, host.len, bytes.data, bytes.len)
	}
	if count < 0 || count > bytes.len { return error('ICU host decoding failed') }
	decoded := bytes[..count].bytestr()
	findings := scan(&decoded)
	return decoded, findings
}

fn classify(c rune) SuspiciousKind {
	if is_bidi_control(c) { return .bidi_control }
	if is_invisible(c) { return .invisible }
	return .confusable
}

fn is_bidi_control(c rune) bool {
	return c in [rune(0x061c), 0x200e, 0x200f] || (c >= 0x202a && c <= 0x202e)
		|| (c >= 0x2066 && c <= 0x2069)
}

fn is_invisible(c rune) bool {
	return c in [rune(0x00ad), 0x180e, 0x200b, 0x200c, 0x200d, 0xfeff]
		|| (c >= 0x2060 && c <= 0x2064) || is_non_ascii_space(c)
		|| c < 0x20 || (c >= 0x7f && c <= 0x9f)
}

fn is_non_ascii_space(c rune) bool {
	return c in [rune(0xa0), 0x1680, 0x202f, 0x205f, 0x3000] || (c >= 0x2000 && c <= 0x200a)
}

fn well_known_name(c rune) ?string {
	return match c {
		0x00a0 { 'no-break space' }
		0x00ad { 'soft hyphen' }
		0x061c { 'arabic letter mark' }
		0x180e { 'mongolian vowel separator' }
		0x200b { 'zero-width space' }
		0x200c { 'zero-width non-joiner' }
		0x200d { 'zero-width joiner' }
		0x200e { 'left-to-right mark' }
		0x200f { 'right-to-left mark' }
		0x202a { 'left-to-right embedding' }
		0x202b { 'right-to-left embedding' }
		0x202c { 'pop directional formatting' }
		0x202d { 'left-to-right override' }
		0x202e { 'right-to-left override' }
		0x2060 { 'word joiner' }
		0x2066 { 'left-to-right isolate' }
		0x2067 { 'right-to-left isolate' }
		0x2068 { 'first strong isolate' }
		0x2069 { 'pop directional isolate' }
		0x3000 { 'ideographic space' }
		0xfeff { 'zero-width no-break space' }
		else { none }
	}
}
